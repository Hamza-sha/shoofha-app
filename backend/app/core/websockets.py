import uuid
import asyncio
import json
import logging
from fastapi import WebSocket
from typing import Dict, List
from .cache import get_redis

logger = logging.getLogger(__name__)

class ConnectionManager:
    def __init__(self):
        # Maps user_id -> List of active WebSocket connections
        self.active_connections: Dict[str, List[WebSocket]] = {}
        self.instance_id = uuid.uuid4().hex
        self.pubsub_task = None

    async def connect(self, ws: WebSocket, user_id: str, subprotocol: str | None = None):
        await ws.accept(subprotocol=subprotocol)
        if user_id not in self.active_connections:
            self.active_connections[user_id] = []
        self.active_connections[user_id].append(ws)
        logger.info(f"User {user_id} connected locally. Instance: {self.instance_id}")
        await self.start_pubsub_listener()

    def disconnect(self, ws: WebSocket, user_id: str):
        if user_id in self.active_connections:
            if ws in self.active_connections[user_id]:
                self.active_connections[user_id].remove(ws)
            if not self.active_connections[user_id]:
                del self.active_connections[user_id]
            logger.info(f"User {user_id} disconnected locally.")

    async def send_personal_message(self, message: dict, user_id: str):
        """Sends a JSON message to a specific user's active connections via Redis Pub/Sub if available."""
        client = await get_redis()
        if client:
            try:
                payload = {
                    "sender_instance": self.instance_id,
                    "user_id": user_id,
                    "message": message
                }
                await client.publish("shoofha:ws:messages", json.dumps(payload, ensure_ascii=False))
                return
            except Exception as e:
                logger.warning(f"Failed to publish WS message to Redis: {e}. Falling back to local broadcast.")
        
        # Fallback if Redis is down/disabled
        await self._send_local(message, user_id)

    async def _send_local(self, message: dict, user_id: str):
        """Send message locally to connections on this server instance."""
        if user_id in self.active_connections:
            for connection in self.active_connections[user_id]:
                try:
                    await connection.send_text(json.dumps(message, ensure_ascii=False))
                except Exception as e:
                    logger.error(f"Error sending local WS message to {user_id}: {e}")

    async def start_pubsub_listener(self):
        """Starts the background task to listen to Redis Pub/Sub for WS messages across instances."""
        if self.pubsub_task is not None:
            return
        self.pubsub_task = asyncio.create_task(self._pubsub_listener_loop())

    async def _pubsub_listener_loop(self):
        logger.info(f"Starting WS Redis PubSub listener for instance {self.instance_id}")
        while True:
            try:
                client = await get_redis()
                if not client:
                    await asyncio.sleep(5)
                    continue

                pubsub = client.pubsub()
                await pubsub.subscribe("shoofha:ws:messages")
                
                async for message in pubsub.listen():
                    if message["type"] == "message":
                        try:
                            data = json.loads(message["data"])
                            user_id = data.get("user_id")
                            msg_payload = data.get("message")
                            if user_id and msg_payload:
                                await self._send_local(msg_payload, user_id)
                        except Exception as e:
                            logger.error(f"Error parsing pubsub WS message: {e}")
            except asyncio.CancelledError:
                break
            except Exception as e:
                logger.warning(f"Error in WS PubSub listener loop: {e}. Retrying in 5 seconds...")
                await asyncio.sleep(5)

manager = ConnectionManager()


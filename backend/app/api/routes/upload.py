import uuid
import os
import aiofiles
from fastapi import APIRouter, UploadFile, File, HTTPException, Depends

from ...core.config import get_settings
from ...core.rate_limit import rate_limit
from ...core.security import get_current_user
from ...models.user import User

router = APIRouter(prefix="/upload", tags=["رفع الملفات"])
settings = get_settings()

ALLOWED_IMAGE_TYPES = {"image/jpeg", "image/png", "image/webp", "image/gif"}
ALLOWED_VIDEO_TYPES = {
    "video/mp4", "video/quicktime", "video/x-msvideo", "video/webm",
    "video/3gpp", "video/x-matroska", "video/mpeg",
    "application/octet-stream",  # Some devices/pickers send this for mp4
}
# Fallback: accept by file extension when MIME type is wrong
VIDEO_EXTENSIONS = {".mp4", ".mov", ".avi", ".webm", ".3gp", ".mkv", ".mpeg"}


@router.post(
    "/image",
    # 30 uploads/min per user is way more than any legit flow needs and
    # protects disk from being filled by a compromised account.
    dependencies=[Depends(rate_limit("upload_image", limit=30, window=60))],
)
async def upload_image(
    file: UploadFile = File(...),
    # Auth required: previously anyone (no token) could upload images and
    # fill the disk. Bound to the current user so abuse is traceable to
    # an account that we can ban.
    current_user: User = Depends(get_current_user),
):
    import mimetypes
    
    # Strictly determine safe extension based on content type, preventing client-controlled name attacks/Path Traversal
    guessed_ext = mimetypes.guess_extension(file.content_type)
    if guessed_ext:
        ext = guessed_ext.lstrip(".")
    else:
        ext = "jpg"
        
    if ext not in {"jpg", "jpeg", "png", "webp", "gif"}:
        ext = "jpg"
        
    filename = f"{uuid.uuid4().hex}.{ext}"

    os.makedirs(settings.upload_dir, exist_ok=True)
    filepath = os.path.join(settings.upload_dir, filename)

    try:
        import shutil
        with open(filepath, "wb") as buffer:
            shutil.copyfileobj(file.file, buffer)
    finally:
        await file.close()

    # Get file size efficiently
    file_size = os.path.getsize(filepath)
    max_bytes = settings.max_upload_size_mb * 1024 * 1024
    if file_size > max_bytes:
        os.remove(filepath)
        raise HTTPException(status_code=400, detail=f"حجم الملف أكبر من {settings.max_upload_size_mb}MB")

    if settings.storage_mode == "firebase":
        try:
            from firebase_admin import storage
            bucket = storage.bucket()
            blob = bucket.blob(f"products/{filename}")
            blob.upload_from_filename(filepath)
            blob.make_public()
            os.remove(filepath)
            
            return {
                "url": blob.public_url,
                "filename": filename,
                "size": file_size,
                "provider": "firebase",
            }
        except Exception as e:
            if os.path.exists(filepath):
                os.remove(filepath)
            raise HTTPException(status_code=500, detail=f"فشل الرفع إلى Firebase: {str(e)}")

    return {
        "url": f"/uploads/{filename}",
        "filename": filename,
        "size": file_size,
        "provider": "local",
    }


@router.post(
    "/video",
    dependencies=[Depends(rate_limit("upload_video", limit=10, window=60))],
)
async def upload_video(
    file: UploadFile = File(...),
    current_user: User = Depends(get_current_user),
):
    import mimetypes
    
    # Strictly determine safe extension based on content type, preventing client-controlled name attacks/Path Traversal
    guessed_ext = mimetypes.guess_extension(file.content_type)
    if guessed_ext:
        ext = guessed_ext.lstrip(".")
    else:
        ext = "mp4"
        
    if ext not in {"mp4", "mov", "avi", "webm", "3gp", "mkv", "mpeg"}:
        ext = "mp4"
        
    filename = f"{uuid.uuid4().hex}.{ext}"

    os.makedirs(settings.upload_dir, exist_ok=True)
    filepath = os.path.join(settings.upload_dir, filename)

    try:
        import shutil
        with open(filepath, "wb") as buffer:
            shutil.copyfileobj(file.file, buffer)
    finally:
        await file.close()

    # Get file size efficiently
    file_size = os.path.getsize(filepath)
    max_bytes = 50 * 1024 * 1024  # 50MB for videos
    if file_size > max_bytes:
        os.remove(filepath)
        raise HTTPException(status_code=400, detail="حجم الفيديو أكبر من 50MB")

    # If Cloudflare is configured, upload the video there for HLS streaming
    if settings.cloudflare_account_id and settings.cloudflare_api_token:
        import httpx
        url = f"https://api.cloudflare.com/client/v4/accounts/{settings.cloudflare_account_id}/stream"
        headers = {
            "Authorization": f"Bearer {settings.cloudflare_api_token}"
        }
        
        try:
            # Send file to Cloudflare
            with open(filepath, "rb") as f:
                files = {"file": (filename, f, "video/mp4")}
                async with httpx.AsyncClient() as client:
                    resp = await client.post(url, headers=headers, files=files, timeout=600.0)
            
            if resp.status_code == 200:
                cf_data = resp.json()
                if cf_data.get("success"):
                    # Delete local file because it's now safely in Cloudflare
                    os.remove(filepath)
                    video_uid = cf_data["result"]["uid"]
                    hls_url = cf_data["result"]["playback"]["hls"]
                    
                    return {
                        "url": hls_url,
                        "filename": video_uid,
                        "size": file_size,
                        "provider": "cloudflare",
                    }
                else:
                    raise HTTPException(status_code=500, detail=f"Cloudflare Error: {cf_data.get('errors')}")
            else:
                raise HTTPException(status_code=500, detail=f"Cloudflare API Error: {resp.status_code} - {resp.text}")
        except Exception as e:
            # Clean up local file on failure to avoid disk bloat
            if os.path.exists(filepath):
                os.remove(filepath)
            raise HTTPException(status_code=500, detail=f"Video processing failed: {str(e)}")

    if settings.storage_mode == "firebase":
        try:
            from firebase_admin import storage
            bucket = storage.bucket()
            blob = bucket.blob(f"reels/{filename}")
            blob.upload_from_filename(filepath)
            blob.make_public()
            os.remove(filepath)
            
            return {
                "url": blob.public_url,
                "filename": filename,
                "size": file_size,
                "provider": "firebase",
            }
        except Exception as e:
            if os.path.exists(filepath):
                os.remove(filepath)
            raise HTTPException(status_code=500, detail=f"فشل رفع الفيديو إلى Firebase: {str(e)}")

    # Fallback to local
    return {
        "url": f"/uploads/{filename}",
        "filename": filename,
        "size": file_size,
        "provider": "local",
    }

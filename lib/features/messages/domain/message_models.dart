import 'package:shoofha/core/utils/time_format.dart';

class Conversation {
  final String id;
  final String storeId;
  final String storeName;
  // Filled in for chats created from the customer side. The merchant's
  // chat header / inbox displays this instead of the store name so the
  // merchant can tell who's writing to them.
  final String customerId;
  final String customerName;
  final String lastMessage;
  final DateTime lastTimestamp;
  final int unreadCount;

  Conversation({
    required this.id,
    required this.storeId,
    required this.storeName,
    this.customerId = '',
    this.customerName = '',
    required this.lastMessage,
    required this.lastTimestamp,
    required this.unreadCount,
  });

  /// Parse from backend API response.
  /// Backend fields: id, user_id, store_id, last_message, last_message_at, unread_count
  factory Conversation.fromApi(Map<String, dynamic> json) {
    return Conversation(
      id: json['id']?.toString() ?? '',
      storeId: json['store_id']?.toString() ?? '',
      storeName: json['store_name']?.toString() ?? json['store_id']?.toString() ?? '',
      lastMessage: json['last_message']?.toString() ?? '',
      // Use parseBackendTime so naive UTC timestamps (SQLite serializer
      // strips the +00:00 marker) get re-interpreted as UTC and localized,
      // instead of treated as local time and showing a constant offset off.
      lastTimestamp: parseBackendTimeOrNow(
        json['last_message_at']?.toString(),
      ),
      unreadCount: json['unread_count'] as int? ?? 0,
    );
  }

  factory Conversation.fromFirestore(String id, Map<String, dynamic> json) {
    return Conversation(
      id: id,
      storeId: json['storeId']?.toString() ?? '',
      storeName: json['storeName']?.toString() ?? '',
      customerId: json['customerId']?.toString() ?? '',
      customerName: json['customerName']?.toString() ?? '',
      lastMessage: json['lastMessage']?.toString() ?? '',
      lastTimestamp: json['lastTimestamp'] != null
          ? (json['lastTimestamp'] as dynamic).toDate()
          : DateTime.now(),
      unreadCount: json['unreadCount'] as int? ?? 0,
    );
  }

  /// Helper to get a human-readable time label in Arabic.
  String get timeLabel {
    final diff = DateTime.now().difference(lastTimestamp);
    if (diff.inMinutes < 1) return 'الآن';
    if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} د';
    if (diff.inHours < 24) return 'منذ ${diff.inHours} س';
    if (diff.inDays == 1) return 'أمس';
    if (diff.inDays < 7) return 'منذ ${diff.inDays} أيام';
    return '${lastTimestamp.day}/${lastTimestamp.month}';
  }
}

class ChatMessage {
  final String id;
  final String conversationId;
  final String senderId;
  final String text;
  final DateTime sentAt;
  final bool isMe;
  final bool isRead;

  ChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.text,
    required this.sentAt,
    required this.isMe,
    this.isRead = false,
  });

  /// Parse from backend API response.
  /// Backend fields: id, conversation_id, sender_id, content, is_read, created_at
  factory ChatMessage.fromApi(Map<String, dynamic> json, String currentUserId) {
    final senderId = json['sender_id']?.toString() ?? '';
    return ChatMessage(
      id: json['id']?.toString() ?? '',
      conversationId: json['conversation_id']?.toString() ?? '',
      senderId: senderId,
      text: json['content']?.toString() ?? '',
      sentAt: parseBackendTimeOrNow(json['created_at']?.toString()),
      isMe: senderId == currentUserId,
      isRead: json['is_read'] as bool? ?? false,
    );
  }

  factory ChatMessage.fromFirestore(String id, Map<String, dynamic> json, String currentUserId) {
    final senderId = json['senderId']?.toString() ?? '';
    return ChatMessage(
      id: id,
      conversationId: json['conversationId']?.toString() ?? '',
      senderId: senderId,
      text: json['text']?.toString() ?? '',
      sentAt: json['sentAt'] != null
          ? (json['sentAt'] as dynamic).toDate()
          : DateTime.now(),
      isMe: senderId == currentUserId,
      isRead: json['isRead'] as bool? ?? false,
    );
  }

  /// Helper to get a human-readable time label in Arabic.
  String get timeLabel {
    final diff = DateTime.now().difference(sentAt);
    if (diff.inMinutes < 1) return 'الآن';
    if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} د';
    if (diff.inHours < 24) return 'منذ ${diff.inHours} س';
    if (diff.inDays == 1) return 'أمس';
    return '${sentAt.hour}:${sentAt.minute.toString().padLeft(2, '0')}';
  }
}

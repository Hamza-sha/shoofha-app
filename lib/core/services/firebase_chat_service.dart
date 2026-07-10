import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shoofha/features/messages/domain/message_models.dart';

class FirebaseChatService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Get real-time stream of conversations where the user is a participant.
  static Stream<List<Conversation>> getConversationsStream(String userId) {
    return _db
        .collection('chats')
        .where('participants', arrayContains: userId)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => Conversation.fromFirestore(doc.id, doc.data()))
          .toList();
    });
  }

  /// Get real-time stream of messages for a specific conversation.
  static Stream<List<ChatMessage>> getMessagesStream(String chatId, String currentUserId) {
    return _db
        .collection('chats')
        .doc(chatId)
        .collection('messages')
        .orderBy('sentAt', descending: false)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => ChatMessage.fromFirestore(doc.id, doc.data(), currentUserId))
          .toList();
    });
  }

  /// Start or get an existing chat between a user and a store.
  ///
  /// `customerName` is stored on the chat doc so the merchant's inbox /
  /// chat header can show the customer's name (instead of always showing
  /// the store's own name to both sides).
  static Future<String> getOrCreateChat({
    required String userId,
    required String storeId,
    required String storeName,
    String? customerName,
  }) async {
    // Check for existing chat
    final query = await _db
        .collection('chats')
        .where('participants', arrayContains: userId)
        .get();

    for (var doc in query.docs) {
      final participants = List<String>.from(doc['participants']);
      if (participants.contains(storeId)) {
        // Backfill customerName on legacy docs that predate the field —
        // helps the merchant inbox immediately even for old conversations.
        if (customerName != null &&
            customerName.isNotEmpty &&
            (doc.data()['customerName']?.toString().isEmpty ?? true)) {
          await doc.reference.update({'customerName': customerName});
        }
        return doc.id;
      }
    }

    // Create new chat if not found
    final docRef = await _db.collection('chats').add({
      'participants': [userId, storeId],
      'storeId': storeId,
      'storeName': storeName,
      'customerId': userId,
      'customerName': customerName ?? '',
      'lastMessage': '',
      'lastTimestamp': FieldValue.serverTimestamp(),
      'unreadCount': 0,
    });

    return docRef.id;
  }

  /// Send a message to Firestore.
  static Future<void> sendMessage({
    required String chatId,
    required String senderId,
    required String text,
  }) async {
    final batch = _db.batch();

    // 1. Add message document
    final msgRef = _db.collection('chats').doc(chatId).collection('messages').doc();
    batch.set(msgRef, {
      'senderId': senderId,
      'text': text,
      'sentAt': FieldValue.serverTimestamp(),
      'isRead': false,
      'conversationId': chatId,
    });

    // 2. Update conversation summary
    final chatRef = _db.collection('chats').doc(chatId);
    batch.update(chatRef, {
      'lastMessage': text,
      'lastTimestamp': FieldValue.serverTimestamp(),
    });

    await batch.commit();
  }

  /// Mark all messages in a chat as read.
  static Future<void> markAsRead(String chatId) async {
    await _db.collection('chats').doc(chatId).update({'unreadCount': 0});
  }

  /// Update message text/content in Firestore.
  static Future<void> updateMessageContent({
    required String chatId,
    required String messageId,
    required String newText,
  }) async {
    final batch = _db.batch();
    final msgRef = _db.collection('chats').doc(chatId).collection('messages').doc(messageId);
    batch.update(msgRef, {'text': newText});

    final chatRef = _db.collection('chats').doc(chatId);
    batch.update(chatRef, {
      'lastMessage': newText,
      'lastTimestamp': FieldValue.serverTimestamp(),
    });

    await batch.commit();
  }
}

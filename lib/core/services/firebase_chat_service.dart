import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shoofha/core/config/feature_gates.dart';
import 'package:shoofha/features/messages/domain/message_models.dart';

/// Thrown when Firestore chat is contained (P0-SEC-001).
class ChatUnavailableException implements Exception {
  final String message;
  const ChatUnavailableException(this.message);

  @override
  String toString() => message;
}

class FirebaseChatService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static const String _unavailable =
      'المحادثات غير متاحة حالياً. نعمل على تفعيلها قريباً.';

  /// Single choke point for the containment gate.
  ///
  /// Guarding here rather than at each call site guarantees that no Firestore
  /// request is issued while `firebaseChatEnabled` is false — the rules would
  /// reject it anyway (that is the real security boundary), but a rejected
  /// request still costs a round trip and surfaces as an opaque
  /// permission-denied instead of an explanation.
  static void _assertChatEnabled() {
    if (!FeatureGates.firebaseChatEnabled) {
      throw const ChatUnavailableException(_unavailable);
    }
  }

  /// Get real-time stream of conversations where the user is a participant.
  static Stream<List<Conversation>> getConversationsStream(String userId) {
    // Stream.error rather than a synchronous throw: callers wire this straight
    // into .listen(), and an empty stream would look like "no conversations"
    // instead of "unavailable".
    if (!FeatureGates.firebaseChatEnabled) {
      return Stream<List<Conversation>>.error(
        const ChatUnavailableException(_unavailable),
      );
    }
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
    if (!FeatureGates.firebaseChatEnabled) {
      return Stream<List<ChatMessage>>.error(
        const ChatUnavailableException(_unavailable),
      );
    }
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
    _assertChatEnabled();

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
    _assertChatEnabled();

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
    _assertChatEnabled();
    await _db.collection('chats').doc(chatId).update({'unreadCount': 0});
  }

  /// Update message text/content in Firestore.
  static Future<void> updateMessageContent({
    required String chatId,
    required String messageId,
    required String newText,
  }) async {
    _assertChatEnabled();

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

import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shoofha/core/config/feature_gates.dart';
import 'package:shoofha/core/services/firebase_chat_service.dart';
import 'package:shoofha/features/auth/shared/providers.dart';
import 'package:shoofha/features/messages/domain/message_models.dart';
import 'package:shoofha/core/api/store_api.dart' as shoofha_store_api;

class MessagesState {
  final List<Conversation> conversations;
  final Map<String, List<ChatMessage>> messagesByConversation;
  final bool isLoading;
  final String? error;
  final String currentRole; // 'customer' or 'merchant'

  const MessagesState({
    required this.conversations,
    required this.messagesByConversation,
    this.isLoading = false,
    this.error,
    this.currentRole = 'customer',
  });

  MessagesState copyWith({
    List<Conversation>? conversations,
    Map<String, List<ChatMessage>>? messagesByConversation,
    bool? isLoading,
    String? error,
    String? currentRole,
  }) {
    return MessagesState(
      conversations: conversations ?? this.conversations,
      messagesByConversation:
          messagesByConversation ?? this.messagesByConversation,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      currentRole: currentRole ?? this.currentRole,
    );
  }
}

class MessagesController extends StateNotifier<MessagesState> {
  final Ref ref;
  StreamSubscription<List<Conversation>>? _convosSubscription;
  final Map<String, StreamSubscription<List<ChatMessage>>> _msgSubscriptions = {};
  String? _myStoreId;

  MessagesController(this.ref)
      : super(const MessagesState(
          conversations: [],
          messagesByConversation: {},
          currentRole: 'customer',
        )) {
    // Auto-detect role on construction. Previously `currentRole` defaulted
    // to 'customer' and `setRole('merchant')` had to be called manually,
    // which never happened — so merchants saw zero conversations forever.
    _autoSetRoleAndInit();
  }

  /// Backend user id of whoever is signed in. Used as the *sender* identity
  /// only for customers — merchants send as their store identity.
  String get _currentUserId => ref.read(authNotifierProvider).user?.id ?? '';

  /// The identity the chat system tags this user as.
  ///
  /// Customers are identified by their `user.id`. Merchants by their
  /// `store.id`. This split is what keeps each merchant's inbox isolated:
  /// a chat doc has `participants: [customerId, storeId]`, so a merchant
  /// can only ever see chats whose participants array contains *their*
  /// store id — never another store's. Without this, every merchant
  /// either saw nothing (filter by user.id) or every chat in the system.
  String get _chatIdentityId {
    final user = ref.read(authNotifierProvider).user;
    if (user == null) return '';
    if (user.isMerchant && _myStoreId != null && _myStoreId!.isNotEmpty) {
      return _myStoreId!;
    }
    return user.id;
  }

  /// User-facing reason shown while Firestore chat is contained (P0-SEC-001).
  static const String chatUnavailableMessage =
      'المحادثات غير متاحة حالياً. نعمل على تفعيلها قريباً.';

  Future<void> _autoSetRoleAndInit() async {
    // P0-SEC-001 containment: Firestore chat paths are denied by
    // firestore.rules, so opening a listener would only produce a permanent
    // spinner followed by a permission error. Surface the reason immediately
    // and issue no Firestore call at all.
    if (!FeatureGates.firebaseChatEnabled) {
      if (mounted) {
        state = state.copyWith(isLoading: false, error: chatUnavailableMessage);
      }
      return;
    }

    final user = ref.read(authNotifierProvider).user;
    if (user == null) return;
    if (user.isMerchant) {
      // Resolve store id BEFORE first listener fires so the inbox query
      // uses the correct identity from the start. Without the await the
      // stream would temporarily key off the merchant's user.id (no chats)
      // and only after the async returns would it re-bind to storeId.
      try {
        final storeData = await shoofha_store_api.StoreApi.getMyStore();
        _myStoreId = (storeData['id'] ?? '').toString();
      } catch (_) {
        _myStoreId = null; // No store yet → no inbox.
      }
      if (mounted) state = state.copyWith(currentRole: 'merchant');
    }
    _initConversationsListener();
  }

  void _initConversationsListener() {
    if (!FeatureGates.firebaseChatEnabled) {
      if (mounted) {
        state = state.copyWith(isLoading: false, error: chatUnavailableMessage);
      }
      return;
    }

    _convosSubscription?.cancel();
    final id = _chatIdentityId;
    if (id.isEmpty) return;

    _convosSubscription = FirebaseChatService.getConversationsStream(id)
        .listen((convos) {
      // The Firestore stream can emit AFTER the controller (or its watching
      // widget) has been disposed — typically during hot restart or
      // navigation. Writing `state` then triggers Riverpod listeners that
      // try to rebuild defunct ConsumerStatefulElements and throws a
      // `_lifecycleState != _ElementLifecycle.defunct` assertion. Skip.
      if (!mounted) return;
      state = state.copyWith(conversations: convos);
    });
  }

  /// Start listening to messages for a specific conversation.
  void listenToMessages(String conversationId) {
    if (!FeatureGates.firebaseChatEnabled) return;
    if (_msgSubscriptions.containsKey(conversationId)) return;

    _msgSubscriptions[conversationId] = FirebaseChatService.getMessagesStream(
      conversationId,
      // Pass the chat identity (storeId for merchants) — NOT the raw user id.
      // This is what drives `ChatMessage.isMe` and therefore the bubble side.
      // Without this, a merchant viewing the chat saw their own outgoing
      // messages on the customer's side because their senderId == storeId
      // didn't match the comparison currentUserId == merchantUserId.
      _chatIdentityId,
    ).listen((messages) {
      if (!mounted) return;
      state = state.copyWith(
        messagesByConversation: {
          ...state.messagesByConversation,
          conversationId: messages,
        },
      );
    });
  }

  /// Stop listening to messages for a conversation to save resources.
  void stopListeningToMessages(String conversationId) {
    _msgSubscriptions[conversationId]?.cancel();
    _msgSubscriptions.remove(conversationId);
  }

  Future<void> setRole(String role) async {
    if (state.currentRole == role) return;
    state = state.copyWith(currentRole: role);
    _initConversationsListener();
  }

  /// Start or get a chat with a specific store.
  Future<String> getOrCreateChat({
    required String storeId,
    required String storeName,
  }) async {
    // Fail loudly rather than returning a fabricated chat id that no
    // subsequent call could use.
    if (!FeatureGates.firebaseChatEnabled) {
      throw StateError(chatUnavailableMessage);
    }

    // Pass the customer's name so the merchant's inbox / chat header can
    // show who's writing instead of always falling back to the store name.
    final me = ref.read(authNotifierProvider).user;
    final chatId = await FirebaseChatService.getOrCreateChat(
      userId: _currentUserId,
      storeId: storeId,
      storeName: storeName,
      customerName: me?.name,
    );
    listenToMessages(chatId);
    return chatId;
  }

  /// Send a message to Firestore.
  ///
  /// `senderId` is the chat identity (storeId for merchants, userId for
  /// customers) so the receiving side can compute `isMe` consistently.
  /// Sending as the raw merchant userId would be invisible to the inbox
  /// query (which filters by participants = [customerId, storeId]).
  Future<bool> sendMessage({
    required String conversationId,
    required String content,
  }) async {
    // Never report a send as successful while chat is contained, and never
    // issue the Firestore write in the first place.
    if (!FeatureGates.firebaseChatEnabled) {
      state = state.copyWith(error: chatUnavailableMessage);
      return false;
    }

    try {
      // Single source of truth — _chatIdentityId already encodes the
      // role-aware switch (storeId for merchants, userId for customers).
      await FirebaseChatService.sendMessage(
        chatId: conversationId,
        senderId: _chatIdentityId,
        text: content,
      );
      return true;
    } catch (e) {
      state = state.copyWith(error: 'فشل إرسال الرسالة: $e');
      return false;
    }
  }

  Future<void> markConversationAsRead(String conversationId) async {
    if (!FeatureGates.firebaseChatEnabled) return;
    await FirebaseChatService.markAsRead(conversationId);
  }

  @override
  void dispose() {
    _convosSubscription?.cancel();
    for (var sub in _msgSubscriptions.values) {
      sub.cancel();
    }
    super.dispose();
  }

  /// Clear any error state.
  void clearError() {
    state = state.copyWith(error: null);
  }
}

final messagesControllerProvider =
    StateNotifierProvider<MessagesController, MessagesState>(
  (ref) {
    ref.watch(authNotifierProvider);
    return MessagesController(ref);
  },
);

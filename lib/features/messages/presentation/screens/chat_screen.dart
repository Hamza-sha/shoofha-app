import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shoofha/core/responsive/responsive.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/theme/design_system.dart';
import 'package:shoofha/core/widgets/premium_snackbar.dart';
import 'package:shoofha/core/widgets/shimmer_loading.dart';
import 'package:shoofha/features/main_shell/presentation/main_shell.dart';
import 'package:shoofha/features/auth/application/auth_notifier.dart';
import 'package:shoofha/features/messages/application/messages_controller.dart';
import 'package:shoofha/features/messages/domain/message_models.dart';
import 'package:shoofha/core/localization/app_localizations.dart';
import 'package:shoofha/core/api/order_api.dart';
import 'package:shoofha/core/api/product_api.dart';
import 'package:shoofha/features/store/domain/store_models.dart';
import 'package:shoofha/core/services/firebase_chat_service.dart';
import 'package:shoofha/core/utils/currency_formatter.dart';
import 'package:shoofha/core/api/upload_api.dart';

// --- Product Share Helpers ---
bool _isProductShare(String text) => text.startsWith('[PRODUCT_SHARE]:');

StoreProduct? _parseProductShare(String text) {
  try {
    final jsonStr = text.substring('[PRODUCT_SHARE]:'.length);
    final map = json.decode(jsonStr);
    return StoreProduct(
      id: map['id']?.toString() ?? '',
      storeId: map['store_id']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      description: map['desc']?.toString() ?? '',
      price: (map['price'] as num?)?.toDouble() ?? 0.0,
      imageUrl: map['image']?.toString(),
      color: Color(int.parse(map['color']?.toString() ?? '0xFF3DB0A6')),
    );
  } catch (_) {
    return null;
  }
}

String _buildProductShareText(StoreProduct p) {
  final map = {
    'id': p.id,
    'store_id': p.storeId,
    'name': p.name,
    'desc': p.description,
    'price': p.price,
    'image': p.imageUrl,
    'color': '0x${p.color.toARGB32().toRadixString(16).toUpperCase()}',
  };
  return '[PRODUCT_SHARE]:${json.encode(map)}';
}

class ChatScreen extends ConsumerStatefulWidget {
  final String conversationId;
  const ChatScreen({super.key, required this.conversationId});
  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();


  String? _storeName;
  String? _storeId;
  String? _resolvedConversationId; 

  late final MessagesController _messagesCtrl;
  bool _isTyping = false; // Typing indicator state

  String get _title {
    final isMerchant = authNotifier.user?.isMerchant == true;
    final conv = _convFromState;
    if (isMerchant) {
      final cName = conv?.customerName ?? '';
      if (cName.isNotEmpty) return cName;
      return 'الزبون';
    }
    return _storeName ?? conv?.storeName ?? 'المحادثة';
  }

  String get _resolvedStoreId =>
      _storeId ?? _convFromState?.storeId ?? widget.conversationId;

  Conversation? get _convFromState {
    final convs = ref.read(messagesControllerProvider).conversations;
    try {
      return convs.firstWhere((c) => c.id == widget.conversationId);
    } catch (_) {
      return null;
    }
  }

  Color get _color {
    const colors = [
      AppColors.teal,
      AppColors.purple,
      AppColors.orange,
      AppColors.navy,
    ];
    final idx = _title.hashCode.abs() % colors.length;
    return colors[idx];
  }

  String get _initial => _title.isNotEmpty ? _title[0] : 'S';

  @override
  void initState() {
    super.initState();
    _messagesCtrl = ref.read(messagesControllerProvider.notifier);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final ctrl = ref.read(messagesControllerProvider.notifier);
      final existingConv = _convFromState;
      if (existingConv != null) {
        if (mounted) {
          setState(() {
            _resolvedConversationId = existingConv.id;
          });
          ctrl.listenToMessages(existingConv.id);
          ctrl.markConversationAsRead(existingConv.id);
        }
        return;
      }
      
      final storeId = _storeId ?? widget.conversationId;
      final storeName = _storeName ?? (ref.read(messagesControllerProvider).conversations.any((c) => c.storeId == storeId) 
          ? ref.read(messagesControllerProvider).conversations.firstWhere((c) => c.storeId == storeId).storeName 
          : 'المتجر');

      final chatId = await ctrl.getOrCreateChat(
        storeId: storeId,
        storeName: storeName,
      );

      if (mounted) {
        setState(() {
          _resolvedConversationId = chatId;
        });
        ctrl.listenToMessages(chatId);
        ctrl.markConversationAsRead(chatId);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final extra = GoRouterState.of(context).extra;
    if (extra is Map<String, dynamic>) {
      _storeName = extra['storeName'] as String?;
      _storeId = extra['storeId'] as String?;
    }
  }

  @override
  void dispose() {
    if (_resolvedConversationId != null) {
      _messagesCtrl.stopListeningToMessages(_resolvedConversationId!);
    }
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _openStore() =>
      context.pushNamed('store', pathParameters: {'id': _resolvedStoreId});

  void _safeBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      MainShellTabs.goHome();
      context.go('/app');
    }
  }

  Future<void> _sendMessage() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    HapticFeedback.lightImpact();
    _controller.clear();

    // Trigger Typing simulation
    setState(() => _isTyping = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _isTyping = false);
    });

    final success = await ref
        .read(messagesControllerProvider.notifier)
        .sendMessage(
          conversationId: _resolvedConversationId ?? widget.conversationId,
          content: text,
        );

    if (!success && mounted) {
      PremiumSnackBar.show(
        context,
        message: AppLocalizations.of(context).tr('fail_send'),
        type: SnackBarType.error,
      );
    }

    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    }
  }

  void _sendProductMessage(StoreProduct p) async {
    final text = _buildProductShareText(p);
    final success = await ref
        .read(messagesControllerProvider.notifier)
        .sendMessage(
          conversationId: _resolvedConversationId ?? widget.conversationId,
          content: text,
        );
    if (!success && mounted) {
      PremiumSnackBar.show(context, message: 'فشل مشاركة المنتج', type: SnackBarType.error);
    }
  }

  void _showCreateOfferBottomSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return _CreateOfferBottomSheet(
          storeId: _resolvedStoreId,
          onSend: (proposal) async {
            final jsonStr = jsonEncode(proposal);
            final success = await ref
                .read(messagesControllerProvider.notifier)
                .sendMessage(
                  conversationId: _resolvedConversationId ?? widget.conversationId,
                  content: jsonStr,
                );
            if (!success && context.mounted) {
              PremiumSnackBar.show(
                context,
                message: AppLocalizations.of(context).tr('fail_send'),
                type: SnackBarType.error,
              );
            }
          },
        );
      },
    );
  }

  void _openProductSelectorSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) {
        return _ShareProductBottomSheet(
          storeId: _resolvedStoreId,
          onShare: _sendProductMessage,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = Responsive.height(context);
    final w = Responsive.width(context);
    final isMerchant = authNotifier.user?.isMerchant == true;

    final msgState = ref.watch(messagesControllerProvider);
    final effectiveConvId = _resolvedConversationId ?? widget.conversationId;
    final messages = msgState.messagesByConversation[effectiveConvId] ?? [];
    final isLoading = msgState.isLoading;

    final loc = AppLocalizations.of(context);
    String displayTitle = _title;
    if (displayTitle == 'الزبون') displayTitle = loc.tr('customer_label');
    if (displayTitle == 'المحادثة') displayTitle = loc.tr('messages');
    
    return Directionality(
      textDirection: loc.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: DesignSystem.backgroundDeepVelvet,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 18),
            onPressed: _safeBack,
          ),
          title: GestureDetector(
            onTap: _openStore,
            child: Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: _color.withValues(alpha: 0.15),
                  child: Text(_initial, style: TextStyle(color: _color, fontWeight: FontWeight.bold, fontSize: 13)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(displayTitle, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13, fontFamily: 'Cairo')),
                      const Text('نشط الآن • انقر لزيارة المتجر', style: TextStyle(color: Colors.white30, fontSize: 9.5, fontFamily: 'Cairo')),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.phone_outlined, color: Colors.white, size: 20),
              onPressed: () {
                PremiumSnackBar.show(context, message: 'الاتصال الصوتي قادم قريباً 📞', type: SnackBarType.info);
              },
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              // Message list
              Expanded(
                child: isLoading && messages.isEmpty
                    ? _ChatBubbleShimmer(h: h, w: w)
                    : ListView.builder(
                        controller: _scrollController,
                        reverse: true,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        itemCount: messages.length,
                        itemBuilder: (_, i) {
                          final msg = messages[messages.length - 1 - i];
                          final otherLabel = isMerchant ? loc.tr('customer_label') : displayTitle;
                          return _Bubble(
                            message: msg,
                            chatColor: _color,
                            senderLabel: otherLabel,
                            conversationId: effectiveConvId,
                          );
                        },
                      ),
              ),

              // Typing Indicator bubble
              if (_isTyping)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Row(
                    children: [
                      const Text('يكتب الآن... ', style: TextStyle(color: Colors.white38, fontSize: 10.5, fontFamily: 'Cairo')),
                      const SizedBox(width: 4),
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 1.5, color: AppColors.teal.withValues(alpha: 0.5)),
                      ),
                    ],
                  ),
                ),

              // Chat Input Floating Bar
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                child: GlassContainer(
                  borderRadius: BorderRadius.circular(24),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Row(
                    children: [
                      // Share button (+ selector)
                      IconButton(
                        icon: Icon(isMerchant ? Icons.add_card_rounded : Icons.add_circle_outline_rounded, color: AppColors.teal, size: 22),
                        onPressed: isMerchant ? _showCreateOfferBottomSheet : _openProductSelectorSheet,
                      ),
                      Expanded(
                        child: TextField(
                          controller: _controller,
                          minLines: 1,
                          maxLines: 4,
                          textInputAction: TextInputAction.newline,
                          style: const TextStyle(color: Colors.white, fontSize: 13, fontFamily: 'Cairo'),
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            hintText: 'اكتب رسالة هنا...',
                            hintStyle: TextStyle(color: Colors.white30, fontSize: 12),
                            contentPadding: EdgeInsets.symmetric(horizontal: 8),
                          ),
                        ),
                      ),
                      _SendBtn(onTap: _sendMessage),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Bubble extends ConsumerWidget {
  final ChatMessage message;
  final Color chatColor;
  final String senderLabel;
  final String conversationId;

  const _Bubble({
    required this.message,
    required this.chatColor,
    required this.senderLabel,
    required this.conversationId,
  });

  Future<String> _getSavedAddress() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString('shoofha_delivery_address') ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<void> _saveAddress(String address) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('shoofha_delivery_address', address);
    } catch (_) {}
  }

  Future<void> _declineProposal(BuildContext context, Map<String, dynamic> data) async {
    final updatedData = Map<String, dynamic>.from(data);
    updatedData['status'] = 'declined';
    
    try {
      await FirebaseChatService.updateMessageContent(
        chatId: conversationId,
        messageId: message.id,
        newText: jsonEncode(updatedData),
      );
      if (context.mounted) {
        PremiumSnackBar.show(context, message: 'تم رفض العرض بنجاح', type: SnackBarType.info);
      }
    } catch (e) {
      if (context.mounted) {
        PremiumSnackBar.show(context, message: 'فشل تعديل حالة العرض', type: SnackBarType.error);
      }
    }
  }

  Future<void> _acceptAndBuyProposal(BuildContext context, WidgetRef ref, Map<String, dynamic> data) async {
    final savedAddress = await _getSavedAddress();
    final addressCtrl = TextEditingController(text: savedAddress);
    
    if (!context.mounted) return;
    
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        return GlassContainer(
          borderRadius: BorderRadius.circular(24),
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('تأكيد شراء العرض الخاص', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16, fontFamily: 'Cairo')),
              const SizedBox(height: 12),
              Text(
                'عرض شراء: ${data['product_name']}\nسعر خاص: ${data['price']} د.أ × ${data['quantity']}',
                style: const TextStyle(color: Colors.white70, fontSize: 12.5, fontFamily: 'Cairo', height: 1.5),
              ),
              const SizedBox(height: 16),
              const Text('عنوان التوصيل للمنزل:', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
              const SizedBox(height: 8),
              PremiumInput(controller: addressCtrl, hint: 'أدخل تفاصيل الشارع والمدينة'),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: PremiumButton(
                      label: 'تأكيد وشراء ➔',
                      onTap: () {
                        if (addressCtrl.text.trim().isEmpty) {
                          PremiumSnackBar.show(dialogCtx, message: 'يرجى إدخال عنوان الشحن', type: SnackBarType.error);
                          return;
                        }
                        Navigator.pop(dialogCtx, true);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: PremiumButton(
                      label: 'إلغاء',
                      isSecondary: true,
                      onTap: () => Navigator.pop(dialogCtx, false),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );

    if (confirmed == true && context.mounted) {
      final address = addressCtrl.text.trim();
      await _saveAddress(address);
      
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator(color: AppColors.teal)),
      );

      try {
        await OrderApi.createOrder(
          storeId: data['store_id']?.toString() ?? '',
          items: [
            {
              'product_id': data['product_id']?.toString() ?? '',
              'quantity': (data['quantity'] as num).toInt(),
              'price': (data['price'] as num).toDouble(),
            }
          ],
          deliveryAddress: address,
          notes: data['notes']?.toString() ?? '',
        );

        final updatedData = Map<String, dynamic>.from(data);
        updatedData['status'] = 'accepted';
        await FirebaseChatService.updateMessageContent(
          chatId: conversationId,
          messageId: message.id,
          newText: jsonEncode(updatedData),
        );

        if (context.mounted) {
          Navigator.pop(context); // close loader
          PremiumSnackBar.show(context, message: 'تم إنشاء الطلب بنجاح!', type: SnackBarType.success);
        }
      } catch (e) {
        if (context.mounted) {
          Navigator.pop(context); // close loader
          PremiumSnackBar.show(context, message: 'فشل إنشاء الطلب: ${e.toString()}', type: SnackBarType.error);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final w = Responsive.width(context);
    final isMe = message.isMe;

    final text = message.text;
    final isProposal = text.startsWith('{') && text.endsWith('}') && text.contains('"_type":"proposal"');
    final isProduct = _isProductShare(text);

    Map<String, dynamic>? proposalData;
    if (isProposal) {
      try {
        proposalData = jsonDecode(text) as Map<String, dynamic>;
      } catch (_) {}
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Align(
        alignment: isMe ? Alignment.centerLeft : Alignment.centerRight,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: w * 0.78),
          child: Column(
            crossAxisAlignment: isMe ? CrossAxisAlignment.start : CrossAxisAlignment.end,
            children: [
              if (!isMe)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(senderLabel, style: const TextStyle(color: AppColors.purple, fontWeight: FontWeight.bold, fontSize: 10, fontFamily: 'Cairo')),
                ),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isProduct
                      ? Colors.transparent
                      : (isMe
                          ? AppColors.purple.withValues(alpha: 0.15)
                          : Colors.white.withValues(alpha: 0.03)),
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(16),
                    topRight: const Radius.circular(16),
                    bottomLeft: isMe ? const Radius.circular(4) : const Radius.circular(16),
                    bottomRight: isMe ? const Radius.circular(16) : const Radius.circular(4),
                  ),
                  border: isProduct ? null : Border.all(color: Colors.white10),
                ),
                child: isProduct
                    ? _buildProductShareBubble(text)
                    : proposalData != null
                        ? _buildProposalBubble(context, ref, proposalData)
                        : Text(text, style: const TextStyle(color: Colors.white, fontSize: 12.5, fontFamily: 'Cairo', height: 1.4)),
              ),
              const SizedBox(height: 3),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isMe)
                    Icon(
                      message.isRead ? Icons.done_all_rounded : Icons.done_rounded,
                      size: 13,
                      color: message.isRead ? AppColors.teal : Colors.white30,
                    ),
                  const SizedBox(width: 6),
                  Text(message.timeLabel, style: const TextStyle(color: Colors.white24, fontSize: 9, fontFamily: 'Cairo')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProductShareBubble(String rawText) {
    final p = _parseProductShare(rawText);
    if (p == null) return const Text('[خطأ في قراءة رابط المنتج]', style: TextStyle(color: Colors.white38));
    return _ProductShareBubble(product: p);
  }

  Widget _buildProposalBubble(BuildContext context, WidgetRef ref, Map<String, dynamic> data) {
    final isMe = message.isMe;
    final status = data['status'] ?? 'pending';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.add_card_rounded, color: AppColors.teal, size: 20),
            SizedBox(width: 8),
            Text('عرض شراء خاص 🎟️', style: TextStyle(color: AppColors.teal, fontWeight: FontWeight.bold, fontSize: 13, fontFamily: 'Cairo')),
          ],
        ),
        const Divider(color: Colors.white12, height: 18),
        Text(data['product_name'] ?? 'منتج خاص', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13, fontFamily: 'Cairo')),
        const SizedBox(height: 4),
        Text('السعر: ${data['price']} د.أ × ${data['quantity']}', style: const TextStyle(color: Colors.white60, fontSize: 11, fontFamily: 'Cairo')),
        Text('التوصيل: ${data['delivery_fee']} د.أ', style: const TextStyle(color: Colors.white60, fontSize: 11, fontFamily: 'Cairo')),
        const SizedBox(height: 6),
        Text('الإجمالي الكلي: ${CurrencyFormatter.format((data['price'] * data['quantity']) + data['delivery_fee'])}', style: const TextStyle(color: AppColors.orange, fontWeight: FontWeight.bold, fontSize: 13, fontFamily: 'Cairo')),
        if (data['notes']?.toString().isNotEmpty == true) ...[
          const SizedBox(height: 6),
          Text('ملاحظة: ${data['notes']}', style: const TextStyle(color: Colors.white30, fontStyle: FontStyle.italic, fontSize: 10.5, fontFamily: 'Cairo')),
        ],
        const SizedBox(height: 14),

        if (status == 'pending') ...[
          if (isMe)
            const Text('⌛ بانتظار قبول العميل للمقترح', style: TextStyle(color: AppColors.orange, fontSize: 11, fontFamily: 'Cairo'))
          else
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.teal,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    onPressed: () => _acceptAndBuyProposal(context, ref, data),
                    child: const Text('قبول وشراء', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11.5, fontFamily: 'Cairo')),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.redAccent),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                  onPressed: () => _declineProposal(context, data),
                  child: const Text('رفض', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 11.5, fontFamily: 'Cairo')),
                ),
              ],
            ),
        ] else if (status == 'accepted') ...[
          const Text('✅ تم قبول العرض وإتمام الشراء بنجاح', style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 11.5, fontFamily: 'Cairo'))
        ] else ...[
          const Text('❌ تم رفض العرض الخاص', style: TextStyle(color: Colors.white38, fontSize: 11.5, fontFamily: 'Cairo'))
        ],
      ],
    );
  }
}

class _ProductShareBubble extends StatelessWidget {
  final StoreProduct product;
  const _ProductShareBubble({required this.product});

  @override
  Widget build(BuildContext context) {
    final hasImg = product.imageUrl != null && product.imageUrl!.isNotEmpty;
    return Container(
      width: 220,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Image
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
            child: SizedBox(
              height: 110,
              width: double.infinity,
              child: hasImg
                  ? Image.network(
                      UploadApi.fullUrl(product.imageUrl!),
                      fit: BoxFit.cover,
                    )
                  : Container(
                      color: product.color.withValues(alpha: 0.15),
                      child: Icon(Icons.shopping_bag_outlined, color: product.color, size: 32),
                    ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12, fontFamily: 'Cairo'),
                ),
                const SizedBox(height: 2),
                Text(
                  CurrencyFormatter.format(product.price),
                  style: const TextStyle(color: AppColors.teal, fontWeight: FontWeight.bold, fontSize: 11.5),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 34,
                  child: PremiumButton(
                    label: 'عرض المنتج ➔',
                    onTap: () {
                      context.push('/product/${product.id}');
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SendBtn extends StatefulWidget {
  final VoidCallback onTap;
  const _SendBtn({required this.onTap});
  @override
  State<_SendBtn> createState() => _SendBtnState();
}

class _SendBtnState extends State<_SendBtn> {
  double _scale = 1.0;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _scale = 0.9),
      onTapUp: (_) => setState(() => _scale = 1.0),
      onTapCancel: () => setState(() => _scale = 1.0),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _scale,
        duration: const Duration(milliseconds: 100),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [AppColors.teal, AppColors.purple],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
          ),
          child: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
        ),
      ),
    );
  }
}

class _ChatBubbleShimmer extends StatelessWidget {
  final double h, w;
  const _ChatBubbleShimmer({required this.h, required this.w});

  @override
  Widget build(BuildContext context) {
    final pattern = <(double, bool)>[
      (0.55, true),
      (0.40, false),
      (0.62, false),
      (0.48, true),
      (0.35, true),
      (0.55, false),
    ];
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: pattern.length,
      itemBuilder: (_, i) {
        final (fraction, isMe) = pattern[i];
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            mainAxisAlignment: isMe ? MainAxisAlignment.start : MainAxisAlignment.end,
            children: [
              ShimmerBox(
                width: w * fraction,
                height: 48,
                borderRadius: 16,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ShareProductBottomSheet extends StatefulWidget {
  final String storeId;
  final Function(StoreProduct p) onShare;
  const _ShareProductBottomSheet({required this.storeId, required this.onShare});

  @override
  State<_ShareProductBottomSheet> createState() => _ShareProductBottomSheetState();
}

class _ShareProductBottomSheetState extends State<_ShareProductBottomSheet> {
  bool _isLoading = true;
  List<StoreProduct> _products = [];

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  Future<void> _loadProducts() async {
    try {
      final res = await ProductApi.listProducts(storeId: widget.storeId);
      final list = (res['products'] as List?) ?? [];
      final loaded = list.map((p) => StoreProduct.fromApi(p as Map<String, dynamic>)).toList();
      if (mounted) {
        setState(() {
          _products = loaded;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      padding: const EdgeInsets.all(16),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('مشاركة منتج في المحادثة', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14, fontFamily: 'Cairo')),
          const SizedBox(height: 12),
          if (_isLoading)
            const Center(child: CircularProgressIndicator(color: AppColors.teal))
          else if (_products.isEmpty)
            const Center(child: Text('لا توجد منتجات متوفرة حالياً.', style: TextStyle(color: Colors.white38, fontSize: 11, fontFamily: 'Cairo')))
          else
            SizedBox(
              height: 130,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _products.length,
                itemBuilder: (context, index) {
                  final p = _products[index];
                  final hasImg = p.imageUrl != null && p.imageUrl!.isNotEmpty;
                  return GestureDetector(
                    onTap: () {
                      widget.onShare(p);
                      Navigator.pop(context);
                    },
                    child: Container(
                      width: 95,
                      margin: const EdgeInsets.only(left: 12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.02),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white10),
                      ),
                      child: Column(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
                              child: hasImg
                                  ? Image.network(UploadApi.fullUrl(p.imageUrl!), fit: BoxFit.cover, width: double.infinity)
                                  : Container(color: p.color.withValues(alpha: 0.15), child: Icon(Icons.shopping_bag_outlined, color: p.color, size: 24)),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(4.0),
                            child: Text(
                              p.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white70, fontSize: 9.5, fontFamily: 'Cairo'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _CreateOfferBottomSheet extends StatefulWidget {
  final String storeId;
  final Function(Map<String, dynamic> proposal) onSend;
  const _CreateOfferBottomSheet({required this.storeId, required this.onSend});

  @override
  State<_CreateOfferBottomSheet> createState() => _CreateOfferBottomSheetState();
}

class _CreateOfferBottomSheetState extends State<_CreateOfferBottomSheet> {
  bool _isLoading = true;
  List<dynamic> _products = [];
  String? _error;
  
  Map<String, dynamic>? _selectedProduct;
  
  final _priceCtrl = TextEditingController();
  final _deliveryCtrl = TextEditingController(text: '2.0');
  final _notesCtrl = TextEditingController();
  int _quantity = 1;

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  Future<void> _loadProducts() async {
    try {
      final res = await ProductApi.listProducts(storeId: widget.storeId);
      final list = res['products'] as List?;
      if (mounted) {
        setState(() {
          _products = list ?? [];
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'فشل تحميل المنتجات';
          _isLoading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _priceCtrl.dispose();
    _deliveryCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _selectProduct(Map<String, dynamic> product) {
    setState(() {
      _selectedProduct = product;
      final price = product['discount_price'] ?? product['price'];
      _priceCtrl.text = price.toString();
    });
  }

  void _submit() {
    if (_selectedProduct == null) return;
    final price = double.tryParse(_priceCtrl.text) ?? 0.0;
    final delivery = double.tryParse(_deliveryCtrl.text) ?? 0.0;
    if (price <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يرجى إدخال سعر صالح')),
      );
      return;
    }
    
    final proposal = {
      '_type': 'proposal',
      'product_id': _selectedProduct!['id'],
      'product_name': _selectedProduct!['name'],
      'price': price,
      'quantity': _quantity,
      'delivery_fee': delivery,
      'notes': _notesCtrl.text.trim(),
      'status': 'pending',
      'store_id': widget.storeId,
    };
    
    widget.onSend(proposal);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.of(context).size.height;
    
    return GlassContainer(
      height: h * 0.7,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _selectedProduct == null ? 'اختر منتجاً للعرض' : 'تفاصيل العرض الخاص',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16, fontFamily: 'Cairo'),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: Colors.white70),
                  onPressed: () => Navigator.pop(context),
                )
              ],
            ),
            const Divider(color: Colors.white12),
            Expanded(
              child: _selectedProduct == null
                  ? _buildProductSelector()
                  : _buildOfferEditor(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductSelector() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: AppColors.teal));
    }
    if (_error != null) {
      return Center(child: Text(_error!, style: const TextStyle(color: Colors.white38, fontFamily: 'Cairo')));
    }
    if (_products.isEmpty) {
      return const Center(child: Text('لا توجد منتجات في متجرك حالياً', style: TextStyle(color: Colors.white38, fontFamily: 'Cairo')));
    }
    
    return ListView.builder(
      itemCount: _products.length,
      itemBuilder: (context, index) {
        final product = _products[index] as Map<String, dynamic>;
        final price = product['discount_price'] ?? product['price'];
        return ListTile(
          onTap: () => _selectProduct(product),
          leading: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              color: Colors.white.withValues(alpha: 0.02),
            ),
            child: product['image_url'] != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(product['image_url'], fit: BoxFit.cover),
                  )
                : const Icon(Icons.image, color: Colors.white24),
          ),
          title: Text(
            product['name'] ?? '',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 13),
          ),
          subtitle: Text(
            '$price د.أ',
            style: const TextStyle(color: AppColors.teal, fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 12),
          ),
          trailing: const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white24, size: 14),
        );
      },
    );
  }

  Widget _buildOfferEditor() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.teal.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.teal.withValues(alpha: 0.15)),
            ),
            child: Row(
              children: [
                const Icon(Icons.check_circle, color: AppColors.teal),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _selectedProduct!['name'] ?? '',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13.5, fontFamily: 'Cairo'),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _selectedProduct = null),
                  child: const Text('تغيير', style: TextStyle(color: Colors.redAccent, fontFamily: 'Cairo', fontSize: 12)),
                )
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text('السعر المعروض للعميل (دينار)', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 12)),
          const SizedBox(height: 8),
          PremiumInput(controller: _priceCtrl, hint: 'أدخل السعر المقترح', keyboardType: const TextInputType.numberWithOptions(decimal: true)),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('الكمية المطلوبة', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 12)),
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline, color: Colors.white38),
                    onPressed: () {
                      if (_quantity > 1) {
                        setState(() => _quantity--);
                      }
                    },
                  ),
                  Text('$_quantity', style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold, fontFamily: 'Cairo')),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline, color: Colors.white38),
                    onPressed: () {
                      setState(() => _quantity++);
                    },
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text('أجور التوصيل (دينار)', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 12)),
          const SizedBox(height: 8),
          PremiumInput(controller: _deliveryCtrl, hint: 'رسوم الشحن والتوصيل', keyboardType: const TextInputType.numberWithOptions(decimal: true)),
          const SizedBox(height: 16),
          const Text('ملاحظات خاصة بالعرض', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontFamily: 'Cairo', fontSize: 12)),
          const SizedBox(height: 8),
          PremiumInput(controller: _notesCtrl, hint: 'مثال: يشمل الهدايا الإضافية، أو توصيل مستعجل'),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: PremiumButton(
              label: 'إرسال العرض في المحادثة',
              onTap: _submit,
            ),
          ),
        ],
      ),
    );
  }
}

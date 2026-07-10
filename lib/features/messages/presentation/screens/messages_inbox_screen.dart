import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/theme/design_system.dart';
import 'package:shoofha/features/auth/application/auth_notifier.dart';
import 'package:shoofha/features/main_shell/presentation/main_shell.dart';
import 'package:shoofha/features/messages/application/messages_controller.dart';
import 'package:shoofha/core/localization/app_localizations.dart';
import 'package:shoofha/core/widgets/shimmer_loading.dart';

class MessagesInboxScreen extends ConsumerStatefulWidget {
  const MessagesInboxScreen({super.key});
  @override
  ConsumerState<MessagesInboxScreen> createState() =>
      _MessagesInboxScreenState();
}

class _MessagesInboxScreenState extends ConsumerState<MessagesInboxScreen>
    with TickerProviderStateMixin {
  String _query = '';

  late final AnimationController _headerController;
  late final Animation<double> _headerOpacity;
  late final AnimationController _listController;
  late final Animation<double> _listOpacity;
  late final Animation<Offset> _listSlide;

  @override
  void initState() {
    super.initState();
    _headerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _headerOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _headerController, curve: Curves.easeOut),
    );

    _listController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _listOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _listController, curve: Curves.easeOut),
    );
    _listSlide = Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero).animate(
      CurvedAnimation(parent: _listController, curve: Curves.easeOutCubic),
    );

    _startEntrance();
  }

  Future<void> _startEntrance() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    if (!mounted) return;
    _headerController.forward();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted) return;
    _listController.forward();
  }

  @override
  void dispose() {
    _headerController.dispose();
    _listController.dispose();
    super.dispose();
  }

  void _safeBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      MainShellTabs.goHome();
      context.go('/app');
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final msgState = ref.watch(messagesControllerProvider);
    final conversations = msgState.conversations;
    final isLoading = msgState.isLoading;

    final filtered = _query.trim().isEmpty
        ? conversations
        : conversations.where((c) {
            final q = _query.trim().toLowerCase();
            return c.storeName.toLowerCase().contains(q) ||
                c.lastMessage.toLowerCase().contains(q);
          }).toList();

    return Directionality(
      textDirection: loc.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: DesignSystem.backgroundDeepVelvet,
        appBar: AppBar(
          title: const Text('الرسائل والمحادثات', style: TextStyle(color: Colors.white, fontFamily: 'Cairo', fontSize: 16)),
          centerTitle: true,
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 18),
            onPressed: _safeBack,
          ),
        ),
        body: Column(
          children: [
            // Search Input Header
            FadeTransition(
              opacity: _headerOpacity,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: PremiumInput(
                  controller: TextEditingController(text: _query)..selection = TextSelection.collapsed(offset: _query.length),
                  hint: 'ابحث عن متجر أو رسالة...',
                  icon: Icons.search_rounded,
                  keyboardType: TextInputType.text,
                  onChanged: (val) {
                    setState(() {
                      _query = val;
                    });
                  },
                ),
              ),
            ),

            // Chats List
            Expanded(
              child: SlideTransition(
                position: _listSlide,
                child: FadeTransition(
                  opacity: _listOpacity,
                  child: isLoading
                      ? _buildShimmerLoader()
                      : filtered.isEmpty
                          ? PremiumStatusView(
                              icon: Icons.chat_bubble_outline_rounded,
                              iconColor: AppColors.teal,
                              title: 'لا محادثات بعد',
                              desc: 'ابدأ بالدردشة مع المتاجر للاستفسار عن المقاسات أو الأناقة.',
                              actionLabel: 'تصفح المتاجر',
                              onAction: () => MainShellTabs.goExplore(),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                              itemCount: filtered.length,
                              itemBuilder: (context, index) {
                                final conv = filtered[index];
                                final isMerchant = authNotifier.user?.isMerchant == true;
                                final displayName = isMerchant ? (conv.customerName.isNotEmpty ? conv.customerName : 'الزبون') : conv.storeName;
                                final avatarColor = Colors.primaries[displayName.hashCode.abs() % Colors.primaries.length];

                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: GestureDetector(
                                    onTap: () {
                                      HapticFeedback.lightImpact();
                                      context.push('/chat/${conv.id}?name=${Uri.encodeComponent(displayName)}');
                                    },
                                    child: GlassContainer(
                                      padding: const EdgeInsets.all(14),
                                      borderRadius: BorderRadius.circular(18),
                                      child: Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 22,
                                            backgroundColor: avatarColor.withValues(alpha: 0.15),
                                            child: Text(
                                              displayName.isNotEmpty ? displayName[0].toUpperCase() : '?',
                                              style: TextStyle(color: avatarColor, fontWeight: FontWeight.bold, fontSize: 16),
                                            ),
                                          ),
                                          const SizedBox(width: 14),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                                  children: [
                                                    Expanded(
                                                      child: Row(
                                                        children: [
                                                          Text(
                                                            displayName,
                                                            maxLines: 1,
                                                            overflow: TextOverflow.ellipsis,
                                                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13, fontFamily: 'Cairo'),
                                                          ),
                                                          if (!isMerchant) ...[
                                                            const SizedBox(width: 4),
                                                            const Icon(Icons.verified_rounded, color: Colors.blueAccent, size: 14),
                                                          ],
                                                        ],
                                                      ),
                                                    ),
                                                    Text(
                                                      conv.timeLabel,
                                                      style: const TextStyle(color: Colors.white30, fontSize: 9.5, fontFamily: 'Cairo'),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  conv.lastMessage,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(color: Colors.white54, fontSize: 11, fontFamily: 'Cairo'),
                                                ),
                                              ],
                                            ),
                                          ),
                                          if (conv.unreadCount > 0) ...[
                                            const SizedBox(width: 12),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: AppColors.orange,
                                                borderRadius: BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                '${conv.unreadCount}',
                                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 9),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShimmerLoader() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: 5,
      itemBuilder: (context, index) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: GlassContainer(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const ShimmerBox(width: 44, height: 44, borderRadius: 999),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        ShimmerBox(width: MediaQuery.sizeOf(context).width * 0.35, height: 16),
                        const ShimmerBox(width: 40, height: 12),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ShimmerBox(width: MediaQuery.sizeOf(context).width * 0.5, height: 12),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

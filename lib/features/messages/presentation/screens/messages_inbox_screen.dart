// ignore_for_file: deprecated_member_use

import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:shoofha/core/responsive/responsive.dart';
import 'package:shoofha/core/auth/guest_guard.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/features/main_shell/presentation/main_shell.dart';

class MessagesInboxScreen extends StatefulWidget {
  const MessagesInboxScreen({super.key});
  @override
  State<MessagesInboxScreen> createState() => _MessagesInboxScreenState();
}

class _MessagesInboxScreenState extends State<MessagesInboxScreen>
    with TickerProviderStateMixin {
  String _query = '';

  late final AnimationController _bgController;
  late final AnimationController _headerController;
  late final Animation<double> _headerOpacity;
  late final Animation<Offset> _headerSlide;
  late final AnimationController _listController;
  late final Animation<double> _listOpacity;
  late final Animation<Offset> _listSlide;

  @override
  void initState() {
    super.initState();
    _bgController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat(reverse: true);

    _headerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _headerOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _headerController, curve: Curves.easeOut),
    );
    _headerSlide =
        Tween<Offset>(begin: const Offset(-0.04, 0), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _headerController,
            curve: Curves.easeOutCubic,
          ),
        );

    _listController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _listOpacity = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _listController, curve: Curves.easeOut));
    _listSlide = Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero)
        .animate(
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
    _bgController.dispose();
    _headerController.dispose();
    _listController.dispose();
    super.dispose();
  }

  void _safeBack() {
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
    } else {
      MainShellTabs.goHome();
      context.go('/app');
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = Responsive.width(context);
    final h = Responsive.height(context);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final px = w * 0.05;

    final conversations = _dummyConversations;
    final filtered = _query.trim().isEmpty
        ? conversations
        : conversations.where((c) {
            final q = _query.trim().toLowerCase();
            return c.name.toLowerCase().contains(q) ||
                c.lastMessage.toLowerCase().contains(q);
          }).toList();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: cs.surface,
        body: Stack(
          children: [
            // خلفية ديناميكية
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _bgController,
                builder: (_, __) => CustomPaint(
                  painter: _MsgBgPainter(
                    progress: _bgController.value,
                    brightness: theme.brightness,
                  ),
                ),
              ),
            ),

            SafeArea(
              child: Column(
                children: [
                  // الهيدر
                  Padding(
                    padding: EdgeInsets.fromLTRB(px, h * 0.02, px, 0),
                    child: SlideTransition(
                      position: _headerSlide,
                      child: FadeTransition(
                        opacity: _headerOpacity,
                        child: Row(
                          children: [
                            GestureDetector(
                              onTap: _safeBack,
                              child: Container(
                                padding: EdgeInsets.all(h * 0.01),
                                decoration: BoxDecoration(
                                  color: cs.surfaceContainerHighest.withOpacity(
                                    isLight ? 0.5 : 0.12,
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    h * 0.012,
                                  ),
                                  border: Border.all(
                                    color: cs.outline.withOpacity(0.08),
                                  ),
                                ),
                                child: Icon(
                                  Icons.arrow_back_ios_new_rounded,
                                  size: h * 0.022,
                                  color: cs.onSurface.withOpacity(0.7),
                                ),
                              ),
                            ),
                            SizedBox(width: w * 0.03),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'الرسائل',
                                    style: theme.textTheme.headlineSmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: -0.3,
                                        ),
                                  ),
                                  SizedBox(height: h * 0.003),
                                  Text(
                                    'تابع محادثاتك مع المتاجر',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: cs.onSurface.withOpacity(0.5),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.forum_outlined,
                              color: cs.onSurface.withOpacity(0.3),
                              size: h * 0.026,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  SizedBox(height: h * 0.015),

                  // البحث
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: px),
                    child: FadeTransition(
                      opacity: _headerOpacity,
                      child: Container(
                        height: h * 0.052,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(h * 0.026),
                          color: isLight
                              ? cs.surfaceContainerHighest.withOpacity(0.4)
                              : cs.surfaceContainerHighest.withOpacity(0.12),
                          border: Border.all(
                            color: cs.outline.withOpacity(0.08),
                          ),
                        ),
                        padding: EdgeInsets.symmetric(horizontal: w * 0.04),
                        child: Row(
                          children: [
                            Icon(
                              Icons.search_rounded,
                              size: h * 0.022,
                              color: cs.onSurface.withOpacity(0.4),
                            ),
                            SizedBox(width: w * 0.02),
                            Expanded(
                              child: TextField(
                                onChanged: (v) => setState(() => _query = v),
                                textInputAction: TextInputAction.search,
                                style: theme.textTheme.bodyMedium,
                                decoration: InputDecoration(
                                  isCollapsed: true,
                                  border: InputBorder.none,
                                  hintText: 'ابحث عن محادثة...',
                                  hintStyle: theme.textTheme.bodyMedium
                                      ?.copyWith(
                                        color: cs.onSurface.withOpacity(0.3),
                                      ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  SizedBox(height: h * 0.01),

                  // القائمة
                  Expanded(
                    child: SlideTransition(
                      position: _listSlide,
                      child: FadeTransition(
                        opacity: _listOpacity,
                        child: filtered.isEmpty
                            ? _EmptyInbox(
                                isSearching: _query.trim().isNotEmpty,
                                onCta: () {
                                  MainShellTabs.goExplore();
                                  context.go('/app');
                                },
                              )
                            : ListView.separated(
                                padding: EdgeInsets.fromLTRB(
                                  px,
                                  h * 0.008,
                                  px,
                                  h * 0.03,
                                ),
                                itemCount: filtered.length,
                                separatorBuilder: (_, __) =>
                                    SizedBox(height: h * 0.01),
                                itemBuilder: (_, i) =>
                                    _ConvTile(conv: filtered[i]),
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: () async {
            final ok = await requireLogin(context);
            if (!ok || !context.mounted) return;
            ScaffoldMessenger.of(context)
              ..clearSnackBars()
              ..showSnackBar(
                const SnackBar(content: Text('قريباً: محادثة جديدة ✨')),
              );
          },
          backgroundColor: AppColors.teal,
          child: const Icon(Icons.edit_rounded, color: Colors.white),
        ),
      ),
    );
  }
}

// ================================================================

class _ConvTile extends StatefulWidget {
  final _Conversation conv;
  const _ConvTile({required this.conv});
  @override
  State<_ConvTile> createState() => _ConvTileState();
}

class _ConvTileState extends State<_ConvTile> {
  double _scale = 1.0;

  @override
  Widget build(BuildContext context) {
    final h = Responsive.height(context);
    final w = Responsive.width(context);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final conv = widget.conv;
    final hasUnread = conv.unreadCount > 0;

    return GestureDetector(
      onTapDown: (_) => setState(() => _scale = 0.98),
      onTapUp: (_) => setState(() => _scale = 1.0),
      onTapCancel: () => setState(() => _scale = 1.0),
      onTap: () async {
        HapticFeedback.selectionClick();
        final ok = await requireLogin(context);
        if (!ok || !context.mounted) return;
        context.pushNamed('chat', pathParameters: {'id': conv.id});
      },
      child: AnimatedScale(
        scale: _scale,
        duration: const Duration(milliseconds: 100),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: w * 0.035,
            vertical: h * 0.014,
          ),
          decoration: BoxDecoration(
            color: isLight
                ? theme.cardColor
                : cs.surfaceContainerHighest.withOpacity(0.1),
            borderRadius: BorderRadius.circular(h * 0.018),
            border: Border.all(
              color: cs.outline.withOpacity(hasUnread ? 0.12 : 0.06),
            ),
          ),
          child: Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: h * 0.055,
                    height: h * 0.055,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: conv.color.withOpacity(0.12),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      conv.name.isNotEmpty ? conv.name[0] : 'S',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: conv.color,
                      ),
                    ),
                  ),
                  if (conv.isOnline)
                    Positioned(
                      bottom: 0,
                      left: 0,
                      child: Container(
                        width: h * 0.015,
                        height: h * 0.015,
                        decoration: BoxDecoration(
                          color: Colors.green,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: theme.scaffoldBackgroundColor,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              SizedBox(width: w * 0.03),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            conv.name,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: hasUnread
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(
                          conv.timeLabel,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurface.withOpacity(0.4),
                            fontSize: h * 0.013,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: h * 0.004),
                    Text(
                      conv.lastMessage,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurface.withOpacity(hasUnread ? 0.75 : 0.5),
                        fontWeight: hasUnread
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (hasUnread) ...[
                SizedBox(width: w * 0.02),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: w * 0.02,
                    vertical: h * 0.003,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.teal,
                    borderRadius: BorderRadius.circular(h * 0.01),
                  ),
                  child: Text(
                    conv.unreadCount.toString(),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: h * 0.013,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyInbox extends StatelessWidget {
  final bool isSearching;
  final VoidCallback onCta;
  const _EmptyInbox({required this.isSearching, required this.onCta});

  @override
  Widget build(BuildContext context) {
    final h = Responsive.height(context);
    final w = Responsive.width(context);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: w * 0.1),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isSearching
                  ? Icons.search_off_rounded
                  : Icons.chat_bubble_outline_rounded,
              size: h * 0.06,
              color: cs.onSurface.withOpacity(0.2),
            ),
            SizedBox(height: h * 0.015),
            Text(
              isSearching ? 'ما لقينا نتائج' : 'ما عندك رسائل بعد',
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: cs.onSurface.withOpacity(0.5),
              ),
            ),
            SizedBox(height: h * 0.008),
            Text(
              isSearching ? 'جرب كلمة ثانية' : 'تابع متاجر وتفاعل مع العروض',
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurface.withOpacity(0.35),
              ),
            ),
            if (!isSearching) ...[
              SizedBox(height: h * 0.02),
              SizedBox(
                width: w * 0.5,
                height: h * 0.048,
                child: FilledButton(
                  onPressed: onCta,
                  child: const Text('استكشف الآن'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---- Models ----
class _Conversation {
  final String id, name, lastMessage, timeLabel;
  final int unreadCount;
  final Color color;
  final bool isOnline;
  _Conversation({
    required this.id,
    required this.name,
    required this.lastMessage,
    required this.timeLabel,
    required this.unreadCount,
    required this.color,
    this.isOnline = false,
  });
}

final List<_Conversation> _dummyConversations = [
  _Conversation(
    id: 'coffee-mood',
    name: 'Coffee Mood',
    lastMessage: 'أكيد، العرض شغال لليوم 👌',
    timeLabel: 'قبل 10 د',
    unreadCount: 2,
    color: const Color(0xFF6A1B9A),
    isOnline: true,
  ),
  _Conversation(
    id: 'fit-zone',
    name: 'Fit Zone Gym',
    lastMessage: 'موعد حصتك اليوم الساعة 7 مساءً.',
    timeLabel: 'اليوم',
    unreadCount: 0,
    color: const Color(0xFF1B5E20),
  ),
  _Conversation(
    id: 'pizza-house',
    name: 'Pizza House',
    lastMessage: 'تم تأكيد طلبك ورح يوصل خلال 35 دقيقة.',
    timeLabel: 'أمس',
    unreadCount: 1,
    color: const Color(0xFFD32F2F),
  ),
  _Conversation(
    id: 'tech-corner',
    name: 'Tech Corner',
    lastMessage: 'الباور بانك عليه ضمان سنة كاملة.',
    timeLabel: 'منذ 3 أيام',
    unreadCount: 0,
    color: const Color(0xFF0D47A1),
  ),
];

class _MsgBgPainter extends CustomPainter {
  final double progress;
  final Brightness brightness;
  _MsgBgPainter({required this.progress, required this.brightness});
  @override
  void paint(Canvas canvas, Size size) {
    final isLight = brightness == Brightness.light;
    final w = size.width;
    final h = size.height;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()..color = isLight ? Colors.white : const Color(0xFF050816),
    );
    final bx = w * (0.85 + sin(progress * pi) * 0.06);
    final by = h * (0.05 + sin(progress * pi * 0.7) * 0.03);
    canvas.drawCircle(
      Offset(bx, by),
      w * 0.35,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                AppColors.purple.withOpacity(isLight ? 0.04 : 0.07),
                Colors.transparent,
              ],
            ).createShader(
              Rect.fromCircle(center: Offset(bx, by), radius: w * 0.35),
            ),
    );
    final b2x = w * (0.1 + cos(progress * pi * 0.5) * 0.04);
    final b2y = h * (0.6 + sin(progress * pi * 0.3) * 0.03);
    canvas.drawCircle(
      Offset(b2x, b2y),
      w * 0.3,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                AppColors.teal.withOpacity(isLight ? 0.03 : 0.05),
                Colors.transparent,
              ],
            ).createShader(
              Rect.fromCircle(center: Offset(b2x, b2y), radius: w * 0.3),
            ),
    );
    final dp = Paint()
      ..color = AppColors.teal.withOpacity(isLight ? 0.04 : 0.03);
    final rng = Random(42);
    for (int i = 0; i < 5; i++)
      canvas.drawCircle(
        Offset(rng.nextDouble() * w, rng.nextDouble() * h * 0.3),
        w * (0.003 + rng.nextDouble() * 0.005),
        dp,
      );
  }

  @override
  bool shouldRepaint(covariant _MsgBgPainter o) =>
      o.progress != progress || o.brightness != brightness;
}

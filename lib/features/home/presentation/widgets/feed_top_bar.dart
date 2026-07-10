import 'dart:ui';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:shoofha/core/responsive/responsive.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/core/api/live_api.dart';

class FeedTopBar extends StatefulWidget {
  final String currentMode;
  final int unreadCount;
  final VoidCallback onForYouTap, onFollowingTap, onMessagesTap;
  final ValueChanged<String>? onCategorySuggestionTap;

  const FeedTopBar({
    super.key,
    required this.currentMode,
    required this.unreadCount,
    required this.onForYouTap,
    required this.onFollowingTap,
    required this.onMessagesTap,
    this.onCategorySuggestionTap,
  });

  @override
  State<FeedTopBar> createState() => _FeedTopBarState();
}

class _FeedTopBarState extends State<FeedTopBar>
    with TickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;

  late final AnimationController _greetingController;
  late final Animation<double> _greetingOpacity;

  late final AnimationController _livePulseController;
  bool _hasActiveLive = false;
  String? _activeLiveId;
  Timer? _liveCheckTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _opacity = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
    _slide = Tween<Offset>(
      begin: const Offset(0, -0.5),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));

    _greetingController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _greetingOpacity = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(
      CurvedAnimation(parent: _greetingController, curve: Curves.easeIn),
    );

    _livePulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);

    _checkActiveStreams();
    _liveCheckTimer = Timer.periodic(const Duration(seconds: 15), (timer) {
      _checkActiveStreams();
    });

    Future<void>.delayed(const Duration(milliseconds: 200), () {
      if (mounted) _controller.forward();
    });
    Future<void>.delayed(const Duration(milliseconds: 700), () {
      if (mounted) _greetingController.forward();
    });
  }

  Future<void> _checkActiveStreams() async {
    try {
      final list = await LiveApi.listActiveStreams();
      if (list.isNotEmpty && mounted) {
        setState(() {
          _hasActiveLive = true;
          _activeLiveId = list.first['id']?.toString();
        });
      } else if (mounted) {
        setState(() {
          _hasActiveLive = false;
          _activeLiveId = null;
        });
      }
    } catch (_) {}
  }

  Widget _buildLiveIndicator() {
    return GestureDetector(
      onTap: () {
        if (_activeLiveId != null) {
          HapticFeedback.mediumImpact();
          GoRouter.of(context).push('/live/viewer/$_activeLiveId');
        }
      },
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.9, end: 1.1).animate(
          CurvedAnimation(parent: _livePulseController, curve: Curves.easeInOut),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.redAccent,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.redAccent.withValues(alpha: 0.4),
                blurRadius: 6,
                spreadRadius: 1,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.fiber_manual_record, color: Colors.white, size: 10),
              const SizedBox(width: 4),
              Text(
                'مباشر 🔴',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 10,
                  fontFamily: 'Cairo',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _greetingController.dispose();
    _livePulseController.dispose();
    _liveCheckTimer?.cancel();
    super.dispose();
  }

  /// Returns a time-based greeting in Arabic.
  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour <= 11) return 'صباح الخير ☕';
    if (hour >= 12 && hour <= 16) return 'أهلاً 👋';
    if (hour >= 17 && hour <= 20) return 'مساء الخير 🌙';
    return 'أهلاً بالليل 🌟';
  }

  /// Returns a time-based category suggestion text.
  String _getCategorySuggestion() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour <= 11) return 'كافيهات الصباح ☕';
    if (hour >= 12 && hour <= 16) return 'مطاعم الغداء 🍽️';
    if (hour >= 17 && hour <= 20) return 'ترفيه ومتاجر 🛍️';
    return 'عروض الليل 🌙';
  }

  @override
  Widget build(BuildContext context) {
    final h = Responsive.height(context);
    final w = Responsive.width(context);
    final theme = Theme.of(context);

    return SlideTransition(
      position: _slide,
      child: FadeTransition(
        opacity: _opacity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // -- الصف العلوي: الاسم + التابات + الرسائل
            Row(
              children: [
                // الاسم مع shimmer خفيف
                ShaderMask(
                  shaderCallback: (b) => const LinearGradient(
                    colors: [Colors.white, AppColors.teal, Colors.white],
                    stops: [0.0, 0.5, 1.0],
                  ).createShader(b),
                  blendMode: BlendMode.srcIn,
                  child: Text(
                    'Shoofha',
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                if (_hasActiveLive) ...[
                  const SizedBox(width: 8),
                  _buildLiveIndicator(),
                ],
                const Spacer(),

                // التابات
                ClipRRect(
                  borderRadius: BorderRadius.circular(h * 0.016),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                    child: Container(
                      padding: EdgeInsets.all(h * 0.005),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(h * 0.016),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _TabChip(
                            label: 'المتابَعون',
                            selected: widget.currentMode == 'following',
                            onTap: () {
                              HapticFeedback.selectionClick();
                              widget.onFollowingTap();
                            },
                          ),
                          SizedBox(width: w * 0.006),
                          _TabChip(
                            label: 'استكشاف',
                            selected: widget.currentMode == 'forYou',
                            onTap: () {
                              HapticFeedback.selectionClick();
                              widget.onForYouTap();
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                SizedBox(width: w * 0.035),

                // بوابة الذكاء الاصطناعي (AI Hub)
                GestureDetector(
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    _openAIHub(context);
                  },
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(h * 0.013),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                      child: Container(
                        padding: EdgeInsets.all(h * 0.009),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(h * 0.013),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                        ),
                        child: Icon(
                          Icons.auto_awesome_rounded,
                          color: AppColors.teal,
                          size: h * 0.024,
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(width: w * 0.02),

                // الرسائل
                GestureDetector(
                  onTap: widget.onMessagesTap,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(h * 0.013),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                          child: Container(
                            padding: EdgeInsets.all(h * 0.009),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(h * 0.013),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                            ),
                            child: Icon(
                              Icons.chat_bubble_outline,
                              color: Colors.white,
                              size: h * 0.024,
                            ),
                          ),
                        ),
                      ),
                      if (widget.unreadCount > 0)
                        Positioned(
                          top: -h * 0.005,
                          right: -w * 0.01,
                          child: Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: w * 0.015,
                              vertical: h * 0.003,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.orange,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: Colors.black.withValues(alpha: 0.3),
                                width: 1.5,
                              ),
                            ),
                            child: Text(
                              widget.unreadCount > 99
                                  ? '99+'
                                  : '${widget.unreadCount}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: h * 0.012,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),

            // -- صف التحية + اقتراح الفئة
            SizedBox(height: h * 0.006),
            FadeTransition(
              opacity: _greetingOpacity,
              child: Row(
                children: [
                  Text(
                    _getGreeting(),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.white.withValues(alpha: 0.75),
                      fontWeight: FontWeight.w500,
                      fontSize: h * 0.015,
                    ),
                  ),
                  SizedBox(width: w * 0.025),
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      widget.onCategorySuggestionTap
                          ?.call(_getCategorySuggestion());
                    },
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: w * 0.025,
                        vertical: h * 0.004,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.teal.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(h * 0.01),
                        border: Border.all(
                          color: AppColors.teal.withValues(alpha: 0.4),
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        _getCategorySuggestion(),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.teal,
                          fontWeight: FontWeight.w600,
                          fontSize: h * 0.013,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openAIHub(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        final theme = Theme.of(context);
        return BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            padding: const EdgeInsets.only(left: 20, right: 20, top: 16, bottom: 30),
            decoration: BoxDecoration(
              color: const Color(0xFF0F1121).withValues(alpha: 0.92),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 5,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.auto_awesome_rounded, color: AppColors.teal, size: 22),
                    const SizedBox(width: 8),
                    Text(
                      'بوابة الذكاء الاصطناعي (AI Hub)',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Cairo',
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                GridView.count(
                  shrinkWrap: true,
                  crossAxisCount: 2,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                  childAspectRatio: 1.15,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _buildHubCard(
                      context,
                      title: 'غرفة القياس الذكية',
                      desc: 'بصمة الأناقة والمقاسات البدنية',
                      icon: Icons.checkroom_rounded,
                      iconColor: Colors.purpleAccent,
                      route: '/explore/ai-fitting',
                    ),
                    _buildHubCard(
                      context,
                      title: 'رادار المتاجر القريبة',
                      desc: 'اكتشف العروض المحلية حولك',
                      icon: Icons.radar_rounded,
                      iconColor: AppColors.teal,
                      route: '/explore/radar-map',
                    ),
                    _buildHubCard(
                      context,
                      title: 'المنسق الصوتي الفوري',
                      desc: 'تنسيق أزيائك بمستشار ذكي صوتي',
                      icon: Icons.mic_rounded,
                      iconColor: Colors.tealAccent,
                      route: '/explore/ai-voice-advisor',
                    ),
                    _buildHubCard(
                      context,
                      title: 'تحدي الأناقة العريض',
                      desc: 'ألعاب ومرشحات ذوقك السريع',
                      icon: Icons.style_rounded,
                      iconColor: AppColors.orange,
                      route: '/explore/style-swipe',
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHubCard(
    BuildContext context, {
    required String title,
    required String desc,
    required IconData icon,
    required Color iconColor,
    required String route,
  }) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.mediumImpact();
        Navigator.pop(context);
        GoRouter.of(context).push(route);
      },
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: iconColor.withValues(alpha: 0.12),
              child: Icon(icon, color: iconColor, size: 18),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 11.5,
                fontFamily: 'Cairo',
              ),
            ),
            const SizedBox(height: 2),
            Text(
              desc,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white38,
                fontSize: 8.5,
                fontFamily: 'Cairo',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TabChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _TabChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final h = Responsive.height(context);
    final w = Responsive.width(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.symmetric(
          horizontal: w * 0.045,
          vertical: h * 0.006,
        ),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(h * 0.012),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: selected ? Colors.black : Colors.white.withValues(alpha: 0.8),
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

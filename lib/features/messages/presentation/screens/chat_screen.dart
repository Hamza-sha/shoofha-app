// ignore_for_file: deprecated_member_use

import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:shoofha/core/responsive/responsive.dart';
import 'package:shoofha/core/theme/app_colors.dart';
import 'package:shoofha/features/main_shell/presentation/main_shell.dart';

class ChatScreen extends StatefulWidget {
  final String conversationId;
  const ChatScreen({super.key, required this.conversationId});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with TickerProviderStateMixin {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<_Message> _messages = List.of(_dummyMessages);

  late final AnimationController _bgController;
  late final AnimationController _headerController;
  late final Animation<double> _headerOpacity;

  _ConvInfo? get _conv {
    try {
      return _dummyConvs.firstWhere((c) => c.id == widget.conversationId);
    } catch (_) {
      return null;
    }
  }

  String get _title => _conv?.name ?? 'المحادثة';
  Color get _color => _conv?.color ?? AppColors.teal;
  String get _initial => _title.isNotEmpty ? _title[0] : 'S';

  @override
  void initState() {
    super.initState();
    _bgController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat(reverse: true);
    _headerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _headerOpacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _headerController, curve: Curves.easeOut),
    );
    _headerController.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    _bgController.dispose();
    _headerController.dispose();
    super.dispose();
  }

  void _openStore() =>
      context.pushNamed('store', pathParameters: {'id': widget.conversationId});

  void _safeBack() {
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
    } else {
      MainShellTabs.goHome();
      context.go('/app');
    }
  }

  void _sendMessage() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    HapticFeedback.lightImpact();
    setState(() {
      _messages.insert(0, _Message(text: text, isMe: true, timeLabel: 'الآن'));
    });
    _controller.clear();
    if (_scrollController.hasClients)
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
  }

  @override
  Widget build(BuildContext context) {
    final h = Responsive.height(context);
    final w = Responsive.width(context);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: cs.surface,
        body: Stack(
          children: [
            // خلفية ديناميكية خفيفة
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _bgController,
                builder: (_, __) => CustomPaint(
                  painter: _ChatBgPainter(
                    progress: _bgController.value,
                    brightness: theme.brightness,
                    chatColor: _color,
                  ),
                ),
              ),
            ),

            SafeArea(
              child: Column(
                children: [
                  // الهيدر
                  FadeTransition(
                    opacity: _headerOpacity,
                    child: Container(
                      padding: EdgeInsets.fromLTRB(
                        w * 0.04,
                        h * 0.01,
                        w * 0.04,
                        h * 0.012,
                      ),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: cs.outline.withOpacity(0.06),
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          GestureDetector(
                            onTap: _safeBack,
                            child: Container(
                              padding: EdgeInsets.all(h * 0.008),
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHighest.withOpacity(
                                  isLight ? 0.5 : 0.12,
                                ),
                                borderRadius: BorderRadius.circular(h * 0.012),
                                border: Border.all(
                                  color: cs.outline.withOpacity(0.06),
                                ),
                              ),
                              child: Icon(
                                Icons.arrow_back_ios_new_rounded,
                                size: h * 0.02,
                                color: cs.onSurface.withOpacity(0.7),
                              ),
                            ),
                          ),
                          SizedBox(width: w * 0.03),
                          GestureDetector(
                            onTap: _openStore,
                            child: Row(
                              children: [
                                Container(
                                  width: h * 0.045,
                                  height: h * 0.045,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: _color.withOpacity(0.12),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    _initial,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: _color,
                                    ),
                                  ),
                                ),
                                SizedBox(width: w * 0.025),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _title,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    Text(
                                      'اضغط لزيارة المتجر',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: cs.onSurface.withOpacity(
                                              0.4,
                                            ),
                                            fontSize: h * 0.013,
                                          ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const Spacer(),
                          GestureDetector(
                            onTap: _openStore,
                            child: Container(
                              padding: EdgeInsets.all(h * 0.008),
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHighest.withOpacity(
                                  isLight ? 0.5 : 0.12,
                                ),
                                borderRadius: BorderRadius.circular(h * 0.012),
                                border: Border.all(
                                  color: cs.outline.withOpacity(0.06),
                                ),
                              ),
                              child: Icon(
                                Icons.storefront_outlined,
                                size: h * 0.02,
                                color: cs.onSurface.withOpacity(0.7),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // الرسائل
                  Expanded(
                    child: ListView.builder(
                      controller: _scrollController,
                      reverse: true,
                      padding: EdgeInsets.symmetric(
                        horizontal: w * 0.04,
                        vertical: h * 0.012,
                      ),
                      itemCount: _messages.length,
                      itemBuilder: (_, i) =>
                          _Bubble(message: _messages[i], chatColor: _color),
                    ),
                  ),

                  // شريط الكتابة
                  Container(
                    padding: EdgeInsets.fromLTRB(
                      w * 0.04,
                      h * 0.008,
                      w * 0.04,
                      h * 0.012,
                    ),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(color: cs.outline.withOpacity(0.06)),
                      ),
                    ),
                    child: SafeArea(
                      top: false,
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: w * 0.035,
                              ),
                              decoration: BoxDecoration(
                                color: isLight
                                    ? cs.surfaceContainerHighest.withOpacity(
                                        0.4,
                                      )
                                    : cs.surfaceContainerHighest.withOpacity(
                                        0.12,
                                      ),
                                borderRadius: BorderRadius.circular(h * 0.024),
                                border: Border.all(
                                  color: cs.outline.withOpacity(0.06),
                                ),
                              ),
                              child: TextField(
                                controller: _controller,
                                minLines: 1,
                                maxLines: 4,
                                textInputAction: TextInputAction.newline,
                                style: theme.textTheme.bodyMedium,
                                decoration: InputDecoration(
                                  border: InputBorder.none,
                                  hintText: 'اكتب رسالتك...',
                                  hintStyle: theme.textTheme.bodyMedium
                                      ?.copyWith(
                                        color: cs.onSurface.withOpacity(0.3),
                                      ),
                                ),
                              ),
                            ),
                          ),
                          SizedBox(width: w * 0.025),
                          _SendBtn(onTap: _sendMessage),
                        ],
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
}

class _Bubble extends StatelessWidget {
  final _Message message;
  final Color chatColor;
  const _Bubble({required this.message, required this.chatColor});

  @override
  Widget build(BuildContext context) {
    final h = Responsive.height(context);
    final w = Responsive.width(context);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final isMe = message.isMe;

    return Padding(
      padding: EdgeInsets.symmetric(vertical: h * 0.004),
      child: Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: w * 0.76),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: w * 0.04,
              vertical: h * 0.01,
            ),
            decoration: BoxDecoration(
              color: isMe
                  ? AppColors.teal
                  : (isLight
                        ? cs.surfaceContainerHighest.withOpacity(0.45)
                        : cs.surfaceContainerHighest.withOpacity(0.12)),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(h * 0.018),
                topRight: Radius.circular(h * 0.018),
                bottomLeft: isMe
                    ? Radius.circular(h * 0.018)
                    : Radius.circular(h * 0.004),
                bottomRight: isMe
                    ? Radius.circular(h * 0.004)
                    : Radius.circular(h * 0.018),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message.text,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: isMe ? Colors.white : cs.onSurface,
                    height: 1.4,
                  ),
                ),
                SizedBox(height: h * 0.003),
                Align(
                  alignment: Alignment.bottomLeft,
                  child: Text(
                    message.timeLabel,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: (isMe ? Colors.white : cs.onSurface).withOpacity(
                        0.5,
                      ),
                      fontSize: h * 0.012,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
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
    final h = Responsive.height(context);
    return GestureDetector(
      onTapDown: (_) => setState(() => _scale = 0.9),
      onTapUp: (_) => setState(() => _scale = 1.0),
      onTapCancel: () => setState(() => _scale = 1.0),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _scale,
        duration: const Duration(milliseconds: 100),
        child: Container(
          padding: EdgeInsets.all(h * 0.012),
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [AppColors.teal, AppColors.purple],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
          ),
          child: Icon(Icons.send_rounded, color: Colors.white, size: h * 0.022),
        ),
      ),
    );
  }
}

// ---- Models ----
class _Message {
  final String text, timeLabel;
  final bool isMe;
  _Message({required this.text, required this.isMe, required this.timeLabel});
}

final List<_Message> _dummyMessages = [
  _Message(
    text: 'أكيد، العرض شغال لليوم 👌',
    isMe: false,
    timeLabel: 'قبل 5 د',
  ),
  _Message(text: 'وفي توصيل لمرج الحمام؟', isMe: true, timeLabel: 'قبل 6 د'),
  _Message(
    text: 'أهلاً فيك، كيف فيني أساعدك؟',
    isMe: false,
    timeLabel: 'قبل 8 د',
  ),
];

class _ConvInfo {
  final String id, name;
  final Color color;
  _ConvInfo({required this.id, required this.name, required this.color});
}

final List<_ConvInfo> _dummyConvs = [
  _ConvInfo(
    id: 'coffee-mood',
    name: 'Coffee Mood',
    color: const Color(0xFF6A1B9A),
  ),
  _ConvInfo(
    id: 'fit-zone',
    name: 'Fit Zone Gym',
    color: const Color(0xFF1B5E20),
  ),
  _ConvInfo(
    id: 'pizza-house',
    name: 'Pizza House',
    color: const Color(0xFFD32F2F),
  ),
  _ConvInfo(
    id: 'tech-corner',
    name: 'Tech Corner',
    color: const Color(0xFF0D47A1),
  ),
];

class _ChatBgPainter extends CustomPainter {
  final double progress;
  final Brightness brightness;
  final Color chatColor;
  _ChatBgPainter({
    required this.progress,
    required this.brightness,
    required this.chatColor,
  });
  @override
  void paint(Canvas canvas, Size size) {
    final isLight = brightness == Brightness.light;
    final w = size.width;
    final h = size.height;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()..color = isLight ? Colors.white : const Color(0xFF050816),
    );
    final bx = w * (0.8 + sin(progress * pi) * 0.05);
    final by = h * (0.04 + sin(progress * pi * 0.6) * 0.02);
    canvas.drawCircle(
      Offset(bx, by),
      w * 0.3,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                chatColor.withOpacity(isLight ? 0.03 : 0.05),
                Colors.transparent,
              ],
            ).createShader(
              Rect.fromCircle(center: Offset(bx, by), radius: w * 0.3),
            ),
    );
    final b2x = w * (0.15 + cos(progress * pi * 0.4) * 0.03);
    final b2y = h * (0.7 + sin(progress * pi * 0.3) * 0.02);
    canvas.drawCircle(
      Offset(b2x, b2y),
      w * 0.25,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                AppColors.teal.withOpacity(isLight ? 0.02 : 0.03),
                Colors.transparent,
              ],
            ).createShader(
              Rect.fromCircle(center: Offset(b2x, b2y), radius: w * 0.25),
            ),
    );
  }

  @override
  bool shouldRepaint(covariant _ChatBgPainter o) =>
      o.progress != progress || o.brightness != brightness;
}

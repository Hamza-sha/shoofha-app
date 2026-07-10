import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shoofha/app/theme/app_theme.dart';

class AuthPrimaryButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool enabled;

  const AuthPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.enabled = true,
  });

  @override
  State<AuthPrimaryButton> createState() => _AuthPrimaryButtonState();
}

class _AuthPrimaryButtonState extends State<AuthPrimaryButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scaleController;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _scaleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
      lowerBound: 0.0,
      upperBound: 1.0,
    );
    _scale = Tween<double>(begin: 1.0, end: 0.97).animate(
      CurvedAnimation(parent: _scaleController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _scaleController.dispose();
    super.dispose();
  }

  bool get _isEnabled => widget.enabled && widget.onPressed != null;

  void _onTapDown(TapDownDetails _) {
    if (!_isEnabled) return;
    _scaleController.forward();
  }

  void _onTapUp(TapUpDetails _) {
    _scaleController.reverse();
  }

  void _onTapCancel() {
    _scaleController.reverse();
  }

  void _onTap() {
    if (!_isEnabled) return;
    HapticFeedback.lightImpact();
    widget.onPressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final height = size.height;
    final theme = Theme.of(context);

    final shoofhaTheme = theme.extension<ShoofhaTheme>();
    final borderRadius = BorderRadius.circular(height * 0.032);

    return AnimatedBuilder(
      animation: _scale,
      builder: (context, child) {
        return Transform.scale(
          scale: _scale.value,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: _isEnabled ? 1.0 : 0.45,
            child: SizedBox(
              width: double.infinity,
              height: height * 0.065,
              child: GestureDetector(
                onTapDown: _onTapDown,
                onTapUp: _onTapUp,
                onTapCancel: _onTapCancel,
                onTap: _onTap,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: shoofhaTheme?.primaryButtonGradient,
                    borderRadius: borderRadius,
                    boxShadow: _isEnabled
                        ? [
                            BoxShadow(
                              color: AppColors.navy.withValues(alpha: 0.25),
                              blurRadius: height * 0.02,
                              offset: Offset(0, height * 0.008),
                            ),
                          ]
                        : null,
                  ),
                  child: Center(
                    child: Text(
                      widget.label,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

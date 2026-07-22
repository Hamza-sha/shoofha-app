import 'package:flutter/material.dart';
import 'package:shoofha/core/theme/app_colors.dart';

/// Shared V2 Input Fields (Text, Password, Search, Numeric, Multiline, Select)
class ShoofhaTextField extends StatefulWidget {
  final TextEditingController? controller;
  final String? initialValue;
  final String hintText;
  final String? labelText;
  final String? errorText;
  final String? helperText;
  final IconData? prefixIcon;
  final Widget? suffixIcon;
  final bool isPassword;
  final bool isNumeric;
  final bool isReadOnly;
  final bool isDisabled;
  final int maxLines;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  const ShoofhaTextField({
    super.key,
    this.controller,
    this.initialValue,
    required this.hintText,
    this.labelText,
    this.errorText,
    this.helperText,
    this.prefixIcon,
    this.suffixIcon,
    this.isPassword = false,
    this.isNumeric = false,
    this.isReadOnly = false,
    this.isDisabled = false,
    this.maxLines = 1,
    this.onChanged,
    this.onSubmitted,
  });

  @override
  State<ShoofhaTextField> createState() => _ShoofhaTextFieldState();
}

class _ShoofhaTextFieldState extends State<ShoofhaTextField> {
  late bool _obscureText;

  @override
  void initState() {
    super.initState();
    _obscureText = widget.isPassword;
  }

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;

    Widget? suffix = widget.suffixIcon;
    if (widget.isPassword) {
      suffix = IconButton(
        icon: Icon(
          _obscureText ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          color: isLight ? AppColors.textMutedLight : AppColors.textMutedDark,
          size: 20,
        ),
        onPressed: () {
          setState(() {
            _obscureText = !_obscureText;
          });
        },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.labelText != null) ...[
          Text(
            widget.labelText!,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isLight ? AppColors.navy : Colors.white70,
            ),
          ),
          const SizedBox(height: 6),
        ],
        TextField(
          controller: widget.controller,
          enabled: !widget.isDisabled,
          readOnly: widget.isReadOnly,
          obscureText: _obscureText,
          keyboardType: widget.isNumeric ? TextInputType.number : (widget.maxLines > 1 ? TextInputType.multiline : TextInputType.text),
          maxLines: widget.isPassword ? 1 : widget.maxLines,
          onChanged: widget.onChanged,
          onSubmitted: widget.onSubmitted,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 14,
            height: 1.4,
            color: widget.isDisabled
                ? AppColors.actionDisabled
                : (isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark),
          ),
          decoration: InputDecoration(
            hintText: widget.hintText,
            hintStyle: TextStyle(
              fontFamily: 'Cairo',
              color: isLight ? AppColors.textMutedLight : AppColors.textMutedDark,
            ),
            prefixIcon: widget.prefixIcon != null
                ? Icon(
                    widget.prefixIcon,
                    size: 20,
                    color: isLight ? AppColors.textMutedLight : AppColors.textMutedDark,
                  )
                : null,
            suffixIcon: suffix,
            filled: true,
            fillColor: widget.isDisabled
                ? (isLight ? Colors.grey.shade200 : Colors.white10)
                : (isLight ? AppColors.surfaceSecondaryLight : Colors.white.withValues(alpha: 0.04)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: widget.errorText != null
                    ? AppColors.actionDestructive
                    : (isLight ? AppColors.surfaceBorderLight : Colors.white12),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: widget.errorText != null
                    ? AppColors.actionDestructive
                    : (isLight ? AppColors.surfaceBorderLight : Colors.white12),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: widget.errorText != null ? AppColors.actionDestructive : AppColors.teal,
                width: 1.5,
              ),
            ),
          ),
        ),
        if (widget.errorText != null || widget.helperText != null) ...[
          const SizedBox(height: 4),
          Text(
            widget.errorText ?? widget.helperText!,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11,
              color: widget.errorText != null
                  ? AppColors.actionDestructive
                  : (isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark),
            ),
          ),
        ],
      ],
    );
  }
}

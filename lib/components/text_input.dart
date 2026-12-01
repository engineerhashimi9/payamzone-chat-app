import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class TextInput extends StatefulWidget {
  final String hintText;
  final ValueChanged<String> onchange;
  final bool obsecure;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final IconData? prefixIcon;

  const TextInput({
    super.key,
    required this.hintText,
    required this.onchange,
    this.obsecure = false,
    this.textInputAction,
    this.onSubmitted,
    this.prefixIcon,
  });

  @override
  State<TextInput> createState() => _TextInputState();
}

class _TextInputState extends State<TextInput> {
  late bool _obscureText;

  @override
  void initState() {
    super.initState();
    _obscureText = widget.obsecure;
  }

  IconData _resolvePrefixIcon() {
    if (widget.prefixIcon != null) return widget.prefixIcon!;
    final lower = widget.hintText.toLowerCase();
    if (widget.obsecure) return Icons.lock_outline_rounded;
    if (lower.contains('email')) return Icons.alternate_email_rounded;
    if (lower.contains('search')) return Icons.search_rounded;
    return Icons.person_outline_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isEmail = widget.hintText.toLowerCase().contains('email');

    return TextField(
      obscureText: _obscureText,
      textAlign: TextAlign.start,
      textInputAction: widget.textInputAction,
      onSubmitted: widget.onSubmitted,
      style: TextStyle(
        color: palette.textPrimary,
        fontSize: 15.5,
        fontWeight: FontWeight.w500,
      ),
      keyboardType: widget.obsecure
          ? TextInputType.visiblePassword
          : (isEmail ? TextInputType.emailAddress : TextInputType.text),
      autocorrect: !widget.obsecure && !isEmail,
      enableSuggestions: !widget.obsecure,
      onChanged: widget.onchange,
      decoration: InputDecoration(
        hintText: widget.hintText,
        hintStyle: TextStyle(color: palette.textSecondary, fontSize: 15),
        filled: true,
        fillColor: palette.surfaceCard,
        contentPadding: const EdgeInsets.symmetric(
          vertical: 17,
          horizontal: 18,
        ),
        prefixIcon: Icon(
          _resolvePrefixIcon(),
          color: palette.textSecondary,
          size: 20,
        ),
        suffixIcon: widget.obsecure
            ? IconButton(
                tooltip: _obscureText ? 'Show password' : 'Hide password',
                onPressed: () {
                  setState(() {
                    _obscureText = !_obscureText;
                  });
                },
                icon: Icon(
                  _obscureText
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  color: palette.textSecondary,
                  size: 20,
                ),
              )
            : null,
      ),
    );
  }
}

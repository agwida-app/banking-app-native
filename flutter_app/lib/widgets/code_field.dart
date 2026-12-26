import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// Big 6-digit code input used for SMS and email codes. Calls [onCompleted]
/// as soon as six digits are typed (or pasted / auto-filled).
class CodeField extends StatelessWidget {
  final TextEditingController controller;
  final AppColors colors;
  final ValueChanged<String>? onCompleted;
  final bool autofocus;
  const CodeField({super.key, required this.controller, required this.colors, this.onCompleted, this.autofocus = true});

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      autofocus: autofocus,
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLength: 6,
      autofillHints: const [AutofillHints.oneTimeCode],
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      style: TextStyle(fontSize: 26, letterSpacing: 12, fontWeight: FontWeight.w800, color: colors.text),
      decoration: InputDecoration(
        counterText: '',
        hintText: '••••••',
        hintStyle: TextStyle(color: colors.textMuted),
        filled: true,
        fillColor: colors.card,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: colors.border)),
      ),
      onChanged: (v) {
        if (v.length == 6) onCompleted?.call(v);
      },
    );
  }
}

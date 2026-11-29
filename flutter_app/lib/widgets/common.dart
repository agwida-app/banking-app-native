import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';

/// Shows a bottom sheet letting the user pick an export format. Returns
/// 'csv', 'pdf', or null if dismissed without choosing.
Future<String?> showExportPicker(BuildContext context, AppColors colors) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: colors.bg,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(color: colors.borderSoft, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            Text('تصدير ومشاركة', style: TextStyle(color: colors.text, fontSize: 16, fontWeight: FontWeight.w900)),
            const SizedBox(height: 14),
            _ExportOption(colors: colors, icon: Icons.table_chart_outlined, label: 'CSV — جدول بيانات', value: 'csv'),
            const SizedBox(height: 8),
            _ExportOption(colors: colors, icon: Icons.picture_as_pdf_outlined, label: 'PDF — ملف منسّق', value: 'pdf'),
          ],
        ),
      ),
    ),
  );
}

class _ExportOption extends StatelessWidget {
  final AppColors colors;
  final IconData icon;
  final String label;
  final String value;
  const _ExportOption({required this.colors, required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 14),
        side: BorderSide(color: colors.borderSoft),
      ),
      onPressed: () => Navigator.pop(context, value),
      icon: Icon(icon, color: colors.gold, size: 20),
      label: Align(alignment: Alignment.centerRight, child: Text(label, style: TextStyle(color: colors.text, fontWeight: FontWeight.w600))),
    );
  }
}

class OfflineBanner extends StatelessWidget {
  final bool isOffline;
  const OfflineBanner({super.key, required this.isOffline});

  @override
  Widget build(BuildContext context) {
    if (!isOffline) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0x1AB26A00),
        border: Border.all(color: const Color(0x4DB26A00)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.wifi_off, size: 14, color: Color(0xFFB26A00)),
          SizedBox(width: 6),
          Flexible(
            child: Text(
              'غير متصل بالإنترنت — التغييرات ستُحفظ وتتزامن تلقائياً عند رجوع الاتصال',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFFB26A00), fontSize: 11.5, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class ThemedField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String? hint;
  final bool obscure;
  final TextInputType? keyboardType;
  final int maxLines;
  final AppColors colors;
  final ValueChanged<String>? onChanged;
  final List<TextInputFormatter>? inputFormatters;
  final TextCapitalization capitalization;

  const ThemedField({
    super.key,
    required this.label,
    required this.controller,
    required this.colors,
    this.hint,
    this.obscure = false,
    this.keyboardType,
    this.maxLines = 1,
    this.onChanged,
    this.inputFormatters,
    this.capitalization = TextCapitalization.none,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: colors.textSoft, fontWeight: FontWeight.w500)),
          const SizedBox(height: 5),
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              boxShadow: [BoxShadow(color: colors.text.withOpacity(0.04), blurRadius: 6, offset: const Offset(0, 2))],
            ),
            child: TextField(
              controller: controller,
              obscureText: obscure,
              keyboardType: keyboardType,
              maxLines: obscure ? 1 : maxLines,
              onChanged: onChanged,
              textCapitalization: capitalization,
              textAlign: TextAlign.right,
              style: TextStyle(color: colors.fieldText, fontSize: 15),
              inputFormatters: inputFormatters,
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: TextStyle(color: colors.textMuted),
                filled: true,
                fillColor: colors.fieldBg,
                contentPadding: const EdgeInsets.all(12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: colors.fieldBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: colors.fieldBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: colors.gold, width: 1.5),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final AppColors colors;
  final Color? background;
  final Color? foreground;

  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    required this.colors,
    this.loading = false,
    this.background,
    this.foreground,
  });

  static const double _height = 48;
  static const double _circleSize = 48;

  @override
  Widget build(BuildContext context) {
    final fg = foreground ?? colors.bg;
    return LayoutBuilder(
      builder: (context, constraints) {
        return Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeInOutCubic,
            width: loading ? _circleSize : constraints.maxWidth,
            height: _height,
            decoration: BoxDecoration(
              color: background ?? colors.gold,
              borderRadius: BorderRadius.circular(loading ? _circleSize / 2 : 10),
            ),
            clipBehavior: Clip.antiAlias,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: loading ? null : onPressed,
                child: Center(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 150),
                    child: loading
                        ? SizedBox(
                            key: const ValueKey('spinner'),
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                          )
                        : Text(
                            label,
                            key: const ValueKey('label'),
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: fg),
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

class MessageBanner extends StatelessWidget {
  final String text;
  final bool isError;
  const MessageBanner({super.key, required this.text, this.isError = true});

  @override
  Widget build(BuildContext context) {
    final color = isError ? const Color(0xFFC0392B) : const Color(0xFF1E8E4E);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        border: Border.all(color: color.withOpacity(0.3)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: color, fontSize: 13)),
    );
  }
}

class SelectChips extends StatelessWidget {
  final List<String> options;
  final String selected;
  final ValueChanged<String> onSelect;
  final AppColors colors;
  const SelectChips({super.key, required this.options, required this.selected, required this.onSelect, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.map((o) {
        final isSel = o == selected;
        return ChoiceChip(
          label: Text(o),
          selected: isSel,
          onSelected: (_) => onSelect(o),
          backgroundColor: colors.inputBg,
          selectedColor: colors.goldSoft,
          labelStyle: TextStyle(color: isSel ? colors.gold : colors.textMuted, fontWeight: isSel ? FontWeight.w700 : FontWeight.normal),
          side: BorderSide(color: isSel ? colors.gold : colors.inputBorder),
        );
      }).toList(),
    );
  }
}

class StatCard extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color valueColor;
  final AppColors colors;
  const StatCard({super.key, required this.icon, required this.value, required this.label, required this.valueColor, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 160,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.borderSoft),
      ),
      child: Column(
        children: [
          Icon(icon, size: 24, color: valueColor),
          const SizedBox(height: 6),
          _CountUpText(value: value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: valueColor)),
          const SizedBox(height: 3),
          Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: colors.textMuted)),
        ],
      ),
    );
  }
}

/// Animates the leading number in [value] (e.g. "128" or "45,230 د.ل") from
/// its previous displayed amount up to the new one, keeping any surrounding
/// text as-is. Falls back to a plain Text if no number is found.
class _CountUpText extends StatelessWidget {
  final String value;
  final TextStyle style;
  const _CountUpText({required this.value, required this.style});

  @override
  Widget build(BuildContext context) {
    final match = RegExp(r'[\d]+(\.\d+)?').firstMatch(value);
    if (match == null) return Text(value, style: style);
    final target = double.parse(match.group(0)!);
    final isDecimal = match.group(0)!.contains('.');
    final prefix = value.substring(0, match.start);
    final suffix = value.substring(match.end);
    return TweenAnimationBuilder<double>(
      duration: const Duration(milliseconds: 800),
      curve: Curves.easeOutCubic,
      tween: Tween(begin: 0, end: target),
      builder: (context, v, _) {
        final numText = isDecimal ? v.toStringAsFixed(match.group(1)!.length - 1) : v.round().toString();
        return Text('$prefix$numText$suffix', style: style);
      },
    );
  }
}

/// Fades and slides a list row in the first time it is built. Rows that are
/// already on screen keep their final state across stream updates, so only
/// newly added items animate. Delay is capped so long lists don't lag.
class FadeSlideIn extends StatelessWidget {
  final int index;
  final Widget child;

  /// Pass false once the screen has settled so rows that scroll back into
  /// view don't replay the entrance animation.
  final bool animate;
  const FadeSlideIn({super.key, required this.index, required this.child, this.animate = true});

  @override
  Widget build(BuildContext context) {
    if (!animate) return child;
    final delay = Duration(milliseconds: 28 * (index > 10 ? 10 : index));
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 280) + delay,
      curve: Interval(delay.inMilliseconds / (280 + delay.inMilliseconds), 1, curve: Curves.easeOutCubic),
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: child),
      ),
      child: child,
    );
  }
}

/// The one transition used whenever content is swapped in place (admin tabs,
/// entry screens): a short fade with a slight upward slide, so every change
/// of view in the app moves the same way.
Widget fadeSlideTransition(Widget child, Animation<double> animation) {
  return FadeTransition(
    opacity: animation,
    child: SlideTransition(
      position: Tween<Offset>(begin: const Offset(0, 0.025), end: Offset.zero).animate(animation),
      child: child,
    ),
  );
}

/// The app logo. A plain placeholder until the new logo image is added.
class AppLogo extends StatelessWidget {
  final double size;
  const AppLogo({super.key, this.size = 96});

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFD4AF37);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: gold.withValues(alpha: 0.12), border: Border.all(color: gold, width: 2)),
      child: Icon(Icons.credit_card, size: size * 0.5, color: gold),
    );
  }
}

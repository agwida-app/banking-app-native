import 'package:flutter/material.dart';

import '../services/app_config.dart';
import '../theme/app_theme.dart';

/// The annual price as customers see it. During a discount: the old price
/// struck through, the new price, and a badge (e.g. "−20% · عرض خاص").
/// Rebuilds by itself when the owner changes the price.
class PriceTag extends StatelessWidget {
  final AppColors colors;
  final double size;
  final bool showPeriod;
  final MainAxisAlignment alignment;
  const PriceTag({super.key, required this.colors, this.size = 22, this.showPeriod = false, this.alignment = MainAxisAlignment.start});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppConfig>(
      valueListenable: appConfig,
      builder: (context, c, _) {
        final main = Text(
          showPeriod ? '${c.priceText} / سنة' : c.priceText,
          style: TextStyle(fontSize: size, fontWeight: FontWeight.w900, color: colors.gold),
        );
        if (!c.hasDiscount) return Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: alignment, children: [main]);
        return Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: alignment == MainAxisAlignment.center ? WrapAlignment.center : WrapAlignment.start,
          spacing: 8,
          runSpacing: 4,
          children: [
            main,
            Text(
              AppConfig.money(c.price),
              style: TextStyle(
                fontSize: size * 0.62,
                fontWeight: FontWeight.w700,
                color: colors.textMuted,
                decoration: TextDecoration.lineThrough,
                decorationColor: colors.textMuted,
                decorationThickness: 2,
              ),
            ),
            DiscountBadge(config: c, fontSize: (size * 0.5).clamp(10, 14).toDouble()),
          ],
        );
      },
    );
  }
}

class DiscountBadge extends StatelessWidget {
  final AppConfig config;
  final double fontSize;
  const DiscountBadge({super.key, required this.config, this.fontSize = 12});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: fontSize * 0.7, vertical: fontSize * 0.25),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFFE53935), Color(0xFFFF7043)]),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        '−${config.discountPercent}% · ${config.discountLabel}',
        style: TextStyle(color: Colors.white, fontSize: fontSize, fontWeight: FontWeight.w800),
      ),
    );
  }
}

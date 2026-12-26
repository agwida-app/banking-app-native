import 'package:flutter/material.dart';

import '../models/ledger.dart';
import '../theme/app_theme.dart';

/// «الدينار | الدولار» segmented switch for the expenses sections.
class CurrencySwitch extends StatelessWidget {
  final LedgerCurrency value;
  final ValueChanged<LedgerCurrency> onChanged;
  final AppColors colors;
  const CurrencySwitch({super.key, required this.value, required this.onChanged, required this.colors});

  @override
  Widget build(BuildContext context) {
    Widget seg(LedgerCurrency c, String label, String symbol) {
      final sel = value == c;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: sel ? null : () => onChanged(c),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(color: sel ? colors.primary : Colors.transparent, borderRadius: BorderRadius.circular(10)),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: TextStyle(color: sel ? colors.onPrimary : colors.textSoft, fontWeight: FontWeight.w800, fontSize: 13.5)),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                  decoration: BoxDecoration(
                    color: sel ? colors.onPrimary.withValues(alpha: 0.18) : colors.goldSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(symbol, style: TextStyle(color: sel ? colors.onPrimary : colors.gold, fontWeight: FontWeight.w800, fontSize: 11.5)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: colors.card, borderRadius: BorderRadius.circular(13), border: Border.all(color: colors.borderSoft)),
      child: Row(
        children: [
          seg(LedgerCurrency.lyd, 'الدينار', 'د.ل'),
          const SizedBox(width: 4),
          seg(LedgerCurrency.usd, 'الدولار', r'$'),
        ],
      ),
    );
  }
}

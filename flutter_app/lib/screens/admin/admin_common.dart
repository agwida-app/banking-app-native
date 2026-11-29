import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

String genCode() {
  const c = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final rnd = Random.secure();
  return List.generate(8, (_) => c[rnd.nextInt(c.length)]).join();
}

String fmtDate(DateTime? d) {
  if (d == null) return '—';
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

String fmtDateTime(DateTime? d) {
  if (d == null) return '—';
  return '${fmtDate(d)}  ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

DateTime? tsToDate(dynamic v) => v is Timestamp ? v.toDate() : null;

Widget adminCard(AppColors colors, {required Widget child, EdgeInsets? padding, EdgeInsets? margin}) {
  return Container(
    width: double.infinity,
    margin: margin ?? const EdgeInsets.only(bottom: 10),
    padding: padding ?? const EdgeInsets.all(14),
    decoration: BoxDecoration(color: colors.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: colors.borderSoft)),
    child: child,
  );
}

Widget statusChip(String label, Color color) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.12), border: Border.all(color: color.withValues(alpha: 0.35)), borderRadius: BorderRadius.circular(20)),
    child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
  );
}

Widget audienceChips(AppColors colors, Map<String, String> labels, String selected, ValueChanged<String> onSelect) {
  return Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final e in labels.entries)
        ChoiceChip(
          label: Text(e.value),
          selected: selected == e.key,
          onSelected: (_) => onSelect(e.key),
          backgroundColor: colors.inputBg,
          selectedColor: colors.goldSoft,
          labelStyle: TextStyle(fontSize: 12, color: selected == e.key ? colors.gold : colors.textSoft, fontWeight: selected == e.key ? FontWeight.w700 : FontWeight.w500),
          side: BorderSide(color: selected == e.key ? colors.gold : colors.inputBorder),
        ),
    ],
  );
}

Future<bool> confirmDialog(BuildContext context, String title, String message, {String action = 'تأكيد', bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action, style: TextStyle(color: danger ? kRed : null, fontWeight: FontWeight.w800))),
      ],
    ),
  );
  return r == true;
}

void toast(BuildContext context, String msg) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}

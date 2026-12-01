import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/offer.dart';
import '../screens/auth_screen.dart' show whatsappUrl;
import '../services/push_service.dart';
import '../theme/app_theme.dart';
import '../config/build_flags.dart';

const _dismissedKey = 'dismissed_offers';

/// Shows the owner's active offers that are meant for this customer's segment.
/// Each can be dismissed (remembered on the device).
class OffersBanner extends StatefulWidget {
  final AppColors colors;
  const OffersBanner({super.key, required this.colors});

  @override
  State<OffersBanner> createState() => _OffersBannerState();
}

class _OffersBannerState extends State<OffersBanner> {
  Set<String> _dismissed = {};

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _dismissed = (p.getStringList(_dismissedKey) ?? []).toSet());
    });
  }

  Future<void> _dismiss(String id) async {
    setState(() => _dismissed = {..._dismissed, id});
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_dismissedKey, _dismissed.toList());
  }

  @override
  Widget build(BuildContext context) {
    // Offers sell the subscription outside Google Play's billing: not shown
    // in the Play build.
    if (kPlayStoreBuild) return const SizedBox.shrink();
    final colors = widget.colors;
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('offers').where('active', isEqualTo: true).snapshots(),
      builder: (context, snap) {
        return ValueListenableBuilder<String>(
          valueListenable: userSegment,
          builder: (context, segment, _) {
            final offers = (snap.data?.docs ?? [])
                .map((d) => Offer.fromDoc(d.id, d.data()))
                .where((o) => o.visibleTo(segment) && !_dismissed.contains(o.id))
                .toList()
              ..sort((a, b) => (b.createdAt ?? DateTime.now()).compareTo(a.createdAt ?? DateTime.now()));
            if (offers.isEmpty) return const SizedBox.shrink();
            return Column(
              children: [for (final o in offers.take(2)) _card(colors, o)],
            );
          },
        );
      },
    );
  }

  Widget _card(AppColors colors, Offer o) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(14, 12, 14, 0),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 12),
      decoration: BoxDecoration(
        color: colors.goldSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.local_offer, size: 18, color: colors.gold),
              const SizedBox(width: 8),
              Expanded(child: Text(o.title, style: TextStyle(color: colors.text, fontWeight: FontWeight.w900, fontSize: 14.5))),
              IconButton(
                tooltip: 'إخفاء',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.close, size: 18, color: colors.textSoft),
                onPressed: () => _dismiss(o.id),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Text(o.body, style: TextStyle(color: colors.textSoft, fontSize: 13, height: 1.55)),
          ),
          if (o.priceText.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 6),
              child: Text(o.priceText, style: TextStyle(color: colors.gold, fontWeight: FontWeight.w900, fontSize: 15)),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 8, left: 6),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: colors.primary, foregroundColor: colors.onPrimary, visualDensity: VisualDensity.compact),
                onPressed: () {
                  final msg = Uri.encodeComponent('أريد الاستفادة من العرض: ${o.title}');
                  launchUrl(Uri.parse('$whatsappUrl?text=$msg'), mode: LaunchMode.externalApplication);
                },
                icon: const Icon(Icons.chat_outlined, size: 16),
                label: const Text('اطلب العرض'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

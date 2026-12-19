import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/offer.dart';
import '../services/push_service.dart';
import '../theme/app_theme.dart';
import '../widgets/responsive.dart';
import 'admin/admin_common.dart' show fmtDateTime;

const _seenKey = 'notifications_seen_ms';

Query<Map<String, dynamic>> _query() => FirebaseFirestore.instance.collection('notifications').orderBy('createdAt', descending: true).limit(50);

/// Bell with an unread badge, shown in the home app bar.
class NotificationsBell extends StatefulWidget {
  const NotificationsBell({super.key});

  @override
  State<NotificationsBell> createState() => _NotificationsBellState();
}

class _NotificationsBellState extends State<NotificationsBell> {
  int _seenMs = 0;

  @override
  void initState() {
    super.initState();
    _loadSeen();
  }

  Future<void> _loadSeen() async {
    final p = await SharedPreferences.getInstance();
    if (mounted) setState(() => _seenMs = p.getInt(_seenKey) ?? 0);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _query().snapshots(),
      builder: (context, snap) {
        return ValueListenableBuilder<String>(
          valueListenable: userSegment,
          builder: (context, segment, _) {
            final unread = (snap.data?.docs ?? [])
                .map((d) => AppNotification.fromDoc(d.id, d.data()))
                .where((n) => audienceMatches(n.audience, segment) && (n.createdAt?.millisecondsSinceEpoch ?? 0) > _seenMs)
                .length;
            return IconButton(
              tooltip: 'الإشعارات',
              onPressed: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
                _loadSeen();
              },
              icon: Badge(
                isLabelVisible: unread > 0,
                label: Text('$unread'),
                child: const Icon(Icons.notifications_outlined, color: Colors.white),
              ),
            );
          },
        );
      },
    );
  }
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  int _seenMs = 0;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) async {
      final before = p.getInt(_seenKey) ?? 0;
      if (mounted) setState(() => _seenMs = before);
      await p.setInt(_seenKey, DateTime.now().millisecondsSinceEpoch);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.watch<ThemeController>().colors;
    return Scaffold(
      backgroundColor: colors.bg,
      appBar: AppBar(
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        title: const Text('الإشعارات'),
      ),
      body: ReadableWidth(child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _query().snapshots(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) return Center(child: CircularProgressIndicator(color: colors.gold));
          final segment = userSegment.value;
          final items = (snap.data?.docs ?? []).map((d) => AppNotification.fromDoc(d.id, d.data())).where((n) => audienceMatches(n.audience, segment)).toList();
          if (items.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.notifications_none, size: 38, color: colors.textMuted.withValues(alpha: 0.6)),
                  const SizedBox(height: 8),
                  Text('لا توجد إشعارات', style: TextStyle(color: colors.textMuted)),
                ],
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(14),
            itemCount: items.length,
            itemBuilder: (context, i) {
              final n = items[i];
              final unread = (n.createdAt?.millisecondsSinceEpoch ?? 0) > _seenMs;
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: unread ? colors.goldSoft : colors.card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: unread ? colors.border : colors.borderSoft),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        if (unread) Container(width: 8, height: 8, margin: const EdgeInsets.only(left: 8), decoration: BoxDecoration(color: colors.gold, shape: BoxShape.circle)),
                        Expanded(child: Text(n.title, style: TextStyle(color: colors.text, fontWeight: FontWeight.w800, fontSize: 14.5))),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(n.body, style: TextStyle(color: colors.textSoft, fontSize: 13, height: 1.55)),
                    const SizedBox(height: 6),
                    Text(fmtDateTime(n.createdAt), style: TextStyle(color: colors.textMuted, fontSize: 11.5)),
                  ],
                ),
              );
            },
          );
        },
      )),
    );
  }
}

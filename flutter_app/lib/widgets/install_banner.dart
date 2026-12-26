import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_theme.dart';
import '../utils/web_page.dart';

/// Web only, in a normal browser tab: suggests adding the app to the home
/// screen (opens the illustrated guide). Hidden once installed, on the phone
/// apps, or after "لاحقاً" for 14 days.
class InstallBanner extends StatefulWidget {
  final AppColors colors;
  const InstallBanner({super.key, required this.colors});

  @override
  State<InstallBanner> createState() => _InstallBannerState();
}

class _InstallBannerState extends State<InstallBanner> {
  static const _key = 'install_banner_hidden_until';
  bool _show = false;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb || isInstalledWebApp) return;
    SharedPreferences.getInstance().then((p) {
      final until = p.getInt(_key) ?? 0;
      if (mounted && DateTime.now().millisecondsSinceEpoch > until) setState(() => _show = true);
    }).catchError((_) {});
  }

  void _later() {
    setState(() => _show = false);
    final until = DateTime.now().add(const Duration(days: 14)).millisecondsSinceEpoch;
    SharedPreferences.getInstance().then((p) => p.setInt(_key, until)).catchError((_) => false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    final c = widget.colors;
    final platform = browserPlatform;
    final hint = platform == 'ios'
        ? 'من Safari: زر المشاركة ⬆️ ثم «إضافة إلى الشاشة الرئيسية»'
        : platform == 'android'
            ? 'من Chrome: القائمة ⋮ ثم «تثبيت التطبيق»'
            : 'ثبّته على جهازك ليفتح في نافذة مستقلة كتطبيق';
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 12, 14, 0),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: c.primary,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(Icons.install_mobile_rounded, color: c.onPrimary, size: 26),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ثبّت «إدارة بطاقاتك» على شاشتك الرئيسية',
                    style: TextStyle(color: c.onPrimary, fontWeight: FontWeight.w800, fontSize: 13.5)),
                const SizedBox(height: 2),
                Text(hint, style: const TextStyle(color: Colors.white, fontSize: 11.5, height: 1.4)),
              ],
            ),
          ),
          TextButton(
            onPressed: () => launchUrl(Uri.parse('https://bitaqatak.ly/install.html'), mode: LaunchMode.externalApplication),
            child: Text('الطريقة', style: TextStyle(color: c.onPrimary, fontWeight: FontWeight.w800)),
          ),
          IconButton(
            tooltip: 'لاحقاً',
            visualDensity: VisualDensity.compact,
            onPressed: _later,
            icon: const Icon(Icons.close, color: Colors.white70, size: 18),
          ),
        ],
      ),
    );
  }
}

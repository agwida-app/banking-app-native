import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/subscription.dart' show annualPriceText;
import '../services/pay_api.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// "Pay now" for the annual plan: opens the Ezone Pay page, then keeps
/// checking until the payment is confirmed. The year is added by the server,
/// and the app's subscription listener opens the app by itself; [onPaid] is
/// for screens that should close or thank the user.
class PayNowCard extends StatefulWidget {
  final AppColors colors;
  final VoidCallback? onPaid;
  const PayNowCard({super.key, required this.colors, this.onPaid});

  @override
  State<PayNowCard> createState() => _PayNowCardState();
}

class _PayNowCardState extends State<PayNowCard> with WidgetsBindingObserver {
  String? _paymentId;
  String? _url;
  bool _busy = false;
  bool _paid = false;
  String _err = '';
  Timer? _poll;
  int _checks = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PayApi.pending().then((id) {
      if (id != null && mounted) {
        setState(() => _paymentId = id);
        _check();
        _startPolling();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from the payment page: check straight away.
    if (state == AppLifecycleState.resumed && _paymentId != null && !_paid) _check();
  }

  void _startPolling() {
    _poll?.cancel();
    _checks = 0;
    _poll = Timer.periodic(const Duration(seconds: 5), (t) {
      // About 10 minutes, then the user can still tap "check".
      if (++_checks > 120 || _paid) return t.cancel();
      _check(silent: true);
    });
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _err = '';
    });
    try {
      final p = await PayApi.create();
      setState(() {
        _paymentId = p.paymentId;
        _url = p.url;
      });
      await _open();
      _startPolling();
    } catch (e) {
      setState(() => _err = e is ApiException ? e.message : 'تعذّر بدء الدفع، حاول بعد قليل');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _open() async {
    if (_url == null) return;
    final ok = await launchUrl(Uri.parse(_url!), mode: LaunchMode.externalApplication);
    if (!ok && mounted) setState(() => _err = 'تعذّر فتح صفحة الدفع');
  }

  bool _checking = false;
  Future<void> _check({bool silent = false}) async {
    final id = _paymentId;
    if (id == null || _checking) return;
    _checking = true;
    if (!silent && mounted) setState(() => _err = '');
    try {
      final s = await PayApi.status(id);
      if (!mounted) return;
      if (s == 'paid') {
        _poll?.cancel();
        setState(() => _paid = true);
        widget.onPaid?.call();
      } else if (s == 'failed' || s == 'expired') {
        _poll?.cancel();
        setState(() {
          _paymentId = null;
          _url = null;
          _err = s == 'expired' ? 'انتهت صلاحية صفحة الدفع، ابدأ من جديد' : 'لم تكتمل عملية الدفع، يمكنك المحاولة مرة أخرى';
        });
      } else if (!silent) {
        setState(() => _err = 'لم يصلنا تأكيد الدفع بعد. إن كنت دفعت فانتظر قليلاً');
      }
    } catch (e) {
      if (!silent && mounted) setState(() => _err = e is ApiException ? e.message : 'تحقق من اتصالك بالإنترنت');
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: colors.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: colors.gold.withValues(alpha: 0.6))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.verified_user_outlined, color: colors.gold),
              const SizedBox(width: 8),
              Expanded(
                child: Text('الاشتراك السنوي', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: colors.text)),
              ),
              Text(annualPriceText, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: colors.gold)),
            ],
          ),
          const SizedBox(height: 6),
          Text('ادفع بوسائل الدفع المحلية، ويُفعَّل اشتراكك تلقائياً فور تأكيد الدفع.',
              style: TextStyle(fontSize: 12, height: 1.5, color: colors.textMuted)),
          const SizedBox(height: 12),
          if (_err.isNotEmpty) MessageBanner(text: _err),
          if (_paid)
            MessageBanner(text: 'تم الدفع بنجاح وتفعيل اشتراكك لسنة كاملة 🎉', isError: false)
          else if (_paymentId == null)
            PrimaryButton(label: 'ادفع الآن', onPressed: _start, loading: _busy, colors: colors)
          else ...[
            Row(
              children: [
                SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: colors.gold)),
                const SizedBox(width: 10),
                Expanded(child: Text('بانتظار تأكيد الدفع…', style: TextStyle(fontSize: 13, color: colors.textSoft))),
              ],
            ),
            const SizedBox(height: 10),
            PrimaryButton(label: 'تحققت من الدفع', onPressed: () => _check(), loading: false, colors: colors),
            if (_url != null)
              TextButton(
                onPressed: _open,
                child: Text('فتح صفحة الدفع مرة أخرى', style: TextStyle(color: colors.gold, fontSize: 13)),
              ),
            TextButton(
              onPressed: () => setState(() {
                _poll?.cancel();
                _paymentId = null;
                _url = null;
                _err = '';
              }),
              child: Text('بدء عملية دفع جديدة', style: TextStyle(color: colors.textMuted, fontSize: 12)),
            ),
          ],
        ],
      ),
    );
  }
}

/// Full page with [PayNowCard], opened from the trial banner.
class PaymentScreen extends StatelessWidget {
  final AppColors colors;
  const PaymentScreen({super.key, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: colors.bg,
      appBar: AppBar(backgroundColor: colors.bg, foregroundColor: colors.text, elevation: 0, title: const Text('الاشتراك', style: TextStyle(fontSize: 16))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            PayNowCard(
              colors: colors,
              onPaid: () => Future.delayed(const Duration(seconds: 2), () {
                if (context.mounted) Navigator.of(context).maybePop();
              }),
            ),
          ],
        ),
      ),
    );
  }
}

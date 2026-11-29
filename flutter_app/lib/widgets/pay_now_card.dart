import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/subscription.dart' show annualPlan;
import '../services/pay_api.dart';
import '../theme/app_theme.dart';
import 'common.dart';

const _price = '99 د.ل';

/// Subscription card with "Pay now". The payment itself happens in
/// [showPaymentSheet]; the year is added by the server and the app's
/// subscription listener opens the app by itself. [onPaid] is for screens
/// that should close afterwards.
class PayNowCard extends StatefulWidget {
  final AppColors colors;
  final VoidCallback? onPaid;
  const PayNowCard({super.key, required this.colors, this.onPaid});

  @override
  State<PayNowCard> createState() => _PayNowCardState();
}

class _PayNowCardState extends State<PayNowCard> {
  String? _pendingId;

  @override
  void initState() {
    super.initState();
    _loadPending();
  }

  Future<void> _loadPending() async {
    final id = await PayApi.pending();
    if (mounted) setState(() => _pendingId = id);
  }

  Future<void> _pay({String? resumeId}) async {
    final paid = await showPaymentSheet(context, widget.colors, resumePaymentId: resumeId);
    await _loadPending();
    if (paid == true) widget.onPaid?.call();
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [colors.gold.withValues(alpha: 0.22), colors.card],
        ),
        border: Border.all(color: colors.gold.withValues(alpha: 0.5)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: colors.gold.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(12)),
                child: Icon(Icons.workspace_premium_rounded, color: colors.gold),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('الاشتراك السنوي', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: colors.text)),
                    Text('${annualPlan.months} شهراً من الاستخدام الكامل', style: TextStyle(fontSize: 12, color: colors.textMuted)),
                  ],
                ),
              ),
              Text(_price, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: colors.gold)),
            ],
          ),
          const SizedBox(height: 14),
          for (final f in const ['حفظ ومزامنة عملائك على كل أجهزتك', 'التصدير والمشاركة دون حدود', 'يُفعَّل تلقائياً فور تأكيد الدفع'])
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Icon(Icons.check_circle_rounded, size: 16, color: colors.gold),
                  const SizedBox(width: 8),
                  Expanded(child: Text(f, style: TextStyle(fontSize: 13, color: colors.textSoft))),
                ],
              ),
            ),
          const SizedBox(height: 10),
          if (_pendingId != null) ...[
            MessageBanner(text: 'لديك عملية دفع لم تُؤكَّد بعد', isError: false),
            PrimaryButton(label: 'متابعة عملية الدفع', onPressed: () => _pay(resumeId: _pendingId), loading: false, colors: colors),
            TextButton(
              onPressed: () => _pay(),
              child: Text('بدء عملية دفع جديدة', style: TextStyle(color: colors.textMuted, fontSize: 12)),
            ),
          ] else
            PrimaryButton(label: 'ادفع الآن', onPressed: () => _pay(), loading: false, colors: colors),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.lock_outline_rounded, size: 13, color: colors.textMuted),
              const SizedBox(width: 4),
              Text('دفع آمن عبر Ezone Pay بوسائل الدفع المحلية', style: TextStyle(fontSize: 11, color: colors.textMuted)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet: choose a payment method → pay on the Ezone Pay page →
/// waiting for confirmation → success. Returns true when paid.
Future<bool?> showPaymentSheet(BuildContext context, AppColors colors, {String? resumePaymentId, @visibleForTesting List<PayMethod>? debugMethods}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: colors.card,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
    builder: (_) => _PaymentSheet(colors: colors, resumePaymentId: resumePaymentId, debugMethods: debugMethods),
  );
}

enum _Stage { methods, creating, waiting, paid }

class _PaymentSheet extends StatefulWidget {
  final AppColors colors;
  final String? resumePaymentId;
  final List<PayMethod>? debugMethods;
  const _PaymentSheet({required this.colors, this.resumePaymentId, this.debugMethods});

  @override
  State<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<_PaymentSheet> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  _Stage _stage = _Stage.methods;
  List<PayMethod>? _methods;
  bool _methodsFailed = false;
  PayMethod? _picked;
  String? _paymentId;
  String? _url;
  String _err = '';
  String _note = '';
  Timer? _poll;
  int _checks = 0;
  bool _checking = false;
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.resumePaymentId != null) {
      _paymentId = widget.resumePaymentId;
      _stage = _Stage.waiting;
      _startPolling();
      _check();
    } else if (widget.debugMethods != null) {
      _methods = widget.debugMethods;
    } else {
      _loadMethods();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _stage == _Stage.waiting) _check();
  }

  Future<void> _loadMethods() async {
    setState(() {
      _methods = null;
      _methodsFailed = false;
      _err = '';
    });
    try {
      final list = await PayApi.methods();
      if (mounted) setState(() => _methods = list);
    } catch (e) {
      if (mounted) {
        setState(() {
          _methods = const [];
          _methodsFailed = true;
          _err = e is ApiException ? e.message : 'تعذّر تحميل وسائل الدفع';
        });
      }
    }
  }

  Future<void> _start(PayMethod? method) async {
    HapticFeedback.selectionClick();
    setState(() {
      _picked = method;
      _stage = _Stage.creating;
      _err = '';
    });
    try {
      final p = await PayApi.create(methodId: method?.id);
      _paymentId = p.paymentId;
      _url = p.url;
      if (!mounted) return;
      setState(() => _stage = _Stage.waiting);
      _startPolling();
      await _open();
    } catch (e) {
      if (mounted) {
        setState(() {
          _stage = _Stage.methods;
          _err = e is ApiException ? e.message : 'تعذّر بدء الدفع، حاول بعد قليل';
        });
      }
    }
  }

  Future<void> _open() async {
    if (_url == null) return;
    final uri = Uri.parse(_url!);
    // Opens on top of the app (Chrome Custom Tab), falling back to the browser.
    var ok = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
    if (!ok) ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) setState(() => _err = 'تعذّر فتح صفحة الدفع');
  }

  void _startPolling() {
    _poll?.cancel();
    _checks = 0;
    _poll = Timer.periodic(const Duration(seconds: 5), (t) {
      if (++_checks > 120 || _stage != _Stage.waiting) return t.cancel();
      _check(silent: true);
    });
  }

  Future<void> _check({bool silent = false}) async {
    final id = _paymentId;
    if (id == null || _checking) return;
    _checking = true;
    if (!silent && mounted) {
      setState(() {
        _err = '';
        _note = '';
      });
    }
    try {
      final s = await PayApi.status(id);
      if (!mounted) return;
      if (s == 'paid') {
        _poll?.cancel();
        HapticFeedback.mediumImpact();
        setState(() => _stage = _Stage.paid);
      } else if (s == 'failed' || s == 'expired') {
        _poll?.cancel();
        setState(() {
          _stage = _Stage.methods;
          _paymentId = null;
          _url = null;
          _err = s == 'expired' ? 'انتهت صلاحية صفحة الدفع، اختر وسيلة الدفع من جديد' : 'لم تكتمل عملية الدفع، يمكنك المحاولة مرة أخرى';
        });
        if (_methods == null) _loadMethods();
      } else if (!silent) {
        setState(() => _note = 'لم يصلنا تأكيد الدفع بعد. إن كنت أتممت الدفع فانتظر لحظات');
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
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 10, 18, 18 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(width: 42, height: 4, decoration: BoxDecoration(color: colors.border, borderRadius: BorderRadius.circular(2))),
          ),
          const SizedBox(height: 10),
          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              transitionBuilder: fadeSlideTransition,
              child: KeyedSubtree(key: ValueKey(_stage), child: _body(colors)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(AppColors colors, String title, String subtitle, {bool closable = true}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: colors.text)),
                const SizedBox(height: 4),
                Text(subtitle, style: TextStyle(fontSize: 13, color: colors.textMuted)),
              ],
            ),
          ),
          if (closable)
            IconButton(
              tooltip: 'إغلاق',
              onPressed: () => Navigator.of(context).pop(false),
              icon: Icon(Icons.cancel_outlined, color: colors.textMuted),
            ),
        ],
      ),
    );
  }

  Widget _body(AppColors colors) {
    switch (_stage) {
      case _Stage.methods:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(colors, 'اختر وسيلة الدفع', 'الاشتراك السنوي · $_price'),
            if (_err.isNotEmpty) MessageBanner(text: _err),
            if (_methods == null)
              _methodsSkeleton(colors)
            else
              Container(
                decoration: BoxDecoration(
                  color: colors.bg.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: colors.border),
                ),
                child: Column(
                  children: [
                    if (_methods!.isEmpty)
                      _methodRow(colors, null, 'جميع وسائل الدفع المحلية', null, last: true)
                    else
                      for (var i = 0; i < _methods!.length; i++)
                        _methodRow(colors, _methods![i], _methods![i].name, _methods![i].logoUrl, last: i == _methods!.length - 1),
                  ],
                ),
              ),
            if (_methodsFailed)
              TextButton(onPressed: _loadMethods, child: Text('إعادة المحاولة', style: TextStyle(color: colors.gold))),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.lock_outline_rounded, size: 13, color: colors.textMuted),
                const SizedBox(width: 4),
                Text('تتم عملية الدفع بأمان عبر Ezone Pay', style: TextStyle(fontSize: 11, color: colors.textMuted)),
              ],
            ),
          ],
        );
      case _Stage.creating:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Column(
            children: [
              SizedBox(width: 34, height: 34, child: CircularProgressIndicator(strokeWidth: 3, color: colors.gold)),
              const SizedBox(height: 16),
              Text('جارٍ تجهيز صفحة الدفع…', style: TextStyle(fontSize: 14, color: colors.textSoft)),
            ],
          ),
        );
      case _Stage.waiting:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(colors, 'بانتظار تأكيد الدفع', _picked != null ? 'عبر ${_picked!.name} · $_price' : 'الاشتراك السنوي · $_price'),
            Center(child: _pulsingIcon(colors)),
            const SizedBox(height: 16),
            Text('أكمل الدفع في الصفحة التي فُتحت، ثم عد إلى هنا.\nسيُفعَّل اشتراكك تلقائياً فور وصول التأكيد.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 13, height: 1.7, color: colors.textSoft)),
            const SizedBox(height: 14),
            if (_err.isNotEmpty) MessageBanner(text: _err),
            if (_note.isNotEmpty) MessageBanner(text: _note, isError: false),
            PrimaryButton(label: 'تحققت من الدفع', onPressed: () => _check(), loading: false, colors: colors),
            if (_url != null)
              TextButton.icon(
                onPressed: _open,
                icon: Icon(Icons.open_in_new_rounded, size: 16, color: colors.gold),
                label: Text('فتح صفحة الدفع مرة أخرى', style: TextStyle(color: colors.gold, fontSize: 13)),
              ),
            TextButton(
              onPressed: () {
                _poll?.cancel();
                setState(() {
                  _stage = _Stage.methods;
                  _paymentId = null;
                  _url = null;
                  _err = '';
                  _note = '';
                });
                if (_methods == null) _loadMethods();
              },
              child: Text('تغيير وسيلة الدفع', style: TextStyle(color: colors.textMuted, fontSize: 12)),
            ),
          ],
        );
      case _Stage.paid:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 18),
            Center(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 600),
                curve: Curves.elasticOut,
                builder: (_, v, child) => Transform.scale(scale: v, child: child),
                child: Container(
                  width: 84,
                  height: 84,
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: kGreen),
                  child: const Icon(Icons.check_rounded, color: Colors.white, size: 52),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text('تم الدفع بنجاح', textAlign: TextAlign.center, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: colors.text)),
            const SizedBox(height: 6),
            Text('تم تفعيل اشتراكك السنوي، شكراً لك 🎉', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: colors.textSoft)),
            const SizedBox(height: 22),
            PrimaryButton(label: 'متابعة', onPressed: () => Navigator.of(context).pop(true), loading: false, colors: colors),
          ],
        );
    }
  }

  Widget _pulsingIcon(AppColors colors) {
    return SizedBox(
      width: 110,
      height: 110,
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (_, __) {
          final t = _pulse.value;
          return Stack(
            alignment: Alignment.center,
            children: [
              for (final d in [0.0, 0.5])
                Opacity(
                  opacity: (1 - ((t + d) % 1)).clamp(0.0, 1.0) * 0.5,
                  child: Container(
                    width: 60 + 50 * ((t + d) % 1),
                    height: 60 + 50 * ((t + d) % 1),
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: colors.gold, width: 2)),
                  ),
                ),
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(shape: BoxShape.circle, color: colors.gold.withValues(alpha: 0.18)),
                child: Icon(Icons.hourglass_top_rounded, color: colors.gold, size: 30),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _methodRow(AppColors colors, PayMethod? method, String name, String? logoUrl, {required bool last}) {
    return InkWell(
      onTap: () => _start(method),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: colors.border))),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: colors.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: colors.border),
              ),
              child: logoUrl == null
                  ? Icon(method == null ? Icons.account_balance_wallet_outlined : Icons.payments_outlined, color: colors.gold)
                  : Image.network(
                      logoUrl,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => Icon(Icons.payments_outlined, color: colors.gold),
                    ),
            ),
            const SizedBox(width: 14),
            Expanded(child: Text(name, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: colors.text))),
            Icon(Icons.chevron_left_rounded, color: colors.textMuted),
          ],
        ),
      ),
    );
  }

  Widget _methodsSkeleton(AppColors colors) {
    return Column(
      children: [
        for (var i = 0; i < 4; i++)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            height: 64,
            decoration: BoxDecoration(color: colors.bg.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(14)),
            child: Row(
              children: [
                const SizedBox(width: 14),
                Container(width: 44, height: 44, decoration: BoxDecoration(color: colors.border, borderRadius: BorderRadius.circular(12))),
                const SizedBox(width: 14),
                Container(width: 110, height: 12, decoration: BoxDecoration(color: colors.border, borderRadius: BorderRadius.circular(6))),
              ],
            ),
          ),
      ],
    );
  }
}

/// Full page with [PayNowCard], opened from the trial/expiry banner.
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
              onPaid: () {
                if (context.mounted) Navigator.of(context).maybePop();
              },
            ),
          ],
        ),
      ),
    );
  }
}

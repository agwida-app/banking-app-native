import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/app_config.dart';
import '../services/pay_api.dart';
import '../theme/app_theme.dart';
import 'common.dart';
import 'price_tag.dart';
import 'responsive.dart';
import '../config/build_flags.dart';

/// Subscription card with "Pay now"; the payment happens on the checkout
/// page. The year is added by the server and the app's subscription listener
/// opens the app by itself.
class PayNowCard extends StatefulWidget {
  final AppColors colors;
  const PayNowCard({super.key, required this.colors});

  @override
  State<PayNowCard> createState() => _PayNowCardState();
}

class _PayNowCardState extends State<PayNowCard> {
  String? _pendingId;
  bool _busy = false;
  String _err = '';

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
    await openCheckout(context, widget.colors, resumePaymentId: resumeId);
    await _loadPending();
  }

  /// Price set to 0 by the owner: activate straight away, no payment page.
  Future<void> _activateFree() async {
    setState(() {
      _busy = true;
      _err = '';
    });
    try {
      await PayApi.create();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تفعيل اشتراكك السنوي مجاناً 🎉')));
    } catch (e) {
      if (mounted) setState(() => _err = e is ApiException ? e.message : 'تعذّر التفعيل، حاول بعد قليل');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    // Google Play build: no in-app purchase. Only the owner's "free year"
    // (price 0, nothing to pay) stays, since that isn't a sale.
    if (kPlayStoreBuild) {
      return ValueListenableBuilder<AppConfig>(
        valueListenable: appConfig,
        builder: (context, c, _) => c.isFree ? _card(context) : const SizedBox.shrink(),
      );
    }
    return _card(context);
  }

  Widget _card(BuildContext context) {
    final colors = widget.colors;
    return Hero(
      tag: 'checkout-summary',
      child: Material(
        type: MaterialType.transparency,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: _summaryDecoration(colors),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SummaryHeader(colors: colors),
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
              if (_err.isNotEmpty) MessageBanner(text: _err),
              ValueListenableBuilder<AppConfig>(
                valueListenable: appConfig,
                builder: (context, cfg, _) {
                  if (cfg.isFree) {
                    return PrimaryButton(label: 'تفعيل الاشتراك مجاناً', onPressed: _activateFree, loading: _busy, colors: colors);
                  }
                  if (_pendingId != null) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        PrimaryButton(label: 'متابعة عملية الدفع', onPressed: () => _pay(resumeId: _pendingId), loading: false, colors: colors),
                        TextButton(
                          onPressed: () => _pay(),
                          child: Text('بدء عملية دفع جديدة', style: TextStyle(color: colors.textMuted, fontSize: 12)),
                        ),
                      ],
                    );
                  }
                  return PrimaryButton(label: 'ادفع الآن', onPressed: () => _pay(), loading: false, colors: colors);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

BoxDecoration _summaryDecoration(AppColors colors) => BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      gradient: LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [colors.gold.withValues(alpha: 0.22), colors.card],
      ),
      border: Border.all(color: colors.gold.withValues(alpha: 0.5)),
    );

class _SummaryHeader extends StatelessWidget {
  final AppColors colors;
  const _SummaryHeader({required this.colors});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(color: colors.gold.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
          child: Icon(Icons.workspace_premium_rounded, color: colors.gold),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('الاشتراك السنوي', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: colors.text)),
              const SizedBox(height: 4),
              PriceTag(colors: colors, size: 20, showPeriod: true),
            ],
          ),
        ),
      ],
    );
  }
}

/// Opens the checkout page (fade + rise). Returns true when paid.
Future<bool?> openCheckout(BuildContext context, AppColors colors, {String? resumePaymentId}) {
  if (kPlayStoreBuild) return Future.value(null); // no in-app payment on Google Play
  return Navigator.of(context).push<bool>(PageRouteBuilder(
    transitionDuration: const Duration(milliseconds: 380),
    reverseTransitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (_, __, ___) => CheckoutScreen(colors: colors, resumePaymentId: resumePaymentId),
    transitionsBuilder: (_, a, __, child) {
      final curved = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(position: Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(curved), child: child),
      );
    },
  ));
}

enum _Stage { choose, creating, waiting, paid }

/// Full-screen checkout: order summary → pick a payment method (grid) →
/// pay on the Ezone Pay page (opened over the app) → waiting → success.
class CheckoutScreen extends StatefulWidget {
  final AppColors colors;
  final String? resumePaymentId;
  @visibleForTesting
  final List<PayMethod>? debugMethods;
  const CheckoutScreen({super.key, required this.colors, this.resumePaymentId, this.debugMethods});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  _Stage _stage = _Stage.choose;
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

  AppColors get colors => widget.colors;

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

  Future<void> _start() async {
    HapticFeedback.selectionClick();
    setState(() {
      _stage = _Stage.creating;
      _err = '';
    });
    try {
      final p = await PayApi.create(methodId: appConfig.value.isFree ? null : _picked?.id);
      if (p.free) {
        if (!mounted) return;
        HapticFeedback.mediumImpact();
        setState(() => _stage = _Stage.paid);
        return;
      }
      _paymentId = p.paymentId;
      _url = p.url;
      if (!mounted) return;
      setState(() => _stage = _Stage.waiting);
      _startPolling();
      await _open();
    } catch (e) {
      if (mounted) {
        setState(() {
          _stage = _Stage.choose;
          _err = e is ApiException ? e.message : 'تعذّر بدء الدفع، حاول بعد قليل';
        });
      }
    }
  }

  Future<void> _open() async {
    if (_url == null) return;
    final uri = Uri.parse(_url!);
    // Opens over the app (Chrome Custom Tab), falling back to the browser.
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
        _backToChoose(s == 'expired' ? 'انتهت صلاحية صفحة الدفع، ابدأ من جديد' : 'لم تكتمل عملية الدفع، يمكنك المحاولة مرة أخرى');
      } else if (!silent) {
        setState(() => _note = 'لم يصلنا تأكيد الدفع بعد. إن كنت أتممت الدفع فانتظر لحظات');
      }
    } catch (e) {
      if (!silent && mounted) setState(() => _err = e is ApiException ? e.message : 'تحقق من اتصالك بالإنترنت');
    } finally {
      _checking = false;
    }
  }

  void _backToChoose([String err = '']) {
    _poll?.cancel();
    setState(() {
      _stage = _Stage.choose;
      _paymentId = null;
      _url = null;
      _err = err;
      _note = '';
    });
    if (_methods == null) _loadMethods();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: colors.bg,
      appBar: AppBar(
        backgroundColor: colors.bg,
        foregroundColor: colors.text,
        elevation: 0,
        title: const Text('إتمام الاشتراك', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        leading: IconButton(
          tooltip: 'إغلاق',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(_stage == _Stage.paid),
        ),
      ),
      body: ReadableWidth(child: SafeArea(
        top: false,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 320),
          transitionBuilder: fadeSlideTransition,
          child: KeyedSubtree(key: ValueKey(_stage), child: _body()),
        ),
      )),
    );
  }

  Widget _body() {
    switch (_stage) {
      case _Stage.choose:
      case _Stage.creating:
        return _chooseView();
      case _Stage.waiting:
        return _waitingView();
      case _Stage.paid:
        return _paidView();
    }
  }

  // ---------- choose ----------

  Widget _chooseView() {
    final creating = _stage == _Stage.creating;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
            children: [
              Hero(
                tag: 'checkout-summary',
                child: Material(
                  type: MaterialType.transparency,
                  child: Container(
                    padding: const EdgeInsets.all(18),
                    decoration: _summaryDecoration(colors),
                    child: _SummaryHeader(colors: colors),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Text('اختر وسيلة الدفع', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: colors.text)),
              const SizedBox(height: 12),
              if (_err.isNotEmpty) MessageBanner(text: _err),
              if (_methods == null)
                _gridSkeleton()
              else if (_methods!.isEmpty)
                _methodTile(null, 'جميع وسائل الدفع المحلية', null, wide: true)
              else
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.25,
                  children: [for (final m in _methods!) _methodTile(m, m.name, m.logoUrl)],
                ),
              if (_methodsFailed) TextButton(onPressed: _loadMethods, child: Text('إعادة المحاولة', style: TextStyle(color: colors.gold))),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
          decoration: BoxDecoration(color: colors.bg, border: Border(top: BorderSide(color: colors.border))),
          child: ValueListenableBuilder<AppConfig>(
            valueListenable: appConfig,
            builder: (context, cfg, _) {
              if (cfg.isFree) {
                return PrimaryButton(label: 'تفعيل الاشتراك مجاناً', onPressed: creating ? null : _start, loading: creating, colors: colors);
              }
              final ready = _methods != null && (_methods!.isEmpty || _picked != null);
              final label = _picked != null ? 'ادفع ${cfg.priceText} عبر ${_picked!.name}' : 'ادفع ${cfg.priceText}';
              return PrimaryButton(label: label, onPressed: ready && !creating ? _start : null, loading: creating, colors: colors);
            },
          ),
        ),
      ],
    );
  }

  Widget _methodTile(PayMethod? method, String name, String? logoUrl, {bool wide = false}) {
    final selected = method != null && _picked?.id == method.id;
    return GestureDetector(
      onTap: _stage == _Stage.creating
          ? null
          : () {
              HapticFeedback.selectionClick();
              if (method == null) {
                _start();
              } else {
                setState(() => _picked = method);
              }
            },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: wide ? 84 : null,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? colors.gold.withValues(alpha: 0.12) : colors.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: selected ? colors.gold : colors.border, width: selected ? 2 : 1),
          boxShadow: selected ? [BoxShadow(color: colors.gold.withValues(alpha: 0.25), blurRadius: 14)] : null,
        ),
        child: Stack(
          children: [
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                    child: logoUrl == null
                        ? Icon(method == null ? Icons.account_balance_wallet_outlined : Icons.payments_outlined, color: const Color(0xFF0E2560))
                        : Image.network(logoUrl, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Icon(Icons.payments_outlined, color: Color(0xFF0E2560))),
                  ),
                  const SizedBox(height: 8),
                  Text(name,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: colors.text)),
                ],
              ),
            ),
            if (selected)
              PositionedDirectional(
                top: 0,
                start: 0,
                child: Container(
                  decoration: BoxDecoration(color: colors.gold, shape: BoxShape.circle),
                  padding: const EdgeInsets.all(2),
                  child: Icon(Icons.check_rounded, size: 16, color: colors.bg),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _gridSkeleton() {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.25,
      children: [
        for (var i = 0; i < 4; i++)
          Container(decoration: BoxDecoration(color: colors.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: colors.border))),
      ],
    );
  }

  // ---------- waiting ----------

  Widget _waitingView() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
      children: [
        Center(child: _pulsingIcon()),
        const SizedBox(height: 22),
        Text('بانتظار تأكيد الدفع', textAlign: TextAlign.center, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: colors.text)),
        const SizedBox(height: 8),
        ValueListenableBuilder<AppConfig>(
          valueListenable: appConfig,
          builder: (context, cfg, _) => Text(
            _picked != null ? '${cfg.priceText} عبر ${_picked!.name}' : 'الاشتراك السنوي',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: colors.gold),
          ),
        ),
        const SizedBox(height: 14),
        Text('أكمل الدفع في الصفحة التي فُتحت ثم عد إلى هنا.\nسيُفعَّل اشتراكك تلقائياً فور وصول التأكيد.',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, height: 1.8, color: colors.textSoft)),
        const SizedBox(height: 22),
        if (_err.isNotEmpty) MessageBanner(text: _err),
        if (_note.isNotEmpty) MessageBanner(text: _note, isError: false),
        PrimaryButton(label: 'تحققت من الدفع', onPressed: () => _check(), loading: false, colors: colors),
        const SizedBox(height: 6),
        if (_url != null)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: colors.gold,
              side: BorderSide(color: colors.border),
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _open,
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
            label: const Text('فتح صفحة الدفع مرة أخرى'),
          ),
        TextButton(
          onPressed: () => _backToChoose(),
          child: Text('تغيير وسيلة الدفع', style: TextStyle(color: colors.textMuted, fontSize: 13)),
        ),
      ],
    );
  }

  Widget _pulsingIcon() {
    return SizedBox(
      width: 140,
      height: 140,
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
                    width: 76 + 64 * ((t + d) % 1),
                    height: 76 + 64 * ((t + d) % 1),
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: colors.gold, width: 2)),
                  ),
                ),
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(shape: BoxShape.circle, color: colors.gold.withValues(alpha: 0.18)),
                child: Icon(Icons.hourglass_top_rounded, color: colors.gold, size: 36),
              ),
            ],
          );
        },
      ),
    );
  }

  // ---------- paid ----------

  Widget _paidView() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 40, 22, 22),
      children: [
        Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 700),
            curve: Curves.elasticOut,
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: kGreen,
                boxShadow: [BoxShadow(color: kGreen.withValues(alpha: 0.4), blurRadius: 30)],
              ),
              child: const Icon(Icons.check_rounded, color: Colors.white, size: 62),
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text(appConfig.value.isFree ? 'تم التفعيل بنجاح' : 'تم الدفع بنجاح', textAlign: TextAlign.center, style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900, color: colors.text)),
        const SizedBox(height: 8),
        Text(appConfig.value.isFree ? 'تم تفعيل اشتراكك السنوي مجاناً 🎉' : 'تم تفعيل اشتراكك السنوي، شكراً لك 🎉', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: colors.textSoft)),
        const SizedBox(height: 30),
        PrimaryButton(label: 'متابعة', onPressed: () => Navigator.of(context).pop(true), loading: false, colors: colors),
      ],
    );
  }
}

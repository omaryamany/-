import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/prayer.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';

/// الأذونات اللي التطبيق محتاجها — بتتعرض مرة واحدة في أول فتحة، ومن «المزيد» في أي وقت
class Perms {
  static const _ch = MethodChannel('murattil/perm');
  static const shownKey = 'perm.shown.v1';

  static Future<Map<String, bool>> status() async {
    try {
      final m = await _ch.invokeMapMethod<String, bool>('status');
      return m ?? {};
    } catch (_) {
      return {};
    }
  }

  static Future<bool> request(String p) async {
    try {
      return await _ch.invokeMethod<bool>('request', {'p': p}) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> open(String what) async {
    try {
      await _ch.invokeMethod(what);
    } catch (_) {}
  }

  static Future<void> openUrl(String u) async {
    try {
      await _ch.invokeMethod('url', {'u': u});
    } catch (_) {}
  }

  static const privacyUrl = 'https://github.com/omaryamany/-/blob/main/PRIVACY.md';

  static Future<bool> shown() async => (await SharedPreferences.getInstance()).getBool(shownKey) ?? false;
  static Future<void> markShown() async => (await SharedPreferences.getInstance()).setBool(shownKey, true);
}

Future<void> openPermissions(BuildContext context, {bool firstRun = false}) =>
    Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => PermissionsScreen(firstRun: firstRun)));

class _Item {
  final String key;
  final IconData icon;
  final String title, why;
  const _Item(this.key, this.icon, this.title, this.why);
}

const _items = [
  _Item('notif', Icons.notifications_active_rounded, 'الإشعارات', 'تذكير الورد والأذكار، وإشعار الأذان وزرار إيقافه.'),
  _Item('exact', Icons.alarm_rounded, 'المنبّهات والتذكيرات', 'عشان الأذان يشتغل في ميعاده بالظبط وبصوت كامل.'),
  _Item('location', Icons.location_on_rounded, 'الموقع التقريبي', 'لحساب مواقيت الصلاة واتجاه القبلة. بيتحسب على موبايلك ومش بيتبعت لأي حد.'),
  _Item('mic', Icons.mic_rounded, 'الميكروفون', 'للتسميع في وضع الحفظ: بتقرأ والتطبيق يقولك صح ولا فيه كلمة غلط.'),
  _Item('battery', Icons.battery_charging_full_rounded, 'تشغيل في الخلفية', 'بعض الموبايلات (زي سامسونج) بتوقف التطبيقات لتوفير البطارية فيتأخر الأذان. من صفحة التطبيق اختار: البطارية ← بدون قيود.'),
];

class PermissionsScreen extends StatefulWidget {
  final bool firstRun;
  const PermissionsScreen({super.key, this.firstRun = false});
  @override
  State<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends State<PermissionsScreen> with WidgetsBindingObserver {
  Map<String, bool> _s = {};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // الرجوع من صفحة الإعدادات: نحدّث الحالة
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final s = await Perms.status();
    if (mounted) setState(() => _s = s);
  }

  bool _ok(String k) => _s[k] ?? false;

  Future<void> _ask(String k) async {
    switch (k) {
      case 'notif':
      case 'mic':
        await Perms.request(k);
      case 'location':
        final ok = await Perms.request(k);
        // أول ما الموقع يتسمح: نحدد المدينة ونحسب المواقيت على طول
        if (ok && !PrayerStore.instance.configured) {
          final err = await PrayerStore.instance.locate();
          if (err != null && mounted) toast(context, err);
        }
      case 'exact':
        await Perms.open('exact');
      case 'battery':
        await Perms.open('battery');
    }
    await _refresh();
  }

  /// اسمح بالكل: الأذونات اللي بتطلع نافذة، واحدة ورا التانية، وبعدها صفحة المنبّهات
  Future<void> _all() async {
    setState(() => _busy = true);
    for (final k in ['notif', 'location', 'mic']) {
      if (!_ok(k)) await _ask(k);
    }
    if (!_ok('exact')) await _ask('exact');
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _done() async {
    await Perms.markShown();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final allOk = _items.where((i) => i.key != 'battery').every((i) => _ok(i.key));
    return PopScope(
      canPop: !widget.firstRun,
      onPopInvokedWithResult: (did, _) {
        if (!did) _done();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('الأذونات'),
          automaticallyImplyLeading: !widget.firstRun,
          actions: [if (widget.firstRun) TextButton(onPressed: _done, child: const Text('لاحقًا'))],
        ),
        body: SafeArea(
          child: Column(children: [
            Expanded(
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 16), children: [
                Text('عشان مُرتِّل يشتغل صح', style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text('التطبيق مجاني وبدون حسابات، ومحتاج الأذونات دي بس عشان الأذان والتذكيرات والتسميع.',
                    style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
                const SizedBox(height: 14),
                for (final i in _items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SoftCard(
                      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                      child: Row(children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: (_ok(i.key) ? AppColors.turquoise : AppColors.amber).withValues(alpha: .14),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(i.icon, color: _ok(i.key) ? AppColors.turquoise : AppColors.amber),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(i.title, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                            Text(i.why, style: t.bodySmall?.copyWith(height: 1.5)),
                          ]),
                        ),
                        const SizedBox(width: 6),
                        _ok(i.key)
                            ? const Icon(Icons.check_circle_rounded, color: AppColors.turquoise, size: 28)
                            : FilledButton.tonal(
                                onPressed: () => _ask(i.key),
                                child: Text(i.key == 'battery' ? 'فتح' : 'السماح'),
                              ),
                      ]),
                    ),
                  ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: allOk
                    ? FilledButton.icon(onPressed: _done, icon: const Icon(Icons.check_rounded), label: const Text('تمام، يلا بينا'))
                    : FilledButton.icon(
                        onPressed: _busy ? null : _all,
                        icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.verified_user_rounded),
                        label: const Text('اسمح بالكل'),
                      ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

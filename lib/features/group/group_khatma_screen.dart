import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/arabic.dart';
import '../../core/quran.dart';
import '../../core/server.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../shell.dart';

void openGroupKhatma(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GroupKhatmaHome()));

/// اسم المستخدم مرة واحدة (بيظهر للي معاه في الختمة/الجلسة)
Future<String?> askName(BuildContext context) async {
  final old = await Server.name();
  if (old != null && old.isNotEmpty) return old;
  if (!context.mounted) return null;
  final ctl = TextEditingController();
  final n = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('اسمك إيه؟'),
      content: TextField(controller: ctl, autofocus: true, maxLength: 30, decoration: const InputDecoration(hintText: 'الاسم اللي هيظهر لأصحابك')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(c, ctl.text.trim()), child: const Text('تمام')),
      ],
    ),
  );
  if (n == null || n.isEmpty) return null;
  await Server.setName(n);
  return n;
}

/// الختمات الجماعية اللي المستخدم فيها (محفوظة على الجهاز)
class _MyKhatmas {
  static Future<List<Map<String, dynamic>>> load() async {
    final p = await SharedPreferences.getInstance();
    return ((jsonDecode(p.getString('group.khatmas') ?? '[]') as List).cast<Map>()).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  static Future<void> add(String code, String title, {String? adminKey}) async {
    final l = await load();
    l.removeWhere((e) => e['code'] == code);
    l.insert(0, {'code': code, 'title': title, if (adminKey != null) 'admin': adminKey});
    (await SharedPreferences.getInstance()).setString('group.khatmas', jsonEncode(l));
  }

  static Future<void> remove(String code) async {
    final l = await load()
      ..removeWhere((e) => e['code'] == code);
    (await SharedPreferences.getInstance()).setString('group.khatmas', jsonEncode(l));
  }
}

class GroupKhatmaHome extends StatefulWidget {
  const GroupKhatmaHome({super.key});
  @override
  State<GroupKhatmaHome> createState() => _GroupKhatmaHomeState();
}

class _GroupKhatmaHomeState extends State<GroupKhatmaHome> {
  List<Map<String, dynamic>> _mine = [];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final l = await _MyKhatmas.load();
    if (mounted) setState(() => _mine = l);
  }

  Future<void> _create() async {
    final ctl = TextEditingController(text: 'ختمة العيلة');
    final title = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('ختمة جماعية جديدة'),
        content: TextField(controller: ctl, autofocus: true, maxLength: 40, decoration: const InputDecoration(labelText: 'اسم الختمة')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, ctl.text.trim()), child: const Text('إنشاء')),
        ],
      ),
    );
    if (title == null || !mounted) return;
    try {
      final k = await Server.post('/api/khatma', {'title': title});
      await _MyKhatmas.add(k['code'] as String, k['title'] as String, adminKey: k['adminKey'] as String?);
      if (!mounted) return;
      await _open(k['code'] as String);
    } on ServerError catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }

  Future<void> _join() async {
    final ctl = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('انضم لختمة'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 24, letterSpacing: 6, fontWeight: FontWeight.w800),
          decoration: const InputDecoration(hintText: 'الكود'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, ctl.text.trim().toUpperCase()), child: const Text('انضم')),
        ],
      ),
    );
    if (code == null || code.isEmpty || !mounted) return;
    try {
      final k = await Server.get('/api/khatma/$code');
      await _MyKhatmas.add(code, k['title'] as String);
      if (mounted) await _open(code);
    } on ServerError catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }

  Future<void> _open(String code) async {
    final mine = _mine.firstWhere((e) => e['code'] == code, orElse: () => const {});
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => GroupKhatmaScreen(code: code, adminKey: mine['admin'] as String?)));
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('الختمة الجماعية')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
        HeroCard(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('اختموا القرآن سوا', style: t.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('اعمل ختمة وابعت الكود لعيلتك أو أصحابك. كل واحد يحجز جزء ويعلّم عليه لما يخلّصه، ولما الـ٣٠ جزء يخلصوا تبدأ ختمة جديدة.',
                style: t.bodyMedium?.copyWith(color: Colors.white70)),
          ]),
        ),
        const SizedBox(height: 12),
        if (!Server.enabled)
          const EmptyView(icon: Icons.cloud_off_rounded, text: 'الميزة دي محتاجة اتصال بسيرفر مُرتِّل، وهتتفعّل قريب إن شاء الله.')
        else ...[
          Row(children: [
            Expanded(child: FilledButton.icon(onPressed: _create, icon: const Icon(Icons.add_rounded), label: const Text('ختمة جديدة'))),
            const SizedBox(width: 10),
            Expanded(child: FilledButton.tonalIcon(onPressed: _join, icon: const Icon(Icons.login_rounded), label: const Text('انضم بكود'))),
          ]),
          const SizedBox(height: 16),
          if (_mine.isNotEmpty) const SectionTitle('ختماتي'),
          for (final k in _mine)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: SoftCard(
                onTap: () => _open(k['code'] as String),
                padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                child: Row(children: [
                  const Icon(Icons.groups_rounded, color: AppColors.turquoise),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(k['title'] as String, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                      Text('الكود: ${k['code']}${k['admin'] != null ? ' · انت المنظّم' : ''}', style: t.bodySmall),
                    ]),
                  ),
                  IconButton(
                    tooltip: 'إزالة من القائمة',
                    onPressed: () async {
                      await _MyKhatmas.remove(k['code'] as String);
                      _reload();
                    },
                    icon: const Icon(Icons.close_rounded),
                  ),
                ]),
              ),
            ),
        ],
      ]),
    );
  }
}

class GroupKhatmaScreen extends StatefulWidget {
  final String code;
  final String? adminKey;
  const GroupKhatmaScreen({super.key, required this.code, this.adminKey});
  @override
  State<GroupKhatmaScreen> createState() => _GroupKhatmaScreenState();
}

class _GroupKhatmaScreenState extends State<GroupKhatmaScreen> {
  Map<String, dynamic>? _k;
  String? _err;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final k = await Server.get('/api/khatma/${widget.code}?device=${await Server.device()}');
      if (mounted) setState(() => (_k = k, _err = null));
    } on ServerError catch (e) {
      if (mounted) setState(() => _err = e.message);
    }
  }

  Future<void> _act(String path, Map<String, dynamic> body, {String? ok}) async {
    try {
      final k = await Server.post('/api/khatma/${widget.code}/$path', {...body, 'device': await Server.device()});
      if (!mounted) return;
      setState(() => _k = k);
      if (k['completed'] == true) {
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            icon: const Icon(Icons.celebration_rounded, color: AppColors.gold, size: 40),
            title: const Text('تمت الختمة بفضل الله'),
            content: const Text('اكتملت الأجزاء الثلاثين. اللهم تقبّل منا ومنكم، وارزقنا تلاوته آناء الليل وأطراف النهار.\nبدأت ختمة جديدة تلقائيًا.'),
            actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('آمين'))],
          ),
        );
      } else if (ok != null) {
        toast(context, ok);
      }
    } on ServerError catch (e) {
      if (mounted) toast(context, e.message, error: true);
      _load();
    }
  }

  Future<void> _tap(Map<String, dynamic> p) async {
    final juz = p['juz'] as int;
    final status = p['status'] as String;
    final mine = p['mine'] == true;
    if (status == 'free') {
      final name = await askName(context);
      if (name == null) return;
      await _act('claim', {'juz': juz, 'name': name}, ok: 'حجزت الجزء ${arDigits(juz)}. ربنا ييسّر');
    } else if (mine && status == 'taken') {
      final a = await showModalBottomSheet<String>(
        context: context,
        builder: (c) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(leading: const Icon(Icons.menu_book_rounded), title: Text('افتح الجزء ${arDigits(juz)} في المصحف'), onTap: () => Navigator.pop(c, 'open')),
            ListTile(leading: const Icon(Icons.check_circle_rounded, color: AppColors.turquoise), title: const Text('خلّصت الجزء'), onTap: () => Navigator.pop(c, 'done')),
            ListTile(leading: const Icon(Icons.undo_rounded), title: const Text('إلغاء الحجز'), onTap: () => Navigator.pop(c, 'release')),
          ]),
        ),
      );
      if (!mounted) return;
      if (a == 'open') openMushaf(context, ayah: Quran.juz[juz - 1].start);
      if (a == 'done') await _act('done', {'juz': juz}, ok: 'تقبّل الله منك');
      if (a == 'release') await _act('release', {'juz': juz});
    } else if (widget.adminKey != null && status != 'free') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('الجزء ${arDigits(juz)}'),
          content: Text('محجوز باسم ${p['name']}. تحب تفضّيه علشان حد تاني ياخده؟'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('لا')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('فضّيه')),
          ],
        ),
      );
      if (ok == true) await _act('release', {'juz': juz, 'adminKey': widget.adminKey});
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final k = _k;
    return Scaffold(
      appBar: AppBar(
        title: Text(k?['title'] as String? ?? 'الختمة الجماعية'),
        actions: [
          IconButton(
            tooltip: 'شارك الكود',
            onPressed: () => Share.share(
                'انضم معايا في «${k?['title'] ?? 'ختمة جماعية'}» على تطبيق مُرتِّل 🤍\nالكود: ${widget.code}\n${Server.shareLink('k', widget.code)}'),
            icon: const Icon(Icons.share_rounded),
          ),
        ],
      ),
      body: k == null
          ? Center(child: _err != null ? EmptyView(icon: Icons.cloud_off_rounded, text: _err!) : const CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
                HeroCard(
                  padding: const EdgeInsets.all(18),
                  child: Row(children: [
                    ProgressRing(
                      value: (k['done'] as int) / 30,
                      size: 70,
                      stroke: 7,
                      center: Text('${arDigits(k['done'] as int)}/٣٠', style: t.labelLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('الختمة رقم ${arDigits(k['round'] as int)}', style: t.titleMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
                        Text('الكود: ${widget.code}', style: t.titleSmall?.copyWith(color: AppColors.goldLight, letterSpacing: 2)),
                        if ((k['rounds_done'] as int) > 0) Text('ختمتوا قبل كده ${arDigits(k['rounds_done'] as int)} مرة', style: t.bodySmall?.copyWith(color: Colors.white70)),
                      ]),
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
                Text('اضغط على جزء فاضي تحجزه، وعلى جزءك تعلّم إنك خلّصته.', style: t.bodySmall),
                const SizedBox(height: 10),
                GridView.count(
                  crossAxisCount: 5,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: .78,
                  children: [
                    for (final raw in (k['parts'] as List))
                      Builder(builder: (context) {
                        final p = Map<String, dynamic>.from(raw as Map);
                        final st = p['status'] as String;
                        final mine = p['mine'] == true;
                        final bg = switch (st) {
                          'done' => AppColors.turquoise,
                          'taken' => mine ? cs.primary : AppColors.gold.withValues(alpha: .35),
                          _ => cs.surfaceContainerHighest.withValues(alpha: .6),
                        };
                        final fg = st == 'done' || mine ? Colors.white : cs.onSurface;
                        return InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => _tap(p),
                          child: Container(
                            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
                            padding: const EdgeInsets.all(4),
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              Text(arDigits(p['juz'] as int), style: t.titleMedium?.copyWith(color: fg, fontWeight: FontWeight.w800)),
                              if (st == 'done') Icon(Icons.check_rounded, color: fg, size: 18),
                              if (st != 'free' && p['name'] != null)
                                Text(p['name'] as String, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.labelSmall?.copyWith(color: fg)),
                              if (st == 'free') Text('فاضي', style: t.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
                            ]),
                          ),
                        );
                      }),
                  ],
                ),
              ]),
            ),
    );
  }
}

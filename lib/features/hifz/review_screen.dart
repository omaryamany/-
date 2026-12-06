import 'package:flutter/material.dart';

import '../../core/arabic.dart';
import '../../core/player.dart';
import '../../core/quran.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../listen/listen_screen.dart';
import 'recite_panel.dart';
import 'record_sheet.dart';
import 'review_store.dart';

void openReview(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ReviewScreen()));

String unitTitle(ReviewUnit u) {
  final s = Quran.surah(u.surah);
  final range = u.from == u.to ? 'الآية ${arDigits(u.from)}' : 'الآيات ${arDigits(u.from)}–${arDigits(u.to)}';
  return 'سورة ${s.name} · صفحة ${arDigits(u.page)} · $range';
}

String inDays(int d) => switch (d) {
      <= 0 => 'النهارده',
      1 => 'بكرة',
      2 => 'بعد يومين',
      _ => 'بعد ${arDigits(d)} ${d <= 10 ? 'أيام' : 'يوم'}',
    };

/// «مراجعة اليوم»: الصفحات اللي ميعاد مراجعتها جه — سمّعها وقيّم نفسك والتطبيق يحدد الميعاد الجاي
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key});
  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  final _r = ReviewStore.instance;

  @override
  void initState() {
    super.initState();
    _r.load();
  }

  void _rate(ReviewUnit u, Grade g) {
    final d = _r.rate(u, g);
    toast(context, 'تمام، المراجعة الجاية للصفحة دي ${inDays(d)}');
  }

  Future<void> _recite(ReviewUnit u) async {
    final g = await showModalBottomSheet<Grade>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.viewInsetsOf(c).bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(unitTitle(u), style: Theme.of(c).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          RecitePanel(
            surah: u.surah,
            from: u.from,
            to: u.to,
            onPerfect: () => Future.delayed(const Duration(milliseconds: 900), () {
              if (c.mounted) Navigator.pop(c, Grade.good);
            }),
            onMistakes: (n) {
              if (c.mounted) Navigator.pop(c, n <= 2 ? Grade.good : Grade.hard);
            },
          ),
        ]),
      ),
    );
    if (g != null && mounted) _rate(u, g);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('مراجعة اليوم')),
      bottomNavigationBar: const MiniPlayer(),
      body: ListenableBuilder(
        listenable: _r,
        builder: (context, _) {
          final due = _r.due();
          final up = _r.upcoming();
          final all = _r.units().length;
          return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
            HeroCard(
              padding: const EdgeInsets.all(18),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('المطلوب النهارده', style: t.labelLarge?.copyWith(color: Colors.white70)),
                    Text(due.isEmpty ? 'خلصت مراجعتك' : '${arDigits(due.length)} ${due.length <= 10 ? 'صفحات' : 'صفحة'}',
                        style: t.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
                    Text('من ${arDigits(all)} صفحة محفوظة', style: t.bodyMedium?.copyWith(color: AppColors.goldLight)),
                  ]),
                ),
                Column(children: [
                  const Icon(Icons.local_fire_department_rounded, color: AppColors.goldLight, size: 30),
                  Text('${arDigits(_r.streak)} يوم', style: t.titleMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
                  Text('متتالية', style: t.labelSmall?.copyWith(color: Colors.white70)),
                ]),
              ]),
            ),
            const SizedBox(height: 14),
            if (all == 0)
              const EmptyView(icon: Icons.auto_stories_outlined, text: 'لما تعلّم آيات إنها محفوظة من شاشة الحفظ، هنعملك جدول مراجعة لكل صفحة: كل ما تثبت، الميعاد يبعد.')
            else if (due.isEmpty)
              SoftCard(
                child: Row(children: [
                  const Icon(Icons.verified_rounded, color: AppColors.turquoise, size: 34),
                  const SizedBox(width: 12),
                  Expanded(child: Text('ما شاء الله، مراجعة النهارده خلصت. ثبّتك الله.', style: t.titleSmall)),
                ]),
              )
            else
              for (final u in due) _DueCard(unit: u, onRecite: () => _recite(u), onRate: (g) => _rate(u, g), late: -_r.daysUntil(u)),
            if (up.isNotEmpty) ...[
              const SizedBox(height: 14),
              const SectionTitle('الأيام الجاية'),
              const SizedBox(height: 6),
              for (final u in up.take(12))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_rounded),
                  title: Text(unitTitle(u)),
                  trailing: Text(inDays(_r.daysUntil(u)), style: t.labelMedium),
                ),
            ],
            const SizedBox(height: 10),
            Text('الطريقة: سمّع الصفحة بصوتك أو من حفظك، وقيّم نفسك. «صعبة» ترجعلك بكرة، و«كويسة» و«سهلة» بتبعّد الميعاد. كده بتراجع اللي محتاج مراجعة بس.',
                style: t.bodySmall),
          ]);
        },
      ),
    );
  }
}

class _DueCard extends StatelessWidget {
  final ReviewUnit unit;
  final VoidCallback onRecite;
  final ValueChanged<Grade> onRate;
  final int late;
  const _DueCard({required this.unit, required this.onRecite, required this.onRate, required this.late});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final s = Quran.surah(unit.surah);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            StarNumber(unit.surah, size: 36),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('سورة ${s.name}', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                Text('صفحة ${arDigits(unit.page)} · ${unit.from == unit.to ? 'الآية ${arDigits(unit.from)}' : 'الآيات ${arDigits(unit.from)}–${arDigits(unit.to)}'}',
                    style: t.bodySmall),
              ]),
            ),
            if (late > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: AppColors.rose.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
                child: Text('متأخرة ${arDigits(late)} ${late == 1 ? 'يوم' : 'أيام'}', style: t.labelSmall?.copyWith(color: AppColors.rose)),
              ),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: FilledButton.icon(onPressed: onRecite, icon: const Icon(Icons.mic_rounded), label: const Text('سمّع'))),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'استمع للصفحة',
              onPressed: () => QuranPlayer.instance.play(s.start + unit.from - 1, to: s.start + unit.to - 1, nextSurah: false),
              icon: const Icon(Icons.headphones_rounded),
            ),
            IconButton.filledTonal(
              tooltip: 'سجّل وابعت لمحفّظك',
              onPressed: () => openRecordSheet(context, unit.surah, unit.from, unit.to),
              icon: const Icon(Icons.fiber_manual_record_rounded, color: AppColors.rose),
            ),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            Text('قيّم نفسك:', style: t.labelMedium),
            const SizedBox(width: 6),
            for (final (g, l) in const [(Grade.hard, 'صعبة'), (Grade.good, 'كويسة'), (Grade.easy, 'سهلة')])
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: ActionChip(visualDensity: VisualDensity.compact, label: Text(l), onPressed: () => onRate(g)),
              ),
          ]),
        ]),
      ),
    );
  }
}

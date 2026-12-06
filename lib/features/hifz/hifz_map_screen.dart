import 'package:flutter/material.dart';

import '../../core/arabic.dart';
import '../../core/quran.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'hifz_screen.dart';
import 'review_store.dart';

void openHifzMap(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HifzMapScreen()));

/// خريطة الحفظ: كل سور القرآن، ولون كل سورة على قد المحفوظ منها، والأحمر للمتأخر في المراجعة
class HifzMapScreen extends StatefulWidget {
  const HifzMapScreen({super.key});
  @override
  State<HifzMapScreen> createState() => _HifzMapScreenState();
}

class _HifzMapScreenState extends State<HifzMapScreen> {
  final _h = HifzStore.instance;
  final _r = ReviewStore.instance;

  @override
  void initState() {
    super.initState();
    _r.load();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('خريطة الحفظ')),
      body: ListenableBuilder(
        listenable: Listenable.merge([_h, _r]),
        builder: (context, _) {
          final total = _h.totalAyat;
          final pages = _r.units().map((u) => u.page).toSet().length;
          return CustomScrollView(slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Row(children: [
                  for (final (v, l) in [
                    (arDigits(total), 'آية'),
                    (arDigits(pages), 'صفحة'),
                    (arDigits(_h.completeSurahs), 'سورة كاملة'),
                    ('${arDigits((pages / 20).toStringAsFixed(1)).replaceAll('.', '٫')}', 'جزء تقريبًا'),
                  ])
                    Expanded(
                      child: SoftCard(
                        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                        child: Column(children: [
                          Text(v, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: cs.primary)),
                          Text(l, style: t.labelSmall, textAlign: TextAlign.center),
                        ]),
                      ),
                    ),
                ]),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 6),
                child: Wrap(spacing: 14, runSpacing: 4, children: [
                  _legend(cs.primary.withValues(alpha: .15), 'لسه'),
                  _legend(cs.primary.withValues(alpha: .55), 'جزء منها'),
                  _legend(cs.primary, 'كاملة'),
                  _legend(AppColors.rose, 'مراجعة متأخرة', border: true),
                ]),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 86, mainAxisSpacing: 6, crossAxisSpacing: 6, childAspectRatio: .9),
                itemCount: 114,
                itemBuilder: (context, i) {
                  final n = i + 1;
                  final s = Quran.surah(n);
                  final f = _h.countOf(n) / s.ayahCount;
                  final late = _r.overdueIn(n) > 0;
                  final full = f >= 1;
                  final bg = f == 0 ? cs.primary.withValues(alpha: .08) : cs.primary.withValues(alpha: .25 + .75 * f);
                  final fg = f > .55 ? Colors.white : cs.onSurface;
                  return InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => HifzScreen(initialSurah: n))),
                    child: Container(
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(12),
                        border: late ? Border.all(color: AppColors.rose, width: 2.5) : null,
                      ),
                      padding: const EdgeInsets.all(4),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text(arDigits(n), style: t.labelSmall?.copyWith(color: fg.withValues(alpha: .8))),
                        Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.labelMedium?.copyWith(color: fg, fontWeight: FontWeight.w700)),
                        if (f > 0 && !full) Text('${arDigits((f * 100).round())}٪', style: t.labelSmall?.copyWith(color: fg)),
                        if (full) Icon(Icons.check_rounded, size: 16, color: fg),
                      ]),
                    ),
                  );
                },
              ),
            ),
          ]);
        },
      ),
    );
  }

  Widget _legend(Color c, String l, {bool border = false}) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(color: border ? Colors.transparent : c, borderRadius: BorderRadius.circular(4), border: border ? Border.all(color: c, width: 2) : null),
        ),
        const SizedBox(width: 4),
        Text(l, style: Theme.of(context).textTheme.labelSmall),
      ]);
}

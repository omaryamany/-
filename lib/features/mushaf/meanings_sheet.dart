import 'package:flutter/material.dart';

import '../../core/arabic.dart';
import '../../core/meanings.dart';
import '../../core/quran.dart';
import 'tafsir_sheet.dart';

/// معاني كلمات الآية (غريب القرآن) مع التنقّل بين الآيات
void showMeanings(BuildContext context, int ayah) {
  showModalBottomSheet(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => _MeaningsSheet(ayah: ayah));
}

class _MeaningsSheet extends StatefulWidget {
  final int ayah;
  const _MeaningsSheet({required this.ayah});
  @override
  State<_MeaningsSheet> createState() => _MeaningsSheetState();
}

class _MeaningsSheetState extends State<_MeaningsSheet> {
  late int _g = widget.ayah;

  Future<(String, List<WordMeaning>)> _load(int g) async => (await Quran.ayahText(g), await Meanings.of(g));

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .7,
      minChildSize: .4,
      maxChildSize: .95,
      builder: (context, sc) => FutureBuilder<(String, List<WordMeaning>)>(
        key: ValueKey(_g),
        future: _load(_g),
        builder: (context, snap) {
          final data = snap.data;
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
              child: Row(children: [
                IconButton(tooltip: 'الآية السابقة', onPressed: _g > 1 ? () => setState(() => _g--) : null, icon: const Icon(Icons.chevron_right_rounded)),
                Expanded(
                  child: Column(children: [
                    Text('معاني الكلمات', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    Text(Quran.formatAyah(_g), style: t.bodySmall),
                  ]),
                ),
                IconButton(tooltip: 'الآية التالية', onPressed: _g < 6236 ? () => setState(() => _g++) : null, icon: const Icon(Icons.chevron_left_rounded)),
              ]),
            ),
            const Divider(height: 1),
            Expanded(
              child: data == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(controller: sc, padding: const EdgeInsets.fromLTRB(18, 14, 18, 28), children: [
                      Text('${data.$1} ﴿${arDigits(Quran.fromGlobal(_g).ayah)}﴾',
                          textAlign: TextAlign.center,
                          textDirection: TextDirection.rtl,
                          style: const TextStyle(fontFamily: 'AmiriQuran', fontSize: 24, height: 2.0)),
                      const SizedBox(height: 14),
                      if (data.$2.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: .5), borderRadius: BorderRadius.circular(16)),
                          child: Column(children: [
                            Text('مفيش كلمات غريبة في الآية دي، ومعناها واضح.', textAlign: TextAlign.center, style: t.bodyMedium),
                            const SizedBox(height: 8),
                            FilledButton.tonalIcon(
                              onPressed: () => showTafsir(context, _g),
                              icon: const Icon(Icons.menu_book_outlined),
                              label: const Text('اقرأ التفسير'),
                            ),
                          ]),
                        )
                      else
                        for (final w in data.$2)
                          Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerHighest.withValues(alpha: .45),
                              borderRadius: BorderRadius.circular(16),
                              border: BorderDirectional(start: BorderSide(color: cs.primary, width: 4)),
                            ),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(w.word, textDirection: TextDirection.rtl, style: TextStyle(fontFamily: 'AmiriQuran', fontSize: 22, height: 1.9, color: cs.primary)),
                              Text(w.meaning, style: t.bodyLarge?.copyWith(height: 1.7)),
                            ]),
                          ),
                      if (data.$2.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          'المصدر: ${{for (final w in data.$2) Meanings.books[w.book]}.join('، ')}.\nالبيانات من «الموسوعة القرآنية» quranpedia.net',
                          style: t.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ]),
            ),
          ]);
        },
      ),
    );
  }
}

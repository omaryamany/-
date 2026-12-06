import 'package:flutter/material.dart';

import '../../core/arabic.dart';
import '../../core/mushaf_pack.dart';
import '../../core/quran.dart';
import '../../core/store.dart';
import '../../core/theme.dart';
import '../listen/listen_screen.dart';

/// إعدادات القراءة من جوه المصحف: لون الصفحة، حجم الخط، الشاشة، وضع الحفظ، التكرار، والقارئ
void showMushafSettings(
  BuildContext context, {
  required bool hifz,
  required ValueChanged<bool> onHifz,
  required int repeat,
  required ValueChanged<int> onRepeat,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (c) => _Sheet(hifz: hifz, onHifz: onHifz, repeat: repeat, onRepeat: onRepeat),
  );
}

class _Sheet extends StatefulWidget {
  final bool hifz;
  final ValueChanged<bool> onHifz;
  final int repeat;
  final ValueChanged<int> onRepeat;
  const _Sheet({required this.hifz, required this.onHifz, required this.repeat, required this.onRepeat});
  @override
  State<_Sheet> createState() => _SheetState();
}

class _SheetState extends State<_Sheet> {
  final store = AppStore.instance;
  late bool _hifz = widget.hifz;
  late int _repeat = widget.repeat;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('إعدادات القراءة', style: t.titleLarge),
          const SizedBox(height: 16),
          Text('لون الصفحة', style: t.titleSmall),
          const SizedBox(height: 8),
          const MushafThemePicker(),
          const SizedBox(height: 18),
          const MushafDownloadTile(),
          const SizedBox(height: 18),
          Text('حجم الخط', style: t.titleSmall),
          Row(children: [
            const Text('أ', style: TextStyle(fontSize: 14)),
            Expanded(child: Slider(value: store.fontScale, min: 1, max: 1.6, divisions: 6, onChanged: store.setScale)),
            const Text('أ', style: TextStyle(fontSize: 26)),
          ]),
          Text(store.fontScale > 1 ? 'يُعرض النص متصلًا بخط أكبر لسهولة القراءة.' : 'الحجم الأصلي: الصفحة كاملة برسم مصحف المدينة كما في المطبوع.',
              style: t.bodySmall),
          const Divider(height: 28),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('إبقاء الشاشة مضاءة أثناء القراءة'),
            value: store.keepAwake,
            onChanged: store.setKeepAwake,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('وضع الحفظ (إخفاء الآيات)'),
            subtitle: const Text('اختبر حفظك: تظهر الآية عند الضغط عليها'),
            value: _hifz,
            onChanged: (v) {
              setState(() => _hifz = v);
              widget.onHifz(v);
            },
          ),
          const SizedBox(height: 8),
          Text('تكرار كل آية في التلاوة', style: t.titleSmall),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final n in [1, 3, 5, 10])
              ChoiceChip(
                selected: _repeat == n,
                label: Text(n == 1 ? 'مرة واحدة' : '${arDigits(n)} مرات'),
                onSelected: (_) {
                  setState(() => _repeat = n);
                  widget.onRepeat(n);
                },
              ),
          ]),
          const SizedBox(height: 18),
          Text('القارئ', style: t.titleSmall),
          const SizedBox(height: 8),
          const ReciterPicker(),
        ]),
      ),
    );
  }
}

/// اختيار لون صفحة المصحف
class MushafThemePicker extends StatelessWidget {
  const MushafThemePicker({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final List<(String, String, MushafPalette?)> options = [
      ('auto', 'تلقائي', null),
      ('paper', 'ورقي', MushafPalette.light),
      ('sepia', 'دافئ', MushafPalette.sepia),
      ('night', 'ليلي', MushafPalette.night),
    ];
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => Row(children: [
        for (final (key, label, pal) in options)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => store.setMushafTheme(key),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: pal?.paper,
                    gradient: pal == null ? const LinearGradient(colors: [Color(0xFFFCF8EE), Color(0xFF101916)], stops: [.5, .5]) : null,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: store.mushafTheme == key ? AppColors.gold : Colors.black12, width: store.mushafTheme == key ? 3 : 1),
                  ),
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: pal?.ink ?? AppColors.gold,
                      fontWeight: FontWeight.w700,
                      shadows: pal == null ? const [Shadow(color: Colors.black54, blurRadius: 3)] : null,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// اختيار القارئ (بيفتح قائمة كل القرّاء)
class ReciterPicker extends StatelessWidget {
  const ReciterPicker({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => Card(
        child: ListTile(
          leading: const Icon(Icons.record_voice_over_rounded, color: AppColors.gold),
          title: Text(Quran.reciter(store.reciter).name),
          subtitle: Text('${arDigits(Quran.reciters.length)} قارئًا متاحًا'),
          trailing: const Icon(Icons.chevron_left_rounded),
          onTap: () => showReciterSheet(context),
        ),
      ),
    );
  }
}


/// تنزيل المصحف كامل للقراءة من غير نت (خطوط الصفحات ~٥٥ ميجا)
class MushafDownloadTile extends StatefulWidget {
  const MushafDownloadTile({super.key});
  @override
  State<MushafDownloadTile> createState() => _MushafDownloadTileState();
}

class _MushafDownloadTileState extends State<MushafDownloadTile> {
  @override
  void initState() {
    super.initState();
    MushafFonts.count();
  }

  Future<void> _start() async {
    final ok = await MushafFonts.downloadAll();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok ? 'تم تنزيل المصحف كامل، وبقى يشتغل من غير نت' : 'التنزيل وقف قبل ما يكمل. اتأكد من النت وجرّب تاني، هيكمل من مكان ما وقف'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return ValueListenableBuilder<double?>(
      valueListenable: MushafFonts.progress,
      builder: (context, prog, _) => ValueListenableBuilder<int>(
        valueListenable: MushafFonts.ready,
        builder: (context, ready, _) {
          final full = ready >= 604;
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: .5), borderRadius: BorderRadius.circular(16)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(full ? Icons.offline_pin_rounded : Icons.download_for_offline_outlined, color: cs.primary),
                const SizedBox(width: 8),
                Expanded(child: Text(full ? 'المصحف كامل على جهازك' : 'المصحف بدون إنترنت', style: t.titleSmall)),
              ]),
              const SizedBox(height: 4),
              Text(
                full
                    ? 'كل الـ٦٠٤ صفحة متحمّلة، والمصحف يشتغل من غير نت.'
                    : 'الصفحات بتتحمّل وانت بتقرأ. نزّل المصحف كامل (حوالي ٥٥ ميجا) علشان يشتغل من غير نت. جاهز دلوقتي: ${arDigits(ready)} من ٦٠٤ صفحة.',
                style: t.bodySmall,
              ),
              if (!full) ...[
                const SizedBox(height: 10),
                if (prog != null) ...[
                  LinearProgressIndicator(value: prog, borderRadius: BorderRadius.circular(8)),
                  const SizedBox(height: 6),
                  Row(children: [
                    Expanded(child: Text('بيتحمّل… ${arDigits((prog * 100).round())}٪', style: t.bodySmall)),
                    TextButton(onPressed: MushafFonts.cancel, child: const Text('إيقاف')),
                  ]),
                ] else
                  FilledButton.tonalIcon(onPressed: _start, icon: const Icon(Icons.download_rounded), label: const Text('تنزيل المصحف كامل')),
              ],
            ]),
          );
        },
      ),
    );
  }
}

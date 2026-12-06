import 'package:flutter/material.dart';

import '../../core/quran.dart';
import '../../core/store.dart';
import 'share_ayah.dart';

/// باقي أدوات الآية: ملاحظة، تظليل، صورة، نسخ
void showAyahMore(BuildContext context, int g, {required VoidCallback onCopy}) {
  final store = AppStore.instance;
  showModalBottomSheet(
    context: context,
    builder: (c) => ListenableBuilder(
      listenable: store,
      builder: (c, _) {
        final t = Theme.of(c).textTheme;
        final cur = store.marks[g];
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(Quran.formatAyah(g), style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              Text('تظليل الآية', style: t.titleSmall),
              const SizedBox(height: 8),
              Row(children: [
                for (var i = 0; i < AppStore.markColors.length; i++)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 10),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => store.setMark(g, cur == i ? null : i),
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: AppStore.markColors[i],
                          shape: BoxShape.circle,
                          border: Border.all(color: cur == i ? Theme.of(c).colorScheme.onSurface : Colors.transparent, width: 3),
                        ),
                        child: cur == i ? const Icon(Icons.check_rounded, color: Colors.black87) : null,
                      ),
                    ),
                  ),
                if (cur != null) TextButton(onPressed: () => store.setMark(g, null), child: const Text('إزالة')),
              ]),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.sticky_note_2_outlined),
                title: Text(store.notes[g] == null ? 'إضافة ملاحظة' : 'تعديل الملاحظة'),
                subtitle: store.notes[g] == null ? null : Text(store.notes[g]!, maxLines: 2, overflow: TextOverflow.ellipsis),
                onTap: () => editNote(c, g),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.image_outlined),
                title: const Text('مشاركة صورة الآية'),
                onTap: () {
                  Navigator.pop(c);
                  openShareAyah(context, g);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.copy_rounded),
                title: const Text('نسخ نص الآية'),
                onTap: () {
                  Navigator.pop(c);
                  onCopy();
                },
              ),
            ]),
          ),
        );
      },
    ),
  );
}

/// كتابة أو تعديل ملاحظة على الآية
Future<void> editNote(BuildContext context, int g) async {
  final store = AppStore.instance;
  final ctl = TextEditingController(text: store.notes[g] ?? '');
  final res = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('ملاحظة على ${Quran.formatAyah(g)}'),
      content: TextField(
        controller: ctl,
        autofocus: true,
        minLines: 3,
        maxLines: 8,
        decoration: const InputDecoration(hintText: 'اكتب تدبّرك أو فائدة أو تذكير…'),
      ),
      actions: [
        if (store.notes[g] != null) TextButton(onPressed: () => Navigator.pop(c, ''), child: const Text('حذف')),
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(c, ctl.text), child: const Text('حفظ')),
      ],
    ),
  );
  if (res != null) await store.setNote(g, res);
}

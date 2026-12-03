import 'package:flutter_test/flutter_test.dart';
import 'package:murattil/core/recite_match.dart';

List<ExpectedWord> _ex(String t) => [
      for (final w in t.split(' '))
        if (normalizeWord(w).isNotEmpty) ExpectedWord(w, normalizeWord(w), 1)
    ];

void main() {
  final ikhlas = _ex('قُلْ هُوَ اللَّهُ أَحَدٌ اللَّهُ الصَّمَدُ لَمْ يَلِدْ وَلَمْ يُولَدْ وَلَمْ يَكُنْ لَهُ كُفُوًا أَحَدٌ');

  test('تلاوة صحيحة كاملة', () {
    final r = matchRecitation(ikhlas, normalizeWords('قل هو الله أحد الله الصمد لم يلد ولم يولد ولم يكن له كفوا أحد'));
    expect(r.complete, isTrue);
  });

  test('تلاوة ناقصة لسه بتكمل: مفيش غلط', () {
    final r = matchRecitation(ikhlas, normalizeWords('قل هو الله احد'));
    expect(r.firstError, isNull);
    expect(r.reached, 4);
    expect(r.complete, isFalse);
  });

  test('كلمة غلط', () {
    final r = matchRecitation(ikhlas, normalizeWords('قل هو الله واحد الله الصمد'));
    expect(r.firstError, 3);
    expect(r.states[3], WordState.wrong);
  });

  test('كلمات ناقصة في النص', () {
    final r = matchRecitation(ikhlas, normalizeWords('قل هو الله احد الله الصمد ولم يكن له كفوا احد'));
    expect(r.firstError, 6);
    expect(r.states[6], WordState.missing);
  });

  test('التشكيل والهمزات مش بتفرق', () {
    expect(normalizeWord('أَحَدٌ'), normalizeWord('احد'));
    expect(normalizeWord('الصَّلَاةَ'), normalizeWord('الصلاه'));
  });
}

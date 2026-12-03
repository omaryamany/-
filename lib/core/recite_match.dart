import 'dart:math' as math;

/// مقارنة تلاوة المستخدم (نص من التعرف على الكلام) بنص الآيات، كلمة بكلمة.
/// بيتجاهل التشكيل واختلافات الإملاء البسيطة (الهمزات، التاء المربوطة، الألف المقصورة).

enum WordState { pending, ok, wrong, missing }

class ExpectedWord {
  final String text; // الكلمة زي ما هي في المصحف (بالتشكيل)
  final String norm;
  final int ayah; // رقم الآية في السورة
  const ExpectedWord(this.text, this.norm, this.ayah);
}

class MatchResult {
  final List<WordState> states;

  /// الكلمة اللي المستخدم قالها مكان الكلمة الغلط (لو فيه)
  final List<String?> heard;

  /// عدد الكلمات اللي اتقرت لحد دلوقتي (الباقي لسه)
  final int reached;
  const MatchResult(this.states, this.heard, this.reached);

  int? get firstError {
    for (var i = 0; i < reached && i < states.length; i++) {
      if (states[i] == WordState.wrong || states[i] == WordState.missing) return i;
    }
    return null;
  }

  bool get complete => reached >= states.length && firstError == null;
}

final _marks = RegExp('[ؐ-ًؚ-ٰٟۖ-ۭـ]');
final _nonLetters = RegExp('[^ء-ي]');

String normalizeWord(String w) {
  var s = w.replaceAll(_marks, '');
  s = s
      .replaceAll(RegExp('[أإآٱ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAll('ؤ', 'و')
      .replaceAll('ئ', 'ي')
      .replaceAll('ء', '');
  s = s.replaceAll(_nonLetters, '');
  return s;
}

List<String> normalizeWords(String text) =>
    text.split(RegExp(r'\s+')).map(normalizeWord).where((w) => w.isNotEmpty).toList();

int _lev(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0);
    cur[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final c = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      cur[j] = math.min(math.min(cur[j - 1] + 1, prev[j] + 1), prev[j - 1] + c);
    }
    prev = cur;
  }
  return prev[b.length];
}

/// الكلمتين متطابقتين؟ الكلمات القصيرة لازم تكون زي بعض بالظبط، والطويلة يُسمح فيها بفرق بسيط
/// (التعرف على الكلام ساعات بيكتب الكلمة بإملاء مختلف شوية)
bool sameWord(String a, String b) {
  if (a == b) return true;
  // الكلمات لحد ٥ حروف لازم تتطابق (يلد ≠ يولد، أحد ≠ واحد)، والأطول يُسمح فيها بحرف أو اتنين
  final n = math.max(a.length, b.length);
  if (n <= 5) return false;
  final d = _lev(a, b);
  return n <= 8 ? d <= 1 : d <= 2;
}

/// محاذاة كلمات المستخدم مع الكلمات المتوقعة (والباقي في الآخر مش محسوب غلط — لسه ماقراهوش)
MatchResult matchRecitation(List<ExpectedWord> expected, List<String> heard) {
  final n = heard.length, m = expected.length;
  final states = List<WordState>.filled(m, WordState.pending);
  final got = List<String?>.filled(m, null);
  if (n == 0 || m == 0) return MatchResult(states, got, 0);

  // D[i][j]: أقل تكلفة لمحاذاة أول i كلمة مسموعة مع أول j كلمة متوقعة
  const inf = 1 << 28;
  final d = List.generate(n + 1, (_) => List<int>.filled(m + 1, inf));
  final bt = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0)); // 1 = قطري، 2 = كلمة زيادة، 3 = كلمة ناقصة
  d[0][0] = 0;
  for (var j = 1; j <= m; j++) {
    d[0][j] = j;
    bt[0][j] = 3;
  }
  for (var i = 1; i <= n; i++) {
    d[i][0] = i;
    bt[i][0] = 2;
    for (var j = 1; j <= m; j++) {
      final eq = sameWord(heard[i - 1], expected[j - 1].norm);
      final diag = d[i - 1][j - 1] + (eq ? 0 : 1);
      final ins = d[i - 1][j] + 1; // المستخدم قال كلمة زيادة
      final del = d[i][j - 1] + 1; // المستخدم نسي كلمة
      var best = diag, how = 1;
      if (ins < best) {
        best = ins;
        how = 2;
      }
      if (del < best) {
        best = del;
        how = 3;
      }
      d[i][j] = best;
      bt[i][j] = how;
    }
  }
  // أفضل نقطة نهاية: لحد فين المستخدم وصل في الآيات
  var endJ = 0, bestCost = inf;
  for (var j = 0; j <= m; j++) {
    // تفضيل الوصول لأبعد نقطة بنفس التكلفة
    if (d[n][j] <= bestCost) {
      bestCost = d[n][j];
      endJ = j;
    }
  }
  var i = n, j = endJ;
  while (i > 0 || j > 0) {
    final how = (i > 0 && j > 0) ? bt[i][j] : (i > 0 ? 2 : 3);
    if (how == 1) {
      final eq = sameWord(heard[i - 1], expected[j - 1].norm);
      states[j - 1] = eq ? WordState.ok : WordState.wrong;
      if (!eq) got[j - 1] = heard[i - 1];
      i--;
      j--;
    } else if (how == 2) {
      i--;
    } else {
      states[j - 1] = WordState.missing;
      j--;
    }
  }
  return MatchResult(states, got, endJ);
}

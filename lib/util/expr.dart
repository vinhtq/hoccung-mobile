import 'dart:math' as math;

/// A small, safe parser for f(x) expressions from the tutor's `visual` blocks (no eval). Port of
/// hoccung-frontend/src/lib/expr.ts: + - * / ^ (or **), parentheses, implicit multiplication
/// (2x, 3(x+1), x sin(x)), functions sin cos tan asin acos atan sqrt abs ln log exp, pi and e.
typedef Fn = double Function(double x);

final Map<String, double Function(double)> _funcs = {
  'sin': math.sin,
  'cos': math.cos,
  'tan': math.tan,
  'asin': math.asin,
  'acos': math.acos,
  'atan': math.atan,
  'sqrt': math.sqrt,
  'abs': (v) => v.abs(),
  'ln': math.log,
  'log': (v) => math.log(v) / math.ln10,
  'exp': math.exp,
};

class _Tok {
  _Tok(this.t, this.v, [this.n = 0]);
  final String t; // num | id | op
  final String v;
  final double n;
}

List<_Tok> _tokenize(String src) {
  final out = <_Tok>[];
  final s = src.replaceAll('**', '^').replaceAll(RegExp(r'\s+'), '');
  final names = [..._funcs.keys, 'pi']..sort((a, b) => b.length - a.length);
  var i = 0;
  while (i < s.length) {
    final c = s[i];
    if (RegExp(r'[0-9.]').hasMatch(c)) {
      var j = i;
      while (j < s.length && RegExp(r'[0-9.]').hasMatch(s[j])) {
        j++;
      }
      out.add(_Tok('num', '', double.parse(s.substring(i, j))));
      i = j;
    } else if (RegExp(r'[a-zA-Z]').hasMatch(c)) {
      var j = i;
      while (j < s.length && RegExp(r'[a-zA-Z]').hasMatch(s[j])) {
        j++;
      }
      final word = s.substring(i, j).toLowerCase();
      var k = 0;
      while (k < word.length) {
        final name = names.where((n) => word.startsWith(n, k)).firstOrNull;
        if (name != null) {
          out.add(_Tok('id', name));
          k += name.length;
        } else {
          out.add(_Tok('id', word[k]));
          k += 1;
        }
      }
      i = j;
    } else if ('+-*/^(),'.contains(c)) {
      out.add(_Tok('op', c));
      i++;
    } else {
      throw FormatException('ký tự không hỗ trợ: $c');
    }
  }
  return out;
}

Fn compileExpr(String src) {
  if (src.length > 200) throw const FormatException('biểu thức quá dài');
  final toks = _tokenize(src);
  var p = 0;
  _Tok? peek() => p < toks.length ? toks[p] : null;
  bool isOp(String v) => peek()?.t == 'op' && peek()!.v == v;
  bool startsFactor() {
    final t = peek();
    return t != null && (t.t == 'num' || t.t == 'id' || (t.t == 'op' && t.v == '('));
  }

  late Fn Function() expr;
  late Fn Function() unary;
  late Fn Function() power;

  Fn atom() {
    if (p >= toks.length) throw const FormatException('biểu thức thiếu');
    final t = toks[p++];
    if (t.t == 'num') return (_) => t.n;
    if (t.t == 'op' && t.v == '(') {
      final inner = expr();
      if (!isOp(')')) throw const FormatException('thiếu dấu )');
      p++;
      return inner;
    }
    if (t.t == 'id') {
      if (t.v == 'x') return (x) => x;
      if (t.v == 'pi') return (_) => math.pi;
      if (t.v == 'e') return (_) => math.e;
      final f = _funcs[t.v];
      if (f != null) {
        final arg = isOp('(') ? atom() : power();
        return (x) => f(arg(x));
      }
    }
    throw FormatException('không hiểu: ${t.v}');
  }

  power = () {
    final base = atom();
    if (isOp('^')) {
      p++;
      final ex = unary();
      return (x) => math.pow(base(x), ex(x)).toDouble();
    }
    return base;
  };

  unary = () {
    if (isOp('-')) {
      p++;
      final a = unary();
      return (x) => -a(x);
    }
    if (isOp('+')) {
      p++;
      return unary();
    }
    return power();
  };

  Fn term() {
    var left = unary();
    for (;;) {
      if (isOp('*') || isOp('/')) {
        final op = toks[p++].v;
        final a = left;
        final b = unary();
        left = op == '*' ? (x) => a(x) * b(x) : (x) => a(x) / b(x);
      } else if (startsFactor()) {
        final a = left;
        final b = power();
        left = (x) => a(x) * b(x); // implicit multiplication
      } else {
        return left;
      }
    }
  }

  expr = () {
    var left = term();
    while (isOp('+') || isOp('-')) {
      final op = toks[p++].v;
      final a = left;
      final b = term();
      left = op == '+' ? (x) => a(x) + b(x) : (x) => a(x) - b(x);
    }
    return left;
  };

  final fn = expr();
  if (p != toks.length) throw const FormatException('biểu thức không hợp lệ');
  return fn;
}

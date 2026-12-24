import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/client.dart';
import '../api/models.dart';
import '../state/rewards.dart';
import '../state/session.dart';
import '../theme.dart';
import 'common.dart';
import 'geometry.dart';
import 'ink_pad.dart';
import 'math_keyboard.dart';
import 'mascot.dart';
import 'rich_text.dart';

const _maxTries = 3;

const _kindLabel = {
  'number': 'Tính',
  'expression': 'Biến đổi biểu thức',
  'set': 'Giải phương trình',
  'pair': 'Giải hệ',
  'inequality': 'Bất phương trình',
  'choice': 'Chọn đáp án',
  'quantity': 'Tính đại lượng',
  'text': 'Điền từ',
};

class _Shown {
  _Shown(this.correct, this.feedback, this.errorStep, this.answer, this.steps);
  final bool correct;
  final String feedback;
  final int? errorStep;
  final String answer;
  final List<String> steps;
}

/// One question, following Penpot "Làm bài · Biểu thức toán" and "Kết quả · Sai ở bước nào":
/// the answer view (prompt, working steps, answer, maths keyboard) and, after "Nộp", the result
/// view (the working with the first wrong step marked, the answer when it may be shown, and how
/// the skill was recorded). The answer shows after 3 wrong tries.
class ExercisePlayer extends ConsumerStatefulWidget {
  const ExercisePlayer({super.key, required this.item, this.onAnswered, this.onNext, this.homeworkId});

  final Item item;

  /// Set when the item is answered as part of a homework set.
  final String? homeworkId;
  final void Function(AttemptResult)? onAnswered;
  final VoidCallback? onNext;

  @override
  ConsumerState<ExercisePlayer> createState() => _ExercisePlayerState();
}

class _ExercisePlayerState extends ConsumerState<ExercisePlayer> {
  final _answer = TextEditingController();
  final _answerFocus = FocusNode();
  final _steps = <(TextEditingController, FocusNode)>[];
  TextEditingController? _target;
  _Shown? _shown;
  bool _result = false;
  Mastery? _mastery;
  int _tries = 0;
  bool _done = false;
  Solution? _solution;
  (Tone, String)? _notice;
  bool _busy = false;
  bool _reported = false;
  final _started = Stopwatch()..start();

  // Writing with a pen: the pad replaces the keys, and what the AI read is shown for checking.
  bool _pen = false;
  bool _abc = false; // the system's letter keyboard instead of the maths keys
  final _ink = InkController();
  bool _reading = false;
  (String, String)? _read; // (where it went, TeX or text of what was read)

  Item get item => widget.item;

  /// Answers that are words (Ngữ văn / Tiếng Việt, Tiếng Anh, a written answer), not maths.
  bool get _words =>
      item.subject == Subject.literature || item.subject == Subject.english || item.kind == 'text';
  bool get _isChoice => item.kind == 'choice';
  bool get _isText => item.kind == 'text';

  @override
  void initState() {
    super.initState();
    final st = item.state;
    _tries = st?.tries ?? 0;
    _done = st?.done ?? false;
    _solution = item.solution;
    if (st != null && st.tries > 0 && st.lastFeedback != null) {
      _shown = _Shown(st.solved, st.lastFeedback!, null, st.lastAnswer ?? '', const []);
      _result = st.done;
    }
    _target = _answer;
    _answerFocus.addListener(() {
      if (_answerFocus.hasFocus) {
        _target = _answer;
        if (_pen) setState(() {});
        _caretToEnd(_answer);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_result && !_isChoice) _answerFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _ink.dispose();
    _answer.dispose();
    _answerFocus.dispose();
    for (final (c, f) in _steps) {
      c.dispose();
      f.dispose();
    }
    super.dispose();
  }

  /// Web and desktop select the whole text on focus; the on-screen keys should
  /// type after it instead (as on a tablet).
  void _caretToEnd(TextEditingController c) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final s = c.selection;
      if (c.text.isNotEmpty && s.start == 0 && s.end == c.text.length) {
        c.selection = TextSelection.collapsed(offset: c.text.length);
      }
    });
  }

  void _addStep() {
    final c = TextEditingController();
    final f = FocusNode();
    f.addListener(() {
      if (f.hasFocus) {
        _target = c;
        if (_pen && mounted) setState(() {});
        _caretToEnd(c);
      }
    });
    setState(() => _steps.add((c, f)));
    WidgetsBinding.instance.addPostFrameCallback((_) => f.requestFocus());
  }

  void _removeStep(int i) {
    final (c, f) = _steps.removeAt(i);
    if (_target == c) _target = _answer;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      c.dispose();
      f.dispose();
    });
  }

  String _targetName(TextEditingController? c) {
    final i = _steps.indexWhere((s) => s.$1 == c);
    return i >= 0 ? 'Bước ${i + 1}' : 'Đáp án';
  }

  Future<void> _readInk() async {
    if (_reading || _ink.isEmpty) return;
    final target = _target ?? _answer;
    final isStep = target != _answer;
    setState(() {
      _reading = true;
      _notice = null;
      _read = null;
    });
    try {
      final png = await _ink.toPng();
      if (png == null) return;
      final r = await ref.read(apiProvider).readInk(item.id, png, step: isStep);
      if (!mounted) return;
      if (r.unreadable) {
        setState(() => _notice = (Tone.warn, 'Mình chưa đọc được. Bạn viết to, rõ hơn rồi thử lại nhé.'));
        return;
      }
      target.value = TextEditingValue(
        text: r.text,
        selection: TextSelection.collapsed(offset: r.text.length),
      );
      _ink.clear();
      setState(() => _read = (_targetName(target), r.tex.isNotEmpty ? r.tex : r.text));
    } catch (e) {
      if (mounted) setState(() => _notice = (Tone.bad, errorText(e)));
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  void _onKey(MKey k) {
    final c = _target ?? _answer;
    setState(() => applyKey(c, k));
  }

  Future<void> _submit([String? value]) async {
    final v = (value ?? _answer.text).trim();
    if (v.isEmpty || _busy || _done) return;
    setState(() {
      _busy = true;
      _notice = null;
      _read = null;
    });
    final elapsed = _started.elapsedMilliseconds;
    _started.reset();
    final steps = _steps.map((s) => s.$1.text.trim()).where((s) => s.isNotEmpty).toList();
    try {
      final r = await ref
          .read(apiProvider)
          .answer(item.id, v, steps, elapsed.clamp(0, 3600000), homeworkId: widget.homeworkId);
      if (!mounted) return;
      if (r.invalid) {
        setState(() => _notice = (Tone.warn, r.feedback));
        return;
      }
      final display = _isChoice ? (item.choices?[int.tryParse(v) ?? -1] ?? v) : v;
      setState(() {
        _shown = _Shown(r.correct, r.feedback, r.errorStep, display, steps);
        _mastery = r.mastery;
        _tries = r.tries;
        _done = r.done;
        _solution = r.solution ?? _solution;
        _result = true;
        if (r.challengeDone != null) {
          _notice = (
            Tone.warn,
            '🏆 Bạn đã hoàn thành thử thách của bố mẹ! Phần thưởng: ${r.challengeDone}. '
                'Bố mẹ đã nhận được thông báo.',
          );
        } else if (r.reward?.goalDone != null) {
          _notice = (
            Tone.warn,
            '🎉 Bạn đã đủ ${r.reward!.goalTarget} ⭐ cho mục tiêu “${r.reward!.goalDone}”! '
                'Bố mẹ đã nhận được thông báo.',
          );
        } else if (r.mistakeFixed != null) {
          _notice = (Tone.warn, '📒 Đã sửa xong lỗi sai “${r.mistakeFixed}” trong sổ tay! +⭐');
        } else if (r.mistakeStreak != null && r.correct) {
          _notice = (
            Tone.warn,
            '📒 Sổ tay lỗi sai: đúng ${r.mistakeStreak}/${r.mistakeNeed} lần liên tiếp, '
                'thêm một lần nữa là xoá được lỗi này!',
          );
        }
      });
      Rewards.show(r.reward);
      widget.onAnswered?.call(r);
    } catch (e) {
      if (mounted) setState(() => _notice = (Tone.bad, errorText(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _ask() async {
    setState(() => _busy = true);
    try {
      final conv = await ref.read(apiProvider).askTutor(item.id);
      if (mounted) context.go('/hoc?c=${conv.id}');
    } catch (e) {
      if (mounted) {
        setState(() {
          _notice = (Tone.bad, errorText(e));
          _busy = false;
        });
      }
    }
  }

  Future<void> _report() async {
    try {
      await ref.read(apiProvider).reportItem(item.id);
      setState(() {
        _reported = true;
        _done = true;
      });
    } catch (e) {
      setState(() => _notice = (Tone.bad, errorText(e)));
    }
  }

  List<Widget> get _actions => [
    SoftButton(label: 'Hỏi Học cùng', icon: Icons.help_outline, onPressed: _busy ? null : _ask),
    if (!_reported)
      TextButton.icon(
        onPressed: _report,
        icon: const Icon(Icons.flag_outlined, size: 18, color: C.sub),
        label: const Text('Câu này sai đề', style: TextStyle(color: C.sub)),
      ),
  ];

  Widget _chips() => Wrap(
    spacing: 8,
    runSpacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Chip2(_kindLabel[item.kind] ?? item.kind),
      Chip2('Kỹ năng: ${item.skillName}', fg: C.ink, bg: C.bg),
      if (item.reason != null) Chip2(reasonText[item.reason] ?? '', fg: C.sub, bg: C.bg),
      if (_tries > 0 && !_done)
        Text('Lần thử ${_tries + 1}/$_maxTries', style: const TextStyle(color: C.sub, fontSize: 12)),
    ],
  );

  @override
  Widget build(BuildContext context) {
    if (_result && _shown != null) return _resultView(_shown!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          padding: const EdgeInsets.all(28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _chips(),
              const SizedBox(height: 18),
              RichMath(item.prompt, fontSize: 22, bold: true),
              if (item.figure != null) ...[
                const SizedBox(height: 14),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Geometry(spec: item.figure!),
                  ),
                ),
              ],
              if (item.answerFormat != null && !_isChoice) ...[
                const SizedBox(height: 12),
                Text(
                  'Gợi ý định dạng: ${item.answerFormat}',
                  style: const TextStyle(color: C.sub, fontSize: 14),
                ),
              ],
              const SizedBox(height: 22),
              if (_isChoice) _choices() else ..._fields(),
              if (_read != null) ...[const SizedBox(height: 14), _readStrip(_read!)],
              if (_notice != null) ...[const SizedBox(height: 14), Notice(_notice!.$2, tone: _notice!.$1)],
            ],
          ),
        ),
        if (!_isChoice) ...[const SizedBox(height: 14), _modeRow()],
        if (!_isChoice && _pen) ...[
          const SizedBox(height: 12),
          _penPanel(),
        ] else if (!_isChoice && !_isText && !_abc) ...[
          const SizedBox(height: 12),
          MathKeyboard(
            onKey: _onKey,
            enabled: !_busy,
            pad: MathPad.forItem(skill: item.skill, kind: item.kind),
            grade: MathPad.gradeOf(item.skill),
            extra: [for (final k in item.keys) MKey(k.label, insert: k.insert)],
          ),
        ],
        const SizedBox(height: 18),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: _actions),
            Wrap(
              spacing: 12,
              children: [
                if (widget.onNext != null) SoftButton(label: 'Bỏ qua', onPressed: widget.onNext),
                if (!_isChoice)
                  ListenableBuilder(
                    listenable: _answer,
                    builder: (_, _) => BrandButton(
                      label: _busy ? 'Đang chấm…' : 'Nộp câu trả lời',
                      onPressed: _busy || _answer.text.trim().isEmpty ? null : _submit,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  /// "Bàn phím | Viết tay", and on a tablet a reminder that a pen also writes straight into a box.
  Widget _modeRow() {
    final tablet =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);
    return Wrap(
      spacing: 14,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: [
            const ButtonSegment(
              value: 'keys',
              icon: Icon(Icons.keyboard_alt_outlined),
              label: Text('Bàn phím'),
            ),
            // Letters for answers the maths keys cannot type ("vô số", "Hà Nội"): the system keyboard.
            if (!_isText)
              const ButtonSegment(value: 'abc', icon: Icon(Icons.abc), label: Text('Bàn phím chữ')),
            const ButtonSegment(value: 'pen', icon: Icon(Icons.draw_outlined), label: Text('Viết tay')),
          ],
          selected: {_pen ? 'pen' : (_abc ? 'abc' : 'keys')},
          onSelectionChanged: (v) {
            setState(() {
              _pen = v.first == 'pen';
              _abc = v.first == 'abc';
            });
            if (_abc) {
              // The field changes keyboard type: focus it again so the letter keyboard opens.
              _answerFocus.unfocus();
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _answerFocus.requestFocus();
              });
            }
          },
        ),
        if (!_pen && tablet)
          const Text('Có bút? Viết thẳng vào ô cũng được.', style: TextStyle(color: C.sub, fontSize: 13)),
      ],
    );
  }

  Widget _penPanel() => AppCard(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.draw_outlined, size: 20, color: C.violet),
            const SizedBox(width: 8),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'Viết vào: '),
                    TextSpan(
                      text: _targetName(_target),
                      style: const TextStyle(fontWeight: FontWeight.w800, color: C.violet),
                    ),
                    const TextSpan(
                      text: '  ·  Viết một dòng, to và rõ. Chạm vào ô khác để viết vào ô đó.',
                      style: TextStyle(color: C.sub),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        InkPad(controller: _ink, height: 230, enabled: !_reading && !_busy),
        const SizedBox(height: 12),
        ListenableBuilder(
          listenable: _ink,
          builder: (_, _) => Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              Wrap(
                spacing: 8,
                children: [
                  SoftButton(label: 'Hoàn tác', icon: Icons.undo, onPressed: _ink.isEmpty ? null : _ink.undo),
                  SoftButton(
                    label: 'Xóa hết',
                    icon: Icons.delete_outline,
                    onPressed: _ink.isEmpty ? null : _ink.clear,
                  ),
                ],
              ),
              BrandButton(
                label: _reading ? 'Đang đọc…' : 'Đọc chữ viết',
                onPressed: _reading || _busy || _ink.isEmpty ? null : _readInk,
              ),
            ],
          ),
        ),
      ],
    ),
  );

  /// What the AI read, rendered, so the learner can check it before "Nộp".
  Widget _readStrip((String, String) read) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: BoxDecoration(
      color: C.violet50,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: C.violet100),
    ),
    child: Row(
      children: [
        const Icon(Icons.visibility_outlined, color: C.violet, size: 20),
        const SizedBox(width: 10),
        Text('${read.$1} · Mình đọc được:  ', style: const TextStyle(color: C.sub)),
        Flexible(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Math.tex(
              read.$2,
              textStyle: const TextStyle(fontSize: 22, color: C.ink),
              onErrorFallback: (_) =>
                  Text(read.$2, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            ),
          ),
        ),
        const SizedBox(width: 10),
        const Text('Đúng chưa? Sai thì sửa trong ô.', style: TextStyle(color: C.sub, fontSize: 13)),
      ],
    ),
  );

  Widget _choices() {
    final choices = item.choices ?? const <String>[];
    final long = choices.any((c) => c.length > 14);
    if (long) {
      return Column(
        children: [
          for (final (i, c) in choices.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _ChoiceButton(
                letter: 'ABCDEF'[i],
                text: c,
                onTap: _busy || _done ? null : () => _submit('$i'),
              ),
            ),
        ],
      );
    }
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (final (i, c) in choices.indexed)
          OutlinedButton(
            onPressed: _busy || _done ? null : () => _submit('$i'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(80, 58),
              side: const BorderSide(color: C.line, width: 2),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              foregroundColor: C.ink,
              backgroundColor: Colors.white,
            ),
            child: RichMath(c, fontSize: 20, bold: true),
          ),
      ],
    );
  }

  List<Widget> _fields() {
    // Maths answers use the on-screen keys (no system keyboard); a hardware keyboard still types.
    // With the pen pad open the system keyboard stays hidden too. A pen can also write straight
    // into a box (iPad Scribble, Android stylus handwriting).
    final keyboard = (_isText || _abc) && !_pen ? TextInputType.text : TextInputType.none;
    return [
      const Text('Bài làm của bạn', style: TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      if (item.steps)
        for (final (i, (c, f)) in _steps.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: C.bg,
                  child: Text(
                    '${i + 1}',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.sub),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: c,
                    focusNode: f,
                    keyboardType: keyboard,
                    stylusHandwritingEnabled: true,
                    showCursor: true,
                    autocorrect: false,
                    style: const TextStyle(fontSize: 18),
                    decoration: InputDecoration(
                      hintText: item.kind == 'quantity'
                          ? 'Một bước, ví dụ: v = s : t = 120 : 4'
                          : 'Một bước biến đổi, ví dụ: 2x = 6',
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Bỏ bước ${i + 1}',
                  onPressed: () => _removeStep(i),
                  icon: const Icon(Icons.close, color: C.sub, size: 20),
                ),
              ],
            ),
          ),
      if (item.steps && _steps.length < 20)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _addStep,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Thêm một bước biến đổi', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ),
      const SizedBox(height: 6),
      TextField(
        controller: _answer,
        focusNode: _answerFocus,
        keyboardType: keyboard,
        stylusHandwritingEnabled: true,
        showCursor: true,
        autocorrect: false,
        enableSuggestions: false,
        maxLength: _isText ? 120 : 500,
        inputFormatters: [LengthLimitingTextInputFormatter(_isText ? 120 : 500)],
        onSubmitted: (_) => _submit(),
        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
        decoration: InputDecoration(
          counterText: '',
          hintText: item.kind == 'quantity'
              ? 'Đáp số kèm đơn vị, ví dụ 30 ${item.units?.firstOrNull ?? ''}'
              : _isText
              ? 'Gõ từ hoặc cụm từ, có dấu…'
              : 'Đáp án…',
          contentPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: C.violet, width: 2),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: C.violet, width: 3),
          ),
        ),
      ),
    ];
  }

  Widget _resultView(_Shown s) {
    final wrongAt = s.correct ? null : s.errorStep;
    final headline = s.correct
        ? 'Chính xác!'
        : wrongAt != null
        ? 'Gần đúng rồi! Sai ở bước $wrongAt'
        : _done
        ? 'Chưa đúng, và đã hết lượt thử'
        : 'Chưa đúng rồi';
    final detail = s.feedback.replaceFirst(RegExp(r'^(Chính xác!|Chưa đúng rồi\.)\s*'), '');
    final due = _mastery?.dueAt == null
        ? null
        : _mastery!.dueAt!.difference(DateTime.now()).inHours <= 12
        ? 'hôm nay'
        : 'sau ${(_mastery!.dueAt!.difference(DateTime.now()).inHours / 24).round()} ngày';
    final canRetry = !_done && !s.correct;

    Widget row(int n, Widget child, {String? label, Tone? tone}) {
      final (border, bg, dotBg, dotFg) = switch (tone) {
        Tone.bad => (C.bad.withValues(alpha: 0.4), C.badBg, C.bad, Colors.white),
        Tone.ok => (C.ok.withValues(alpha: 0.4), C.okBg, C.ok, Colors.white),
        _ => (Colors.transparent, C.bg, Colors.white, C.sub),
      };
      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: dotBg,
              child: Text(
                '$n',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: dotFg),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  child,
                  if (label != null)
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        color: tone == Tone.bad ? C.bad : C.sub,
                        fontWeight: tone == Tone.bad ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final mine = AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Bài làm của bạn', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          row(
            1,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RichMath(item.prompt, fontSize: 15),
                if (item.figure != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 360),
                      child: Geometry(spec: item.figure!),
                    ),
                  ),
              ],
            ),
            label: 'Đề bài',
          ),
          for (final (i, step) in s.steps.indexed)
            row(
              i + 2,
              Text(step, style: const TextStyle(fontFamily: 'monospace', fontSize: 15)),
              tone: wrongAt == i + 1 ? Tone.bad : null,
              label: wrongAt == i + 1
                  ? 'Bước này không tương đương với bước trước'
                  : wrongAt != null && i + 1 > wrongAt
                  ? 'Kéo theo từ bước $wrongAt'
                  : null,
            ),
          row(
            s.steps.length + 2,
            Text(s.answer, style: const TextStyle(fontFamily: 'monospace', fontSize: 15)),
            tone: s.correct ? Tone.ok : Tone.bad,
            label: s.correct ? 'Kết quả' : 'Kết quả (chưa đúng)',
          ),
        ],
      ),
    );
    final key = AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Đáp án đúng', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          if (_solution?.tex != null)
            row(
              1,
              // Ngữ văn / Tiếng Việt and Tiếng Anh keys are words: plain text, not the maths font.
              _words
                  ? Text(_solution!.tex!, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600))
                  : RichMath('\$${_solution!.tex}\$', fontSize: 17),
              tone: Tone.ok,
              label: 'Đã kiểm tra',
            )
          else
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(12)),
              child: Text(
                'Đáp án hiện sau $_maxTries lần thử (còn ${(_maxTries - _tries).clamp(0, _maxTries)}). '
                'Thử lại, hoặc hỏi Học cùng để được gợi ý.',
                style: const TextStyle(color: C.sub, fontSize: 14),
              ),
            ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: BoxDecoration(
            color: s.correct ? C.okBg : C.badBg.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: s.correct ? C.ok.withValues(alpha: 0.3) : C.bad.withValues(alpha: 0.2)),
          ),
          child: Row(
            children: [
              Mascot(mood: s.correct ? Mood.vuiMung : Mood.dongVien, size: 84),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      headline,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: s.correct ? C.ok : C.bad,
                      ),
                    ),
                    if (detail.isNotEmpty) Text(detail, style: const TextStyle(fontSize: 15)),
                  ],
                ),
              ),
              const Chip2('Đã kiểm tra ✓', fg: C.ok, bg: Colors.white),
            ],
          ),
        ),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (_, box) => box.maxWidth >= 700
              ? IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: mine),
                      const SizedBox(width: 18),
                      Expanded(child: key),
                    ],
                  ),
                )
              : Column(children: [mine, const SizedBox(height: 18), key]),
        ),
        if (!s.correct) ...[
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              color: C.violet50,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: C.violet.withValues(alpha: 0.2)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Image.asset('assets/mascot/avatar.png', width: 36, height: 36),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Chưa hiểu vì sao sai? Bấm «Hỏi Học cùng»: mình đã xem đề và bài làm của bạn, và sẽ gợi ý '
                    'từng bước chứ không làm hộ.',
                    style: TextStyle(fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (_notice != null) ...[const SizedBox(height: 14), Notice(_notice!.$2, tone: _notice!.$1)],
        if (_reported) ...[
          const SizedBox(height: 14),
          const Notice('Cảm ơn bạn! Câu này được ẩn để người lớn kiểm tra lại.', tone: Tone.warn),
        ],
        const SizedBox(height: 18),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: _actions),
            Wrap(
              spacing: 12,
              children: [
                if (canRetry)
                  SoftButton(
                    label: 'Thử lại',
                    onPressed: () => setState(() {
                      _result = false;
                      _notice = null;
                      WidgetsBinding.instance.addPostFrameCallback((_) => _answerFocus.requestFocus());
                    }),
                  ),
                if (widget.onNext != null)
                  canRetry
                      ? SoftButton(label: 'Câu tiếp theo →', onPressed: widget.onNext)
                      : BrandButton(label: 'Câu tiếp theo →', onPressed: widget.onNext),
              ],
            ),
          ],
        ),
        if (_mastery != null) ...[
          const SizedBox(height: 12),
          Text(
            'Kỹ năng “${item.skillName}” ghi nhận: ${_mastery!.correct}/${_mastery!.attempts} lần đúng ngay '
            'lần đầu · ${_mastery!.levelName}${due != null ? ' · ôn lại $due' : ''}',
            style: const TextStyle(color: C.sub, fontSize: 14),
          ),
        ],
      ],
    );
  }
}

class _ChoiceButton extends StatelessWidget {
  const _ChoiceButton({required this.letter, required this.text, this.onTap});

  final String letter;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: C.line, width: 2),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: C.bg,
              child: Text(
                letter,
                style: const TextStyle(color: C.violet, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: RichMath(text, fontSize: 17)),
          ],
        ),
      ),
    ),
  );
}

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api/client.dart';
import '../api/fun.dart';
import '../api/models.dart';
import '../api/habits.dart';
import '../state/reminders.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// "Ai đang học?": the family's learner profiles on this tablet. Reports and homework for
/// parents stay on the web for now.
class ProfilesScreen extends ConsumerStatefulWidget {
  const ProfilesScreen({super.key});

  @override
  ConsumerState<ProfilesScreen> createState() => _ProfilesScreenState();
}

class _ProfilesScreenState extends ConsumerState<ProfilesScreen> {
  String? _error;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    // The parent area: no learner's reminders stay on a shared tablet.
    ReminderService.clear();
  }

  Future<void> _enter(Profile p) async {
    setState(() {
      _busyId = p.id;
      _error = null;
    });
    try {
      await ref.read(sessionProvider.notifier).chooseLearner(p.id);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _add() async {
    final created = await showDialog<bool>(context: context, builder: (_) => const _ProfileDialog());
    if (created == true) await ref.read(sessionProvider.notifier).refresh();
  }

  Future<void> _edit(Profile p) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _ProfileDialog(existing: p),
    );
    if (changed == true) await ref.read(sessionProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).me;
    if (me == null) return const Scaffold();
    final trialDays = me.trialEndsAt == null ? null : me.trialEndsAt!.difference(DateTime.now()).inDays + 1;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        titleSpacing: 24,
        title: Row(
          children: [
            Image.asset('assets/mascot/avatar.png', width: 36, height: 36),
            const SizedBox(width: 10),
            const Text('Học cùng', style: TextStyle(fontWeight: FontWeight.w800)),
          ],
        ),
        actions: [
          Text(me.email, style: const TextStyle(color: C.sub)),
          const SizedBox(width: 12),
          PopupMenuButton<String>(
            tooltip: 'Tài khoản',
            icon: const Icon(Icons.more_horiz),
            onSelected: (v) async {
              if (v == 'password') {
                await showDialog<void>(
                  context: context,
                  builder: (_) => _PasswordDialog(hasPassword: me.hasPassword),
                );
              } else if (v == 'logout') {
                await ref.read(sessionProvider.notifier).logout();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'password', child: Text(me.hasPassword ? 'Đổi mật khẩu' : 'Đặt mật khẩu')),
              const PopupMenuItem(value: 'logout', child: Text('Đăng xuất')),
            ],
          ),
          const SizedBox(width: 16),
        ],
        shape: const Border(bottom: BorderSide(color: C.line)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (me.familyStatus == 'trial' && trialDays != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 20),
                    child: Notice(
                      'Dùng thử miễn phí: còn $trialDays ngày. Không tự động trừ tiền khi hết hạn.',
                      tone: Tone.warn,
                    ),
                  ),
                const _ChallengeNotices(),
                const Text('Ai đang học?', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                const Text(
                  'Chọn hồ sơ để vào học trên máy này.',
                  style: TextStyle(color: C.sub, fontSize: 16),
                ),
                const SizedBox(height: 24),
                if (_error != null) ...[Notice(_error!), const SizedBox(height: 16)],
                Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  children: [
                    for (final p in me.profiles)
                      _ProfileCard(
                        p,
                        busy: _busyId == p.id,
                        onEnter: () => _enter(p),
                        onEdit: () => _edit(p),
                      ),
                    if (me.profiles.length < 6) _AddCard(onTap: _add),
                  ],
                ),
                const SizedBox(height: 28),
                const Text(
                  'Báo cáo học tập và giao bài cho con: mở hoccung.com trên trình duyệt.',
                  style: TextStyle(color: C.sub, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const _avatarColors = [
  (Color(0xFFFB923C), Color(0xFFF472B6)),
  (Color(0xFF818CF8), Color(0xFF7C3AED)),
  (Color(0xFF34D399), Color(0xFF0E7490)),
  (Color(0xFFFACC15), Color(0xFFF97316)),
];

class _ProfileCard extends StatelessWidget {
  const _ProfileCard(this.p, {required this.busy, required this.onEnter, required this.onEdit});

  final Profile p;
  final bool busy;
  final VoidCallback onEnter;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final (a, b) = _avatarColors[p.displayName.codeUnitAt(0) % _avatarColors.length];
    return SizedBox(
      width: 270,
      child: AppCard(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [a, b]),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    p.displayName.characters.first.toUpperCase(),
                    style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800),
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Sửa hồ sơ',
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, color: C.sub),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(p.displayName, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
            Text(
              '${p.age} tuổi${p.grade != null ? ' · lớp ${p.grade}' : ''}',
              style: const TextStyle(color: C.sub),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: BrandButton(label: busy ? 'Đang vào…' : 'Vào học', onPressed: busy ? null : onEnter),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddCard extends StatelessWidget {
  const _AddCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 270,
    height: 214,
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: C.violet.withValues(alpha: 0.35), width: 2),
            color: C.violet50,
          ),
          child: const Text(
            '＋ Thêm hồ sơ của con',
            style: TextStyle(color: C.violet, fontWeight: FontWeight.w700, fontSize: 16),
          ),
        ),
      ),
    ),
  );
}

/// Adding a learner, or ([existing]) changing or deleting one.
class _ProfileDialog extends ConsumerStatefulWidget {
  const _ProfileDialog({this.existing});

  final Profile? existing;

  @override
  ConsumerState<_ProfileDialog> createState() => _ProfileDialogState();
}

class _ProfileDialogState extends ConsumerState<_ProfileDialog> {
  late final _name = TextEditingController(text: widget.existing?.displayName ?? '');
  late final _year = TextEditingController(text: widget.existing?.birthYear.toString() ?? '');
  late int? _grade = widget.existing?.grade;
  // One textbook series for everyone (Kết nối tri thức, the most used); no longer asked (23/12/2026).
  final String _series = 'kntt';
  late bool _fun = widget.existing?.funEffects ?? true;
  late bool _league = widget.existing?.leagueOn ?? false;
  // Reminders on the iPad and the parent's star goal (loaded when editing).
  Reminders? _reminders;
  bool _remindOn = false;
  String _remindAt = '19:00';
  Goal? _goal;
  final _goalTitle = TextEditingController();
  final _goalTarget = TextEditingController(text: '100');
  String? _error;
  bool _busy = false;

  bool get _editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    if (p == null) return;
    final api = ref.read(apiProvider);
    api.childReminders(p.id).then((r) {
      if (mounted) {
        setState(() {
          _reminders = r;
          _remindOn = r.on;
          _remindAt = r.time;
        });
      }
    }, onError: (_) {});
    api.childGoal(p.id).then((g) {
      if (mounted) setState(() => _goal = g);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _name.dispose();
    _year.dispose();
    _goalTitle.dispose();
    _goalTarget.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final year = int.tryParse(_year.text.trim());
    final now = DateTime.now().year;
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Nhập tên gọi của con.');
      return;
    }
    if (year == null || year < now - 30 || year > now - 4) {
      setState(() => _error = 'Năm sinh chưa đúng.');
      return;
    }
    setState(() => _busy = true);
    try {
      final api = ref.read(apiProvider);
      if (_editing) {
        final old = widget.existing!;
        await api.updateProfile(
          old.id,
          _name.text.trim(),
          year,
          _grade,
          _series,
          // Sent only when changed: left alone it follows the grade (on for lớp 1–5).
          funEffects: _fun != old.funEffects ? _fun : null,
        );
        if (_league != old.leagueOn) await api.setChildLeague(old.id, _league);
        final r = _reminders;
        if (r != null && (r.on != _remindOn || r.time != _remindAt)) {
          await api.setChildReminders(old.id, _remindOn, _remindAt);
        }
        final title = _goalTitle.text.trim();
        if (title.isNotEmpty) {
          final target = int.tryParse(_goalTarget.text.trim()) ?? 0;
          if (target < 10 || target > 1000) {
            setState(() {
              _busy = false;
              _error = 'Số sao của mục tiêu từ 10 đến 1000.';
            });
            return;
          }
          await api.setChildGoal(old.id, title, target);
        }
      } else {
        await api.createProfile(_name.text.trim(), year, _grade, _series);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() {
        _busy = false;
        _error = errorText(e);
      });
    }
  }

  Future<void> _delete() async {
    final p = widget.existing!;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text('Xoá hồ sơ ${p.displayName}?', style: const TextStyle(fontWeight: FontWeight.w800)),
        content: const SizedBox(
          width: 400,
          child: Text(
            'Hồ sơ sẽ không còn trong danh sách và con không vào học bằng hồ sơ này được nữa. '
            'Nếu cần lấy lại, phụ huynh liên hệ Học cùng.',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Hủy')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: C.bad),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xoá hồ sơ'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(apiProvider).deleteProfile(p.id);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() {
        _busy = false;
        _error = errorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    backgroundColor: Colors.white,
    title: Text(
      _editing ? 'Sửa hồ sơ' : 'Hồ sơ của con',
      style: const TextStyle(fontWeight: FontWeight.w800),
    ),
    content: SizedBox(
      width: 400,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Con không cần email hay mật khẩu. Phụ huynh quản lý hồ sơ này.',
            style: TextStyle(color: C.sub),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            maxLength: 40,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'Tên gọi'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _year,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
            decoration: const InputDecoration(labelText: 'Năm sinh', hintText: 'Ví dụ 2019'),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<int?>(
            initialValue: _grade,
            decoration: const InputDecoration(labelText: 'Lớp (không bắt buộc)'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Chưa chọn')),
              for (var g = 1; g <= 12; g++) DropdownMenuItem(value: g, child: Text('Lớp $g')),
            ],
            onChanged: (g) => setState(() => _grade = g),
          ),
          const SizedBox(height: 14),
          if (_editing) ...[
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _fun,
              onChanged: (v) => setState(() => _fun = v),
              title: const Text('Hiệu ứng vui khi trả lời đúng'),
              subtitle: const Text(
                'Sao ⭐, pháo giấy, tiếng «ting» và sticker sưu tập. Mặc định bật cho lớp 1–5.',
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _league,
              onChanged: (v) => setState(() => _league = v),
              title: const Text('Cho con tham gia Giải đấu tuần'),
              subtitle: const Text(
                'Thi điểm luyện tập với các bạn cùng lớp. Các bạn khác chỉ thấy một biệt danh tự đặt, '
                'không thấy tên thật, trường hay ảnh, và không nhắn tin được cho nhau. Tắt được bất cứ lúc nào.',
              ),
            ),
            if (_reminders != null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _remindOn,
                onChanged: (v) => setState(() => _remindOn = v),
                title: const Text('Nhắc con ôn bài mỗi ngày trên iPad'),
                subtitle: const Text(
                  'Một thông báo mỗi ngày, chỉ trong 16:00–20:30, không nhắc nếu hôm đó con đã học.',
                ),
                secondary: _remindOn
                    ? DropdownButton<String>(
                        value: _remindAt,
                        onChanged: (v) => setState(() => _remindAt = v ?? _remindAt),
                        items: [
                          for (final t in const [
                            '16:00',
                            '16:30',
                            '17:00',
                            '17:30',
                            '18:00',
                            '18:30',
                            '19:00',
                            '19:30',
                            '20:00',
                            '20:30',
                          ])
                            DropdownMenuItem(value: t, child: Text(t)),
                        ],
                      )
                    : null,
              ),
            const SizedBox(height: 8),
            const Text('🎯 Mục tiêu và phần thưởng', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              _goal == null
                  ? 'Đặt phần thưởng thật khi con đủ số sao, ví dụ «Đi công viên cuối tuần». Sao tính từ lúc đặt.'
                  : 'Hiện tại: «${_goal!.title}» ${_goal!.have}/${_goal!.target} ⭐'
                        '${_goal!.done ? ' — đã đạt!' : ''}. Nhập mục tiêu mới để thay.',
              style: const TextStyle(color: C.sub, fontSize: 13),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _goalTitle,
                    maxLength: 80,
                    decoration: const InputDecoration(labelText: 'Phần thưởng', counterText: ''),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 110,
                  child: TextField(
                    controller: _goalTarget,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'Số sao'),
                  ),
                ),
              ],
            ),
          ],
          if (_error != null) ...[const SizedBox(height: 14), Notice(_error!)],
        ],
      ),
    ),
    actions: [
      if (_editing)
        TextButton(
          onPressed: _busy ? null : _delete,
          style: TextButton.styleFrom(foregroundColor: C.bad),
          child: const Text('Xoá hồ sơ'),
        ),
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
      BrandButton(
        label: _busy ? (_editing ? 'Đang lưu…' : 'Đang tạo…') : (_editing ? 'Lưu' : 'Tạo hồ sơ'),
        onPressed: _busy ? null : _save,
      ),
    ],
  );
}

class _PasswordDialog extends ConsumerStatefulWidget {
  const _PasswordDialog({required this.hasPassword});
  final bool hasPassword;

  @override
  ConsumerState<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends ConsumerState<_PasswordDialog> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  String? _error;
  bool _done = false;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_next.text.length < 8) {
      setState(() => _error = 'Mật khẩu cần ít nhất 8 ký tự.');
      return;
    }
    try {
      await ref.read(apiProvider).setPassword(_next.text, current: widget.hasPassword ? _current.text : null);
      await ref.read(sessionProvider.notifier).refresh();
      setState(() {
        _done = true;
        _error = null;
      });
    } catch (e) {
      setState(() => _error = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    backgroundColor: Colors.white,
    title: Text(
      widget.hasPassword ? 'Đổi mật khẩu' : 'Đặt mật khẩu',
      style: const TextStyle(fontWeight: FontWeight.w800),
    ),
    content: SizedBox(
      width: 400,
      child: _done
          ? const Notice('Đã lưu mật khẩu mới.', tone: Tone.ok)
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.hasPassword) ...[
                  TextField(
                    controller: _current,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Mật khẩu hiện tại'),
                  ),
                  const SizedBox(height: 14),
                ],
                TextField(
                  controller: _next,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Mật khẩu mới', helperText: 'Ít nhất 8 ký tự'),
                ),
                if (_error != null) ...[const SizedBox(height: 14), Notice(_error!)],
              ],
            ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(_done ? 'Đóng' : 'Hủy')),
      if (!_done) BrandButton(label: 'Lưu', onPressed: _save),
    ],
  );
}

/// Challenges the children finished (a parent's reward on a homework set), until "Đã biết".
class _ChallengeNotices extends ConsumerStatefulWidget {
  const _ChallengeNotices();

  @override
  ConsumerState<_ChallengeNotices> createState() => _ChallengeNoticesState();
}

class _ChallengeNoticesState extends ConsumerState<_ChallengeNotices> {
  List<ChallengeNotice> _list = [];

  @override
  void initState() {
    super.initState();
    ref
        .read(apiProvider)
        .challenges()
        .then((l) => mounted ? setState(() => _list = l) : null, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final c in _list)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Notice(
            c.kind == 'goal'
                ? '🎯 ${c.name} đã đủ sao cho mục tiêu: ${c.title} (${c.challenge})'
                : '🏆 ${c.name} đã làm xong «${c.title}». Phần thưởng đã hứa: ${c.challenge}',
            tone: Tone.warn,
            action: TextButton(
              onPressed: () async {
                final api = ref.read(apiProvider);
                await (c.kind == 'goal' ? api.childGoalGiven(c.profileId) : api.challengeSeen(c.id));
                if (mounted) setState(() => _list = [..._list.where((x) => x.id != c.id)]);
              },
              child: Text(c.kind == 'goal' ? '🎁 Đã trao thưởng' : 'Đã biết'),
            ),
          ),
        ),
      if (_list.isNotEmpty) const SizedBox(height: 8),
    ],
  );
}

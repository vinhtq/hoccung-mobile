import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api/client.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/mascot.dart';

enum _Mode { login, register, link }

/// Sign in on the tablet: email + password, a new account (7-day trial), or a sign-in link by
/// email that opens the app.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  _Mode _mode = _Mode.login;
  bool _busy = false;
  bool _hide = true;
  String? _error;
  String? _sentTo;
  String? _devLink;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  bool get _emailOk => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_email.text.trim());

  Future<void> _submit() async {
    final email = _email.text.trim().toLowerCase();
    if (!_emailOk) {
      setState(() => _error = 'Email chưa đúng.');
      return;
    }
    if (_mode == _Mode.register && _password.text.length < 8) {
      setState(() => _error = 'Mật khẩu cần ít nhất 8 ký tự.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final session = ref.read(sessionProvider.notifier);
    try {
      switch (_mode) {
        case _Mode.login:
          await session.login(email, _password.text);
        case _Mode.register:
          await session.register(email, _password.text);
        case _Mode.link:
          final r = await ref.read(apiProvider).requestLink(email);
          setState(() {
            _sentTo = email;
            _devLink = r['dev_link'] as String?;
          });
      }
    } catch (e) {
      setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Development only: the backend returns the link instead of emailing it.
  Future<void> _useDevLink() async {
    final token = Uri.parse(_devLink!).queryParameters['token'];
    if (token == null) return;
    try {
      await ref.read(sessionProvider.notifier).verifyLink(token);
    } catch (e) {
      setState(() => _error = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (_mode) {
      _Mode.login => 'Đăng nhập',
      _Mode.register => 'Tạo tài khoản phụ huynh',
      _Mode.link => 'Đăng nhập bằng liên kết',
    };
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: AppCard(
              padding: const EdgeInsets.fromLTRB(36, 28, 36, 32),
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: Mascot(mood: Mood.chao, size: 120)),
                    const SizedBox(height: 4),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _mode == _Mode.register
                          ? 'Dùng thử miễn phí 7 ngày. Không cần thẻ, không tự động trừ tiền.'
                          : 'Học cùng: luyện học và tự luyện tập mỗi ngày.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: C.sub),
                    ),
                    const SizedBox(height: 24),
                    if (_sentTo != null) ..._sent() else ..._form(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _form() => [
    TextField(
      controller: _email,
      keyboardType: TextInputType.emailAddress,
      autofillHints: const [AutofillHints.email],
      autocorrect: false,
      textInputAction: _mode == _Mode.link ? TextInputAction.done : TextInputAction.next,
      onSubmitted: _mode == _Mode.link ? (_) => _submit() : null,
      decoration: const InputDecoration(labelText: 'Email phụ huynh'),
    ),
    if (_mode != _Mode.link) ...[
      const SizedBox(height: 14),
      TextField(
        controller: _password,
        obscureText: _hide,
        autofillHints: [_mode == _Mode.register ? AutofillHints.newPassword : AutofillHints.password],
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: 'Mật khẩu',
          helperText: _mode == _Mode.register ? 'Ít nhất 8 ký tự' : null,
          suffixIcon: IconButton(
            tooltip: _hide ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
            icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
            onPressed: () => setState(() => _hide = !_hide),
          ),
        ),
      ),
    ],
    if (_error != null) ...[const SizedBox(height: 14), Notice(_error!)],
    const SizedBox(height: 22),
    BrandButton(
      large: true,
      label: _busy
          ? 'Đang xử lý…'
          : switch (_mode) {
              _Mode.login => 'Đăng nhập',
              _Mode.register => 'Tạo tài khoản',
              _Mode.link => 'Gửi liên kết đăng nhập',
            },
      onPressed: _busy ? null : _submit,
    ),
    const SizedBox(height: 18),
    if (_mode != _Mode.login) _switch('Đã có tài khoản? Đăng nhập bằng mật khẩu', _Mode.login),
    if (_mode != _Mode.register) _switch('Chưa có tài khoản? Tạo tài khoản mới', _Mode.register),
    if (_mode != _Mode.link) _switch('Quên mật khẩu? Đăng nhập bằng liên kết qua email', _Mode.link),
  ];

  Widget _switch(String text, _Mode to) => TextButton(
    onPressed: () => setState(() {
      _mode = to;
      _error = null;
    }),
    child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600)),
  );

  List<Widget> _sent() => [
    Notice(
      'Đã gửi liên kết đến $_sentTo. Mở email trên máy này và bấm vào liên kết (dùng được 15 phút).',
      tone: Tone.ok,
    ),
    if (_devLink != null) ...[
      const SizedBox(height: 12),
      SoftButton(label: 'Mở liên kết (chỉ khi phát triển)', onPressed: _useDevLink),
    ],
    if (_error != null) ...[const SizedBox(height: 12), Notice(_error!)],
    const SizedBox(height: 12),
    TextButton(
      onPressed: () => setState(() {
        _sentTo = null;
        _devLink = null;
      }),
      child: const Text('Dùng email khác'),
    ),
  ];
}

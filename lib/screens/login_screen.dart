import 'package:flutter/widgets.dart';

import '../app/app_state.dart';
import '../core/icons.dart';
import '../widgets/app_icon.dart';
import '../widgets/bits.dart';
import '../widgets/controls.dart';
import '../widgets/layouts.dart';

/// `#login` — password sign in, OTP, SSO.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _id = TextEditingController(), _pw = TextEditingController();

  @override
  void dispose() {
    _id.dispose();
    _pw.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    void sso(String name) {
      s.toast('Signing in with $name…');
      s.later(700, () => s.go('home'));
    }

    void signIn() => s.load(() => s.go('home'));

    return AuthPage(id: 'login', children: [
      const Brand(),
      const AuthHead('Welcome back', 'Sign in to your community account.'),
      const FieldLabel('Username or registered email'),
      GlassField(controller: _id, icon: 'user', hint: 'Username or registered email', autofill: const ['username']),
      const FieldLabel('Password'),
      GlassField(controller: _pw, icon: 'lock', hint: 'Enter your password', obscure: true, mb: 10, autofill: const ['password'], onSubmit: signIn),
      Padding(
        padding: const EdgeInsets.only(right: 4, bottom: 18),
        child: LinkBtn(bold: 'Forgot password?', top: 0, align: Alignment.centerRight, onTap: () => s.go('reset')),
      ),
      PrimaryBtn('Sign in', onTap: signIn),
      const SizedBox(height: 12),
      SsoBtn(icon: const AppIcon('key', size: 20), label: 'Login with OTP', onTap: () => s.go('otplogin')),
      const OrDivider('or continue with'),
      Row(children: [
        Expanded(child: SsoBtn(icon: const RawSvg(googleSvg), label: 'Google', onTap: () => sso('Google'))),
        const SizedBox(width: 12),
        Expanded(child: SsoBtn(icon: const RawSvg(microsoftSvg), label: 'Microsoft', onTap: () => sso('Microsoft'))),
      ]),
      LinkBtn(plain: 'Not your society? ', bold: 'Change registration number', onTap: () => s.go('register')),
    ]);
  }
}

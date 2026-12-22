import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../app/app_state.dart';
import '../app/routes.dart';
import '../core/icons.dart';
import '../tenant/client.dart';
import '../tenant/settings.dart';
import '../widgets/app_icon.dart';
import '../widgets/bits.dart';
import '../widgets/controls.dart';
import '../widgets/layouts.dart';
import 'otp_screen.dart';

/// `#login` — sign in to the connected society: password, OTP, SSO (only the ways it allows). With one way only, that
/// is the screen itself: just OTP is the OTP form, just SSO is its buttons.
class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final client = s.client;
    // The society's settings decide; until they are known, password only.
    final allowed = s.settings ?? ClientSettings.passwordOnly;
    final pw = allowed.allows(AuthMethod.password), otp = allowed.allows(AuthMethod.otp);
    final google = allowed.allows(AuthMethod.google), microsoft = allowed.allows(AuthMethod.microsoft);
    if (otp && !pw && !google && !microsoft) return const OtpScreen(reset: false, root: true);
    final ssoOnly = !pw && !otp;

    Future<void> sso(AuthMethod p, String name) async {
      s.toast('Signing in with $name…');
      final e = await s.signIn((c) => s.auth.sso(c, p));
      if (e != null) s.toast(e.message);
    }

    Future<void> signIn() async {
      final u = s.loginId.text.trim(), p = s.loginPw.text;
      if (u.isEmpty || p.isEmpty) return s.setLoginErr('Enter your username and password');
      s.setLoginErr(null);
      final e = await s.signIn((c) => s.auth.login(c, u, p), username: u);
      if (e != null) s.setLoginErr(e.message);
    }

    void edited(String _) => s.setLoginErr(null);

    void openOtp() {
      s.ol.reset();
      context.push(Paths.otp);
    }

    return AuthPage(children: [
      const Brand(),
      AuthHead('Welcome back', client == null ? 'Sign in to manage your home, visitors and dues.' : 'Signing in to ${client.name}'),
      if (pw) ...[
        const FieldLabel('Username or email'),
        GlassField(controller: s.loginId, icon: 'user', hint: 'Enter username or email', autofill: const ['username'], onChanged: edited),
        const FieldLabel('Password'),
        GlassField(controller: s.loginPw, icon: 'lock', hint: 'Enter your password', obscure: true, mb: 10, autofill: const ['password'], onChanged: edited, onSubmit: signIn),
        Padding(
          padding: const EdgeInsets.only(right: 4, bottom: 18),
          child: LinkBtn(bold: 'Forgot password?', top: 0, align: Alignment.centerRight, onTap: () {
            s.rs.reset();
            context.push(Paths.reset);
          }),
        ),
        ErrMsg(s.loginErr ?? '', show: s.loginErr != null, top: 0),
        PrimaryBtn('Sign in', onTap: signIn),
        const SizedBox(height: 12),
      ],
      if (otp) pw ? SsoBtn(icon: const AppIcon('key', size: 20), label: 'Use OTP instead', onTap: openOtp) : PrimaryBtn('Sign in with OTP', onTap: openOtp),
      if (google || microsoft) ...[
        if (!ssoOnly) const OrDivider('or continue with'),
        if (ssoOnly) ...[
          if (google) SsoBtn(icon: const RawSvg(googleSvg), label: 'Continue with Google', onTap: () => sso(AuthMethod.google, 'Google')),
          if (google && microsoft) const SizedBox(height: 12),
          if (microsoft) SsoBtn(icon: const RawSvg(microsoftSvg), label: 'Continue with Microsoft', onTap: () => sso(AuthMethod.microsoft, 'Microsoft')),
        ] else
          Row(children: [
            if (google) Expanded(child: SsoBtn(icon: const RawSvg(googleSvg), label: 'Google', onTap: () => sso(AuthMethod.google, 'Google'))),
            if (google && microsoft) const SizedBox(width: 12),
            if (microsoft) Expanded(child: SsoBtn(icon: const RawSvg(microsoftSvg), label: 'Microsoft', onTap: () => sso(AuthMethod.microsoft, 'Microsoft'))),
          ]),
      ],
      LinkBtn(plain: 'Not your society? ', bold: 'Change', onTap: s.leave),
    ]);
  }
}

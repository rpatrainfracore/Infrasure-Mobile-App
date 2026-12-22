import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../app/app_state.dart';
import '../app/routes.dart';
import '../core/icons.dart';
import '../tenant/client.dart';
import '../tenant/settings.dart';
import '../widgets/app_icon.dart';
import '../widgets/bits.dart';
import '../widgets/building_field.dart';
import '../widgets/controls.dart';
import '../widgets/layouts.dart';

/// `#login` — sign in to the connected society: its building, then username and password always, plus OTP and
/// Google/Microsoft only where the society's settings allow them.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  @override
  void initState() {
    super.initState();
    // After the first frame: loading tells the app's listeners, which must not happen while the tree builds.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppScope.of(context).loadBuildings().ignore();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final client = s.client;
    // The society's settings decide; until they are known, password only.
    final allowed = s.settings ?? ClientSettings.passwordOnly;
    final otp = allowed.allows(AuthMethod.otp);
    final google = allowed.allows(AuthMethod.google), microsoft = allowed.allows(AuthMethod.microsoft);

    void soon() => s.toast('Coming soon — we’re working on it');
    // TODO(backend): Google and Microsoft sign-in are not built; once they are, sign in with s.auth.sso here.
    void sso() => soon();

    Future<void> signIn() async {
      final u = s.loginId.text.trim(), p = s.loginPw.text, b = s.building;
      if (b == null) return s.setLoginErr(AppState.pickBuilding);
      if (u.isEmpty || p.isEmpty) return s.setLoginErr('Enter your username and password');
      s.setLoginErr(null);
      final e = await s.signIn((c) => s.auth.login(c, u, p, buildingId: b.id), username: u);
      if (e != null) s.setLoginErr(s.authMessage(e));
    }

    void edited(String _) => s.setLoginErr(null);

    // The OTP and password-reset calls do not exist on the society's server yet: until they do, these say so.
    void openOtp() {
      if (!s.auth.supports(AuthMethod.otp)) return soon();
      s.ol.reset();
      context.push(Paths.otp);
    }

    return AuthPage(children: [
      const Brand(),
      AuthHead('Welcome back', client == null ? 'Sign in to manage your home, visitors and dues.' : 'Signing in to ${client.name}'),
      const FieldLabel('Building'),
      BuildingField(err: s.loginErr == AppState.pickBuilding),
      const FieldLabel('Username or email'),
      GlassField(controller: s.loginId, icon: 'user', hint: 'Enter username or email', autofill: const ['username'], onChanged: edited),
      const FieldLabel('Password'),
      GlassField(controller: s.loginPw, icon: 'lock', hint: 'Enter your password', obscure: true, mb: 10, autofill: const ['password'], onChanged: edited, onSubmit: signIn),
      Padding(
        padding: const EdgeInsets.only(right: 4, bottom: 18),
        child: LinkBtn(bold: 'Forgot password?', top: 0, align: Alignment.centerRight, onTap: () {
          if (!s.auth.supports(AuthMethod.otp)) return soon();
          s.rs.reset();
          context.push(Paths.reset);
        }),
      ),
      ErrMsg(s.loginErr ?? '', show: s.loginErr != null, top: 0),
      PrimaryBtn('Sign in', onTap: signIn),
      const SizedBox(height: 12),
      if (otp) SsoBtn(icon: const AppIcon('key', size: 20), label: 'Use OTP instead', onTap: openOtp),
      if (google || microsoft) ...[
        const OrDivider('or continue with'),
        Row(children: [
          if (google) Expanded(child: SsoBtn(icon: const RawSvg(googleSvg), label: 'Google', onTap: sso)),
          if (google && microsoft) const SizedBox(width: 12),
          if (microsoft) Expanded(child: SsoBtn(icon: const RawSvg(microsoftSvg), label: 'Microsoft', onTap: sso)),
        ]),
      ],
      LinkBtn(plain: 'Not your society? ', bold: 'Change', onTap: s.leave),
    ]);
  }
}

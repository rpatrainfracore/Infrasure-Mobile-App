import 'package:flutter/widgets.dart';

import '../app/app_state.dart';
import '../widgets/bits.dart';
import '../widgets/controls.dart';
import '../widgets/layouts.dart';

/// `#register` — enter registration number (start screen).
class RegisterScreen extends StatelessWidget {
  const RegisterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    void next() {
      final v = s.reg.text.trim();
      s.setRegErr(v.isEmpty);
      if (v.isEmpty) return;
      s.load(() {
        s.toast('Society found — now sign in');
        s.later(600, () => s.go('login'));
      });
    }

    return AuthPage(id: 'register', children: [
      const Brand(),
      const AuthHead('Let’s find your society', 'Enter the registration number shared by your society office.'),
      const FieldLabel('Registration number'),
      GlassField(
        controller: s.reg,
        icon: 'hash',
        hint: 'e.g. REG-48210',
        err: s.regErr,
        onChanged: (_) => s.setRegErr(false),
        onSubmit: next,
      ),
      ErrMsg('Enter your registration number to continue.', show: s.regErr),
      PrimaryBtn('Continue', onTap: next),
      LinkBtn(bold: 'Don’t know your registration number?', onTap: () => s.go('noreg')),
      const DivLine(),
      LinkBtn(plain: 'New to Infrasure? ', bold: 'Register your society', top: 18, onTap: () => s.go('regcom')),
    ]);
  }
}

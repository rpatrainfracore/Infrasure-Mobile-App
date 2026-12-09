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
        s.toast('Registration number $v verified');
        s.later(600, () => s.go('login'));
      });
    }

    return AuthPage(id: 'register', children: [
      const Brand(),
      const AuthHead('Enter registration number', 'Enter the registration number you received from your society office to get started.'),
      const FieldLabel('Registration number'),
      GlassField(
        controller: s.reg,
        icon: 'hash',
        hint: 'e.g. REG-48210',
        err: s.regErr,
        onChanged: (_) => s.setRegErr(false),
        onSubmit: next,
      ),
      ErrMsg('Please enter your registration number.', show: s.regErr),
      PrimaryBtn('Continue', onTap: next),
      LinkBtn(bold: 'Do not know your registration number?', onTap: () => s.go('noreg')),
      const DivLine(),
      LinkBtn(plain: 'Is your community new? ', bold: 'Register your community', top: 18, onTap: () => s.go('regcom')),
    ]);
  }
}

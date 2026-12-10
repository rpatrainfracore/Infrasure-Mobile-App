import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../app/app_state.dart';
import '../tenant/client.dart';
import '../widgets/bits.dart';
import '../widgets/controls.dart';
import '../widgets/layouts.dart';

/// `#register` — enter registration number (start screen).
class RegisterScreen extends StatelessWidget {
  const RegisterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    void next() => s.connect();

    return AuthPage(id: 'register', children: [
      const Brand(),
      const AuthHead('Let’s find your society', 'Enter the registration number shared by your society office.'),
      const FieldLabel('Registration number'),
      GlassField(
        controller: s.reg,
        icon: 'hash',
        hint: 'e.g. 48210',
        keyboard: TextInputType.number,
        formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(regMaxLen)],
        err: s.regErr != null,
        onChanged: (_) => s.setRegErr(null),
        onSubmit: next,
      ),
      ErrMsg(s.regErr ?? '', show: s.regErr != null),
      PrimaryBtn('Continue', onTap: next),
      LinkBtn(bold: 'Don’t know your registration number?', onTap: () => s.go('noreg')),
      const DivLine(),
      LinkBtn(plain: 'New to Infrasure? ', bold: 'Register your society', top: 18, onTap: () => s.go('regcom')),
    ]);
  }
}

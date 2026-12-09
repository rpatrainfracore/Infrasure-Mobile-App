import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../app/app_state.dart';
import '../widgets/bits.dart';
import '../widgets/controls.dart';
import '../widgets/layouts.dart';

/// `#otplogin` and `#reset` — both use `otpSetup()`; any 6-digit OTP is accepted (demo).
class OtpScreen extends StatelessWidget {
  const OtpScreen({super.key, required this.reset});
  final bool reset;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final f = reset ? s.rs : s.ol;

    void focusLater(FocusNode n) => WidgetsBinding.instance.addPostFrameCallback((_) => n.requestFocus());

    void send() {
      final v = f.id.text.trim();
      final bad = v.length < 3;
      f.update(() => f.idErr = bad);
      if (bad) return;
      s.load(() {
        f.update(() => f.step2 = true);
        f.startTimer();
        s.toast('OTP sent to ${maskContact(v)}');
        focusLater(f.codeFocus);
      });
    }

    void verify() {
      String? m;
      if (!RegExp(r'^\d{6}$').hasMatch(f.code.text)) {
        m = 'Enter the 6-digit OTP.';
      } else if (reset && f.pw.text.length < 8) {
        m = 'Password must be at least 8 characters.';
      } else if (reset && f.pw.text != f.conf.text) {
        m = 'Passwords do not match.';
      }
      f.update(() {
        if (m != null) f.err = m;
        f.errOn = m != null;
      });
      if (m != null) return;
      s.load(() {
        if (reset) {
          s.toast('Password reset. Please sign in');
          s.later(700, () => s.go('login'));
        } else {
          s.toast('Signed in with OTP');
          s.later(600, () => s.go('home'));
        }
      });
    }

    void hideErr(String _) {
      if (f.errOn) f.update(() => f.errOn = false);
    }

    return ListenableBuilder(
      listenable: f,
      builder: (context, _) => AuthPage(id: reset ? 'reset' : 'otplogin', children: [
        BackBtn(onTap: () => s.go('login')),
        const Brand(),
        reset
            ? const AuthHead('Reset password', 'Enter your username or registered email. We’ll send an OTP to verify it’s you.', small: true)
            : const AuthHead('Login with OTP', 'Enter your username or registered email and we’ll send you a one-time password.', small: true),
        const FieldLabel('Username or registered email'),
        GlassField(
          controller: f.id,
          focusNode: f.idFocus,
          icon: 'user',
          hint: 'Username or registered email',
          autofill: const ['username'],
          err: f.idErr,
          onChanged: (_) {
            if (f.idErr) f.update(() => f.idErr = false);
          },
          onSubmit: send,
        ),
        ErrMsg('Please enter your username or registered email.', show: f.idErr),
        if (!f.step2) PrimaryBtn('Send OTP', onTap: send),
        if (f.step2) ...[
          const FieldLabel('One-time password'),
          GlassField(
            controller: f.code,
            focusNode: f.codeFocus,
            icon: 'lock',
            hint: '6-digit OTP',
            keyboard: TextInputType.number,
            formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
            autofill: const ['oneTimeCode'],
            onChanged: hideErr,
            onSubmit: reset ? null : verify,
          ),
          if (reset) ...[
            const FieldLabel('New password'),
            GlassField(controller: f.pw, icon: 'key', hint: 'At least 8 characters', obscure: true, autofill: const ['newPassword'], onChanged: hideErr),
            const FieldLabel('Confirm new password'),
            GlassField(controller: f.conf, icon: 'key', hint: 'Re-enter new password', obscure: true, autofill: const ['newPassword'], onChanged: hideErr, onSubmit: verify),
          ],
          ErrMsg(f.err, show: f.errOn),
          PrimaryBtn(reset ? 'Reset password' : 'Verify & sign in', onTap: verify),
          f.left > 0
              ? LinkBtn(plain: 'Resend OTP in ${f.left}s', disabled: true)
              : LinkBtn(
                  bold: 'Resend OTP',
                  onTap: () {
                    f.startTimer();
                    s.toast('OTP resent to ${maskContact(f.id.text.trim())}');
                  },
                ),
          LinkBtn(
            bold: 'Change username / email',
            top: 8,
            onTap: () {
              f.stopTimer();
              f.update(() => f.step2 = false);
              focusLater(f.idFocus);
            },
          ),
        ],
      ]),
    );
  }
}

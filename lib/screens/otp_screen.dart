import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../app/app_state.dart';
import '../tenant/auth.dart';
import '../widgets/app_page.dart';
import '../widgets/bits.dart';
import '../widgets/controls.dart';
import '../widgets/layouts.dart';

/// `#otplogin` and `#reset` — both use `otpSetup()`; any 6-digit OTP is accepted (demo).
class OtpScreen extends StatelessWidget {
  const OtpScreen({super.key, required this.reset, this.root = false});
  final bool reset;

  /// The society allows no other way in, so this is the sign-in screen itself, not a step from it: no Back.
  final bool root;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final f = reset ? s.rs : s.ol;

    void focusLater(FocusNode n) => WidgetsBinding.instance.addPostFrameCallback((_) => n.requestFocus());

    void showErr(String m) => f.update(() {
          f.err = m;
          f.errOn = true;
        });

    /// Asks the society's server for an OTP; false (with a toast) when it could not.
    Future<bool> sendOtp(String v) async {
      final c = s.client;
      if (c == null) return false; // no society: the router has sent the resident to Register
      try {
        await s.busyWhile(() => s.auth.sendOtp(c, v));
        return true;
      } catch (e) {
        s.toast(AuthError.network.message);
        return false;
      }
    }

    Future<void> send() async {
      final v = f.id.text.trim();
      final bad = v.length < 3;
      f.update(() => f.idErr = bad);
      if (bad || !await sendOtp(v)) return;
      f.update(() => f.step2 = true);
      f.startTimer();
      s.toast('OTP sent to ${maskContact(v)}');
      focusLater(f.codeFocus);
    }

    Future<void> verify() async {
      String? m;
      if (!RegExp(r'^\d{6}$').hasMatch(f.code.text)) {
        m = 'Enter the 6-digit OTP.';
      } else if (reset && f.pw.text.length < 8) {
        m = 'Use at least 8 characters.';
      } else if (reset && f.pw.text != f.conf.text) {
        m = 'Passwords don’t match.';
      }
      f.update(() {
        if (m != null) f.err = m;
        f.errOn = m != null;
      });
      if (m != null) return;
      final id = f.id.text.trim(), code = f.code.text, c = s.client;
      if (c == null) return;
      if (reset) {
        try {
          await s.busyWhile(() => s.auth.resetPassword(c, id, code, f.pw.text));
        } on AuthException catch (e) {
          return showErr(e.error.message);
        } catch (e) {
          return showErr(AuthError.network.message);
        }
        s.toast('Password updated — please sign in');
        if (context.mounted) goBack(context);
      } else {
        final e = await s.signIn((c) => s.auth.verifyOtp(c, id, code));
        e == null ? s.toast('You’re signed in') : showErr(e.message);
      }
    }

    void hideErr(String _) {
      if (f.errOn) f.update(() => f.errOn = false);
    }

    return ListenableBuilder(
      listenable: f,
      builder: (context, _) => AuthPage(children: [
        if (!root) BackBtn(onTap: () => goBack(context)),
        const Brand(),
        if (reset)
          const AuthHead('Reset your password', 'Enter your username or email. We’ll send an OTP to confirm it’s you.')
        else if (root)
          AuthHead('Welcome back', 'Signing in to ${s.client?.name ?? 'your society'}. Enter your username or email and we’ll send you an OTP.')
        else
          const AuthHead('Sign in with OTP', 'Enter your username or email. We’ll send you an OTP to sign in.'),
        const FieldLabel('Username or email'),
        GlassField(
          controller: f.id,
          focusNode: f.idFocus,
          icon: 'user',
          hint: 'Enter username or email',
          autofill: const ['username'],
          err: f.idErr,
          onChanged: (_) {
            if (f.idErr) f.update(() => f.idErr = false);
          },
          onSubmit: send,
        ),
        ErrMsg('Enter your username or email to continue.', show: f.idErr),
        if (!f.step2) PrimaryBtn('Send OTP', onTap: send),
        if (f.step2) ...[
          const FieldLabel('One-time password'),
          GlassField(
            controller: f.code,
            focusNode: f.codeFocus,
            icon: 'lock',
            hint: 'Enter the 6-digit code',
            keyboard: TextInputType.number,
            formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
            autofill: const ['oneTimeCode'],
            onChanged: hideErr,
            onSubmit: reset ? null : verify,
          ),
          if (reset) ...[
            const FieldLabel('New password'),
            GlassField(controller: f.pw, icon: 'key', hint: 'At least 8 characters', obscure: true, autofill: const ['newPassword'], onChanged: hideErr),
            const FieldLabel('Confirm password'),
            GlassField(controller: f.conf, icon: 'key', hint: 'Type it again', obscure: true, autofill: const ['newPassword'], onChanged: hideErr, onSubmit: verify),
          ],
          ErrMsg(f.err, show: f.errOn),
          PrimaryBtn(reset ? 'Update password' : 'Verify and sign in', onTap: verify),
          f.left > 0
              ? LinkBtn(plain: 'Resend OTP in ${f.left}s', disabled: true)
              : LinkBtn(
                  bold: 'Resend OTP',
                  onTap: () async {
                    final v = f.id.text.trim();
                    if (!await sendOtp(v)) return;
                    f.startTimer();
                    s.toast('OTP resent to ${maskContact(v)}');
                  },
                ),
          LinkBtn(
            bold: 'Use a different username or email',
            top: 8,
            onTap: () {
              f.stopTimer();
              f.update(() => f.step2 = false);
              focusLater(f.idFocus);
            },
          ),
        ],
        if (root) LinkBtn(plain: 'Not your society? ', bold: 'Change', onTap: s.leave),
      ]),
    );
  }
}

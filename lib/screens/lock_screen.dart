import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_state.dart';
import '../core/styles.dart';
import '../theme/tokens.dart';
import '../widgets/app_icon.dart';
import '../widgets/bits.dart';
import '../widgets/box.dart';
import '../widgets/controls.dart';
import '../widgets/mesh_background.dart';
import '../widgets/pressable.dart';
import '../widgets/sheet.dart';

/// Covers the whole app while [AppState.locked]: the society's logo and a fingerprint / face check
/// (it opens by itself once per lock), or the password instead.
class LockScreen extends StatelessWidget {
  const LockScreen({super.key, required this.state});
  final AppState state;

  /// Its own background never pauses, so never makes a glass backdrop (the app's one keeps [AppState.frost]).
  static final _noFrost = ValueNotifier<Frost?>(null);

  @override
  Widget build(BuildContext context) {
    final s = state, c = context.tokens;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (c.dark || s.splash ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      // Opaque, above every route and sheet: nothing of the app shows through.
      child: ColoredBox(
        color: c.base,
        child: Material(
          type: MaterialType.transparency,
          child: Stack(fit: StackFit.expand, children: [
            MeshBackground(pause: const AlwaysStoppedAnimation(false), frost: _noFrost),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                child: Column(children: [
                  const Spacer(flex: 3),
                  const BrandLogo(height: 64, width: 220),
                  const SizedBox(height: 28),
                  Text('Unlock to continue', textAlign: TextAlign.center, style: Txt.display(c.ink)),
                  if (s.client != null) ...[
                    const SizedBox(height: 6),
                    Text(noOrphan(s.client!.name), textAlign: TextAlign.center, style: Txt.body(c.sub)),
                  ],
                  const Spacer(flex: 2),
                  Pressable(
                    onTap: s.unlock,
                    label: 'Unlock with fingerprint or face',
                    child: Orb(size: 88, child: AppIcon('finger', size: 40, color: c.primaryInk)),
                  ),
                  const SizedBox(height: 18),
                  Semantics(
                    liveRegion: true,
                    child: Text(noOrphan(s.lockMsg ?? 'Use your fingerprint, face or screen lock'), textAlign: TextAlign.center, style: Txt.sub(s.lockMsg == null ? c.sub : c.danger, w: w600)),
                  ),
                  // A cancel or a miss keeps the session: try again, or the phone's PIN; the password only if asked for.
                  if (s.lockMsg != null) ...[
                    const SizedBox(height: 22),
                    PrimaryBtn('Try again', onTap: s.unlock),
                    LinkBtn(bold: 'Use phone PIN', top: 16, onTap: () => s.unlock(pin: true)),
                  ],
                  const Spacer(flex: 3),
                  LinkBtn(bold: 'Use password instead', onTap: () => s.usePassword()),
                  const SizedBox(height: 8),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// After connecting a society without its own launcher icon: "Add (society) to your home screen?". Any close but Add
/// is "Not now"; it is asked only once.
Future<void> showShortcutOffer(BuildContext context, AppState s) async {
  var add = false;
  final name = s.client?.name ?? 'your society';
  await showGlassSheet(
    context,
    (ctx) => GlassSheet(step: false, children: [
      Padding(padding: const EdgeInsets.only(bottom: 18), child: Orb(size: 64, child: BrandLogo(height: 40, width: 40))),
      SheetHead('Add ${noOrphan(name)} to your home screen?', 'A shortcut with your society’s logo opens Infrasure straight away.'),
      PrimaryBtn('Add', onTap: () {
        add = true;
        Navigator.pop(ctx);
      }),
      LinkBtn(bold: 'Not now', top: 18, onTap: () => Navigator.pop(ctx)),
    ]),
  );
  await s.answerShortcut(add);
}

/// After the first sign-in: "Enable fingerprint / Face unlock?". Closing it any way but Enable means no
/// (Settings can turn it on later).
Future<void> showBioOffer(BuildContext context, AppState s) async {
  final c = s.client;
  await showGlassSheet(context, (_) => BioOfferSheet(state: s));
  if (!s.bioOn && s.client == c) await s.disableBio();
}

class BioOfferSheet extends StatefulWidget {
  const BioOfferSheet({super.key, required this.state});
  final AppState state;
  @override
  State<BioOfferSheet> createState() => _BioOfferSheetState();
}

class _BioOfferSheetState extends State<BioOfferSheet> {
  bool _failed = false, _checking = false;

  Future<void> _enable() async {
    if (_checking) return;
    setState(() => _checking = true);
    final ok = await widget.state.enableBio();
    if (!mounted) return;
    if (ok) {
      widget.state.toast('Biometric login is on');
      return Navigator.pop(context);
    }
    setState(() {
      _checking = false;
      _failed = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tokens;
    return GlassSheet(step: _failed, children: [
      const Padding(
        padding: EdgeInsets.only(bottom: 18),
        child: Row(children: [Ico('finger', size: 52), SizedBox(width: 10), Ico('face', size: 52)]),
      ),
      const SheetHead('Enable fingerprint / Face unlock?', 'Next time, sign in with your fingerprint, face or screen lock instead of a password or OTP. You can change this in Settings.'),
      if (_failed)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Text(noOrphan('Couldn’t confirm it’s you. Try again, or choose Not now.'), style: Txt.sub(c.danger, w: w600)),
        ),
      PrimaryBtn('Enable', onTap: _enable, disabled: _checking),
      LinkBtn(bold: 'Not now', top: 18, onTap: () => Navigator.pop(context)),
    ]);
  }
}

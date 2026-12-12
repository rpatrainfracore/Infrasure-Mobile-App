import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'palette.dart';
import 'tokens.dart';

/// A brand the app can wear: its logo, and optionally colours that override what the logo gives.
class BrandConfig {
  const BrandConfig({required this.name, required this.logoAsset, this.logoFile, this.primary, this.accent});
  final String name, logoAsset;

  /// A logo downloaded to this phone; worn in place of [logoAsset] when set.
  final String? logoFile;
  final Color? primary, accent;

  /// Names the logo image (its colours are cached under it).
  String get logoKey => logoFile ?? logoAsset;
  ImageProvider get logo => logoFile != null ? FileImage(File(logoFile!)) : AssetImage(logoAsset);
  Future<Uint8List> logoBytes() async {
    if (logoFile != null) return File(logoFile!).readAsBytes();
    final d = await rootBundle.load(logoAsset);
    return d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes);
  }
}

/// The default brand, worn until a society is connected.
const infrasure = BrandConfig(name: 'Infrasure', logoAsset: 'assets/branding/logo_twotone.png');

/// Infrasure's navy and orange: used until a logo is read, or when reading it fails.
const defaultPrimary = Color(0xFF22344B), defaultAccent = Color(0xFFD35400);

/// A logo's two seed colours from its straight RGBA pixels, as ARGB ints: the most common colour, then the most
/// common one clearly unlike it; the more colourful of the two is the accent (second). Skips see-through and
/// near-white pixels. Holds one colour for a one-colour logo, none for a blank one. Runs in an isolate.
List<int> logoSeeds(Uint8List rgba) {
  final exact = <int, int>{};
  for (var i = 0; i + 3 < rgba.length; i += 4) {
    final r = rgba[i], g = rgba[i + 1], b = rgba[i + 2];
    if (rgba[i + 3] < 0xF0 || (r > 240 && g > 240 && b > 240)) continue;
    final c = r << 16 | g << 8 | b;
    exact[c] = (exact[c] ?? 0) + 1;
  }
  // Group near colours (4 bits a channel); a group's colour is its most common exact one.
  final total = <int, int>{}, best = <int, int>{};
  exact.forEach((c, n) {
    final k = (c >> 20 & 15) << 8 | (c >> 12 & 15) << 4 | (c >> 4 & 15);
    total[k] = (total[k] ?? 0) + n;
    if ((exact[best[k]] ?? 0) < n) best[k] = c;
  });
  final groups = total.keys.toList()..sort((a, b) => total[b]!.compareTo(total[a]!));
  double far(int a, int b) {
    double d(int s) => ((a >> s & 255) - (b >> s & 255)).toDouble();
    return d(16) * d(16) + d(8) * d(8) + d(0) * d(0);
  }

  final picks = <int>[];
  for (final k in groups) {
    final c = best[k]!;
    if (picks.every((p) => far(p, c) > 96 * 96)) picks.add(c);
    if (picks.length == 2) break;
  }
  int chroma(int c) {
    final ch = [c >> 16 & 255, c >> 8 & 255, c & 255];
    return ch.reduce((a, b) => a > b ? a : b) - ch.reduce((a, b) => a < b ? a : b);
  }

  if (picks.length == 2 && chroma(picks[0]) > chroma(picks[1])) picks.setAll(0, [picks[1], picks[0]]);
  return [for (final c in picks) 0xFF000000 | c];
}

/// True when a logo brings its own background (under a quarter of its pixels see-through): a tile or badge such
/// as an app icon. It is shown as it is in dark mode; the dark-mode filter is only for marks on a clear background.
bool solidLogo(Uint8List rgba) {
  var clear = 0;
  for (var i = 3; i < rgba.length; i += 4) {
    if (rgba[i] < 16) clear++;
  }
  return clear * 4 < rgba.length ~/ 4;
}

(List<int>, bool) _logoFacts(Uint8List rgba) => (logoSeeds(rgba), solidLogo(rgba));

/// Reads a logo's pixels (at most 512 wide) from its encoded [bytes], off the UI isolate: its seed colours, and
/// whether it is [solidLogo].
Future<(List<int>, bool)> readLogoSeeds(Uint8List bytes) async {
  final buf = await ui.ImmutableBuffer.fromUint8List(bytes);
  final desc = await ui.ImageDescriptor.encoded(buf);
  final codec = await desc.instantiateCodec(targetWidth: desc.width > 512 ? 512 : null);
  final img = (await codec.getNextFrame()).image;
  final px = await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  img.dispose();
  codec.dispose();
  desc.dispose();
  buf.dispose();
  return compute(_logoFacts, px!.buffer.asUint8List());
}

/// The brand the app wears now (the connected society's), and palettes for any brand.
/// A logo's colours are read once, off the UI isolate, and kept in shared preferences.
class BrandController extends ChangeNotifier {
  BrandController([this._prefs]);
  final SharedPreferences? _prefs;
  BrandConfig brand = infrasure;

  static const _seedKey = 'brand.seeds.', _solidKey = 'brand.solid.';
  final _seeds = <String, List<int>>{}; // logo key -> its seed colours
  final _solid = <String, bool>{}; // logo key -> solidLogo
  final _reading = <String, Future<void>>{};
  final _palettes = <(String, int?, int?), BrandPalette>{}; // one instance per look, so widgets can compare them

  /// Every cached logo colour, before the first frame.
  static Future<BrandController> load() async {
    final prefs = await SharedPreferences.getInstance();
    final c = BrandController(prefs);
    for (final k in prefs.getKeys()) {
      if (k.startsWith(_seedKey)) c._seeds[k.substring(_seedKey.length)] = prefs.getString(k)!.split(',').map(int.parse).toList();
      if (k.startsWith(_solidKey)) c._solid[k.substring(_solidKey.length)] = prefs.getBool(k) ?? false;
    }
    return c;
  }

  /// [b]'s palette: its overrides, else its logo's colours, else Infrasure's until the logo is read.
  BrandPalette paletteFor(BrandConfig b) => _palettes.putIfAbsent((b.logoKey, b.primary?.toARGB32(), b.accent?.toARGB32()), () {
        final s = _seeds[b.logoKey] ?? const [];
        return BrandPalette(b.primary ?? (s.isNotEmpty ? Color(s[0]) : defaultPrimary), b.accent ?? (s.length > 1 ? Color(s[1]) : defaultAccent));
      });
  BrandPalette get palette => paletteFor(brand);

  /// [b]'s logo has its own background, so it keeps its colours on dark. Not read yet: a downloaded logo is taken as
  /// solid (recolouring an unknown logo can blank it out), a bundled one as a two-tone mark.
  bool isSolid(BrandConfig b) => _solid[b.logoKey] ?? b.logoFile != null;
  AppTokens tokens(Brightness b) => b == Brightness.dark ? palette.dark : palette.light;

  /// Reads [b]'s logo colours if not known yet, then repaints whatever shows that logo.
  Future<void> ensure(BrandConfig b) => _seeds.containsKey(b.logoKey) ? Future.value() : _reading.putIfAbsent(b.logoKey, () => _read(b));

  Future<void> _read(BrandConfig b) async {
    final asset = b.logoKey;
    try {
      final (s, solid) = await readLogoSeeds(await b.logoBytes());
      _seeds[asset] = s;
      _solid[asset] = solid;
      await _prefs?.setBool('$_solidKey$asset', solid);
      _palettes.removeWhere((k, _) => k.$1 == asset);
      await _prefs?.setString('$_seedKey$asset', s.join(','));
      notifyListeners();
    } catch (e) {
      debugPrint('Brand colours: could not read $asset: $e'); // the defaults stay
    } finally {
      _reading.remove(asset);
    }
  }

  /// Wear [b]: read its logo first if needed, then switch (the theme animates).
  Future<void> select(BrandConfig b) async {
    await ensure(b);
    if (brand.name == b.name && brand.logoKey == b.logoKey) return;
    brand = b;
    notifyListeners();
  }
}

/// Gives the tree the [BrandController]; dependents rebuild when the brand changes.
class BrandScope extends InheritedNotifier<BrandController> {
  const BrandScope({super.key, required BrandController controller, required super.child}) : super(notifier: controller);
  static BrandController of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<BrandScope>()!.notifier!;
}

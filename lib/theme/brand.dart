import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'palette.dart';
import 'tokens.dart';

/// A brand the app can wear: its logo, whose colours make the theme. A society's logo is the one its ERP serves
/// ([logoFile], downloaded); without one, Infrasure's ([logoAsset]).
class BrandConfig {
  const BrandConfig({required this.name, required this.logoAsset, this.logoFile});
  final String name, logoAsset;

  /// A logo downloaded to this phone; worn in place of [logoAsset] when set.
  final String? logoFile;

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

/// The accent for a one-colour brand: its colour, brighter and more saturated.
Color accentFor(Color p) {
  final h = HSLColor.fromColor(p);
  return h.withSaturation(h.saturation < .5 ? .5 : h.saturation).withLightness(.46).toColor();
}

/// A logo's two seed colours from its straight RGBA pixels, as ARGB ints: the most common colour, then the most
/// common one clearly unlike it; the more colourful of the two is the accent (second). Skips see-through and
/// near-white pixels. With [width] (the image's, for a tile logo) it also skips pixels within 3px of a light one:
/// the soft edges of a white mark on the tile are blends, not brand colours. Holds one colour for a one-colour
/// logo, none for a blank one. Runs in an isolate.
List<int> logoSeeds(Uint8List rgba, {int width = 0}) {
  bool light(int i) => i >= 0 && i + 2 < rgba.length && rgba[i] > 200 && rgba[i + 1] > 200 && rgba[i + 2] > 200;
  final exact = <int, int>{};
  for (var i = 0; i + 3 < rgba.length; i += 4) {
    final r = rgba[i], g = rgba[i + 1], b = rgba[i + 2];
    if (rgba[i + 3] < 0xF0 || (r > 240 && g > 240 && b > 240)) continue;
    if (width > 0 && [-3, 3].any((d) => light(i + d * 4) || light(i + d * width * 4))) continue;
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

(List<int>, bool) _logoFacts((Uint8List, int) px) {
  final (rgba, width) = px;
  final solid = solidLogo(rgba);
  // A tile's brand colours are its background, away from its mark's edges.
  final seeds = solid ? logoSeeds(rgba, width: width) : const <int>[];
  return (seeds.isNotEmpty ? seeds : logoSeeds(rgba), solid);
}

/// Reads a logo's pixels (at most 512 wide) from its encoded [bytes], off the UI isolate: its seed colours, and
/// whether it is [solidLogo].
Future<(List<int>, bool)> readLogoSeeds(Uint8List bytes) async {
  final buf = await ui.ImmutableBuffer.fromUint8List(bytes);
  final desc = await ui.ImageDescriptor.encoded(buf);
  final codec = await desc.instantiateCodec(targetWidth: desc.width > 512 ? 512 : null);
  final img = (await codec.getNextFrame()).image;
  final px = await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  final width = img.width;
  img.dispose();
  codec.dispose();
  desc.dispose();
  buf.dispose();
  return compute(_logoFacts, (px!.buffer.asUint8List(), width));
}

/// The brand the app wears now (the connected society's), and palettes for any brand.
/// A logo's colours are read once, off the UI isolate, and kept in shared preferences.
class BrandController extends ChangeNotifier {
  BrandController([this._prefs]);
  final SharedPreferences? _prefs;
  BrandConfig brand = infrasure;

  // v2: tile logos read without their mark's edges; the first version's (wrong) colours are dropped.
  static const _seedKey = 'brand.seeds2.', _solidKey = 'brand.solid2.', _oldKeys = ['brand.seeds.', 'brand.solid.'];
  final _seeds = <String, List<int>>{}; // logo key -> its seed colours
  final _solid = <String, bool>{}; // logo key -> solidLogo
  final _reading = <String, Future<void>>{};
  final _palettes = <String, BrandPalette>{}; // one instance per logo, so widgets can compare them

  /// Every cached logo colour, before the first frame.
  static Future<BrandController> load() async {
    final prefs = await SharedPreferences.getInstance();
    final c = BrandController(prefs);
    for (final k in prefs.getKeys().where((k) => _oldKeys.any(k.startsWith)).toList()) {
      await prefs.remove(k);
    }
    for (final k in prefs.getKeys()) {
      if (k.startsWith(_seedKey)) c._seeds[k.substring(_seedKey.length)] = prefs.getString(k)!.split(',').map(int.parse).toList();
      if (k.startsWith(_solidKey)) c._solid[k.substring(_solidKey.length)] = prefs.getBool(k) ?? false;
    }
    return c;
  }

  /// [b]'s palette: its logo's colours, else Infrasure's until the logo is read.
  BrandPalette paletteFor(BrandConfig b) => _palettes.putIfAbsent(b.logoKey, () {
        final s = _seeds[b.logoKey] ?? const [];
        final p = s.isNotEmpty ? Color(s[0]) : defaultPrimary;
        // A one-colour logo gets a brighter accent in its own hue, not Infrasure's orange.
        return BrandPalette(p, s.length > 1 ? Color(s[1]) : (s.isNotEmpty ? accentFor(p) : defaultAccent));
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
      _palettes.remove(asset);
      await _prefs?.setString('$_seedKey$asset', s.join(','));
      notifyListeners();
    } catch (e) {
      debugPrint('Brand colours: could not read $asset: $e'); // the defaults stay
    } finally {
      _reading.remove(asset);
    }
  }

  /// Drops what was read from [b]'s logo (leaving its society): its colours are not kept for anyone else.
  Future<void> forget(BrandConfig b) async {
    if (b.logoFile == null) return; // Infrasure's own stays
    _seeds.remove(b.logoKey);
    _solid.remove(b.logoKey);
    _palettes.remove(b.logoKey);
    await _prefs?.remove('$_seedKey${b.logoKey}');
    await _prefs?.remove('$_solidKey${b.logoKey}');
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

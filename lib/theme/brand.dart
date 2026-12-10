import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'palette.dart';
import 'tokens.dart';

/// A brand the app can wear: its logo, and optionally colours that override what the logo gives.
class BrandConfig {
  const BrandConfig({required this.name, required this.logoAsset, this.primary, this.accent});
  final String name, logoAsset;
  final Color? primary, accent;
}

const infrasure = BrandConfig(name: 'Infrasure', logoAsset: 'assets/branding/logo_twotone.png');

/// Every brand the app knows. Add one here (and its logo under assets/branding/) to use it.
const brands = [
  infrasure,
  BrandConfig(name: 'Green Meadows', logoAsset: 'assets/branding/demo/green_meadows.png'),
  BrandConfig(name: 'Lakeview', logoAsset: 'assets/branding/demo/lakeview.png'),
];

BrandConfig brandNamed(String? name) => brands.firstWhere((b) => b.name == name, orElse: () => infrasure);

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

/// Reads [asset]'s pixels (at most 512 wide) and finds its seeds off the UI isolate.
Future<List<int>> readLogoSeeds(String asset) async {
  final data = await rootBundle.load(asset);
  final buf = await ui.ImmutableBuffer.fromUint8List(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
  final desc = await ui.ImageDescriptor.encoded(buf);
  final codec = await desc.instantiateCodec(targetWidth: desc.width > 512 ? 512 : null);
  final img = (await codec.getNextFrame()).image;
  final px = await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  img.dispose();
  codec.dispose();
  desc.dispose();
  buf.dispose();
  return compute(logoSeeds, px!.buffer.asUint8List());
}

/// The brand the app wears now, and each brand's palette. Logo colours are read once and kept in
/// shared preferences; the chosen brand is kept there too.
class BrandController extends ChangeNotifier {
  BrandController([this._prefs]);
  final SharedPreferences? _prefs;
  final _palettes = <String, BrandPalette>{};
  BrandConfig brand = infrasure;

  static const _brandKey = 'brand', _seedKey = 'brand.seeds.';

  /// The saved brand and every cached palette, before the first frame.
  static Future<BrandController> load() async {
    final prefs = await SharedPreferences.getInstance();
    final c = BrandController(prefs)..brand = brandNamed(prefs.getString(_brandKey));
    for (final b in brands) {
      final s = prefs.getString('$_seedKey${b.logoAsset}')?.split(',').map(int.parse).toList();
      if (s != null) c._palettes[b.name] = _paletteFrom(b, s);
    }
    return c;
  }

  static BrandPalette _paletteFrom(BrandConfig b, List<int> seeds) => BrandPalette(
        b.primary ?? (seeds.isNotEmpty ? Color(seeds[0]) : defaultPrimary),
        b.accent ?? (seeds.length > 1 ? Color(seeds[1]) : defaultAccent),
      );

  /// [b]'s palette; the defaults until its logo has been read.
  BrandPalette paletteFor(BrandConfig b) => _palettes[b.name] ?? _paletteFrom(b, const []);
  BrandPalette get palette => paletteFor(brand);
  AppTokens tokens(Brightness b) => b == Brightness.dark ? palette.dark : palette.light;

  /// Reads the logos not read yet (first launch), then repaints if the current brand changed colour.
  Future<void> warm() async {
    var changed = false;
    for (final b in brands) {
      if (_palettes.containsKey(b.name)) continue;
      changed |= await _read(b) && b == brand;
    }
    if (changed) notifyListeners();
  }

  Future<bool> _read(BrandConfig b) async {
    try {
      final s = await readLogoSeeds(b.logoAsset);
      _palettes[b.name] = _paletteFrom(b, s);
      await _prefs?.setString('$_seedKey${b.logoAsset}', s.join(','));
      return true;
    } catch (e) {
      debugPrint('Brand colours: could not read ${b.logoAsset}: $e'); // the defaults stay
      return false;
    }
  }

  /// Wear [b]: read its logo if needed, then switch (the theme animates) and remember it.
  Future<void> select(BrandConfig b) async {
    if (!_palettes.containsKey(b.name)) await _read(b);
    if (brand == b) return;
    brand = b;
    notifyListeners();
    await _prefs?.setString(_brandKey, b.name);
  }
}

/// Gives the tree the [BrandController]; dependents rebuild when the brand changes.
class BrandScope extends InheritedNotifier<BrandController> {
  const BrandScope({super.key, required BrandController controller, required super.child}) : super(notifier: controller);
  static BrandController of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<BrandScope>()!.notifier!;
}

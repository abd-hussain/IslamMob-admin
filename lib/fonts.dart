import 'package:flutter/services.dart';

/// Noto Sans Arabic ships in assets/fonts/ alongside the SDK's Roboto files
/// copied by scripts.sh. Every page uses this fallback for Arabic.
const arabicFamily = 'PanelArabic';

/// The family a file in `assets/fonts/` belongs to, or null for other files.
String? fontFamilyOf(String asset) {
  if (!asset.startsWith('assets/fonts/') || !asset.endsWith('.ttf')) {
    return null;
  }
  return asset.contains('Arabic') ? arabicFamily : 'Roboto';
}

Future<void> loadPanelFonts(AssetBundle bundle) async {
  final manifest = await AssetManifest.loadFromAssetBundle(bundle);
  final families = <String, FontLoader>{};
  for (final asset in manifest.listAssets()) {
    final family = fontFamilyOf(asset);
    if (family == null) continue;
    families
        .putIfAbsent(family, () => FontLoader(family))
        .addFont(bundle.load(asset));
  }
  for (final loader in families.values) {
    await loader.load();
  }
}

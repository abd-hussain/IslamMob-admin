import 'package:flutter/services.dart';

/// Flutter draws its own letters and would fetch them from Google. These come
/// with the panel instead: `./scripts.sh` puts the files in `assets/fonts/`.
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

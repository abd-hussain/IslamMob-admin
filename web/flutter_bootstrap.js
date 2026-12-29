{{flutter_js}}
{{flutter_build_config}}

// Nothing may load from Google: the drawing engine and the fonts come from this
// panel's own address. No service worker, so an old build is never reused.
_flutter.loader.load({
  config: {
    canvasKitBaseUrl: "canvaskit/",
    fontFallbackBaseUrl: "fonts-fallback/",
  },
});

import 'dart:js_interop';

@JS('auryelPixel.load')
external void _load(JSString pixelId, JSString? fbclid, JSNumber? clickedAtMs);

@JS('auryelPixel.track')
external void _track(JSString name, JSBoolean custom);

@JS('auryelPixel.revoke')
external void _revoke();

/// Charge le pixel (APRÈS accord uniquement). Ne lève jamais.
void metaPixelLoad(String pixelId, {String? fbclid, int? clickedAtMs}) {
  try {
    _load(pixelId.toJS, fbclid?.toJS, clickedAtMs?.toJS);
  } catch (_) {
    // meta-pixel.js absent ou bloqué (bloqueur de pub) : aucune mesure.
  }
}

void metaPixelTrack(String name, {bool custom = false}) {
  try {
    _track(name.toJS, custom.toJS);
  } catch (_) {}
}

void metaPixelRevoke() {
  try {
    _revoke();
  } catch (_) {}
}

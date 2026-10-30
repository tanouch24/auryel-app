// Pont vers le pixel Meta de la version web (`web/meta-pixel.js`).
// Mobile : rien (import conditionnel, aucune dépendance web).
export 'meta_pixel_stub.dart'
    if (dart.library.js_interop) 'meta_pixel_web.dart';

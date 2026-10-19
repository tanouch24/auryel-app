/* Service worker des notifications web Auryel (Firebase Cloud Messaging).
 *
 * - Affiche les messages reçus quand l'app n'est pas au premier plan.
 * - Au clic : focalise l'onglet Auryel déjà ouvert et lui transmet la
 *   notification (même routage que sur mobile), sinon ouvre l'app sur
 *   /?notif=<type>&… (lu au démarrage).
 * - Sans configuration (firebase-config.js à null) : rien ne se passe.
 */

// Enregistré AVANT Firebase : notre gestion du clic passe en premier.
self.addEventListener('notificationclick', function (event) {
  event.notification.close();
  event.stopImmediatePropagation();
  var raw = event.notification.data || {};
  var msg = raw.FCM_MSG || null;
  var data = {};
  var src = (msg && msg.data) ? msg.data : (msg ? {} : raw);
  Object.keys(src).forEach(function (k) { data[k] = src[k]; });
  // Lien envoyé par le serveur (bloc webpush) : /?notif=<type>.
  var link = msg && ((msg.fcmOptions && msg.fcmOptions.link) ||
                     (msg.fcm_options && msg.fcm_options.link));
  if (!data.type && link) {
    try { data.type = new URL(link).searchParams.get('notif') || ''; } catch (_) {}
  }
  var keys = ['type', 'advisor', 'consultation_id', 'content_id'];
  var params = new URLSearchParams();
  var payload = {};
  keys.forEach(function (k) {
    if (data[k]) {
      params.set(k === 'type' ? 'notif' : 'notif_' + k, String(data[k]));
      payload[k] = String(data[k]);
    }
  });
  var scope = self.registration.scope.replace(/firebase-cloud-messaging-push-scope\/?$/, '');
  var origin = new URL(scope).origin + '/';
  var target = origin + (params.toString() ? '?' + params.toString() : '');
  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then(function (list) {
      for (var i = 0; i < list.length; i++) {
        var c = list[i];
        if (c.url.indexOf(origin) === 0 && 'focus' in c) {
          c.postMessage({ auryelNotification: payload });
          return c.focus();
        }
      }
      return clients.openWindow(target);
    })
  );
});

try {
  importScripts('firebase-config.js');
} catch (e) {
  self.AURYEL_FIREBASE_CONFIG = null;
}

if (self.AURYEL_FIREBASE_CONFIG) {
  importScripts('https://www.gstatic.com/firebasejs/12.18.0/firebase-app-compat.js');
  importScripts('https://www.gstatic.com/firebasejs/12.18.0/firebase-messaging-compat.js');
  firebase.initializeApp(self.AURYEL_FIREBASE_CONFIG);
  var messaging = firebase.messaging();
  // Messages « data » seuls : Firebase n'affiche rien tout seul.
  messaging.onBackgroundMessage(function (payload) {
    if (payload.notification) return; // déjà affiché par Firebase
    var d = payload.data || {};
    return self.registration.showNotification(d.title || 'Auryel', {
      body: d.body || '',
      icon: 'icons/Icon-192.png',
      badge: 'icons/Icon-192.png',
      data: d,
      tag: d.type || 'auryel',
    });
  });
}

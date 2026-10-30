// Pixel Meta de la version web (30/10/2026). RIEN n'est chargé ni déposé tant
// que l'app n'appelle pas auryelPixel.load(), c'est-à-dire après « Accepter »
// sur l'écran « Aide-nous à faire connaître Auryel » (révocable dans Profil ›
// Confidentialité). Événements sans donnée personnelle.
(function () {
  var loaded = false;
  var DAY_S = 86400;

  function setCookie(name, value, maxAge) {
    document.cookie = name + '=' + value + '; max-age=' + maxAge +
      '; path=/; SameSite=Lax; Secure';
  }

  function dropCookie(name) {
    document.cookie = name + '=; max-age=0; path=/';
    document.cookie = name + '=; max-age=0; path=/; domain=.auryelvoyance.com';
  }

  window.auryelPixel = {
    // fbclid : identifiant du clic de la pub, gardé depuis l'arrivée (le
    // lien a déjà été nettoyé), remis à Meta sous la forme du cookie _fbc.
    load: function (pixelId, fbclid, clickedAtMs) {
      if (loaded) {
        window.fbq('consent', 'grant');
        return;
      }
      loaded = true;
      if (fbclid && document.cookie.indexOf('_fbc=') < 0) {
        setCookie('_fbc', 'fb.1.' + (clickedAtMs || Date.now()) + '.' + fbclid,
          90 * DAY_S);
      }
      !function (f, b, e, v, n, t, s) {
        if (f.fbq) return; n = f.fbq = function () {
          n.callMethod ? n.callMethod.apply(n, arguments) : n.queue.push(arguments);
        };
        if (!f._fbq) f._fbq = n; n.push = n; n.loaded = !0; n.version = '2.0';
        n.queue = []; t = b.createElement(e); t.async = !0; t.src = v;
        s = b.getElementsByTagName(e)[0]; s.parentNode.insertBefore(t, s);
      }(window, document, 'script', 'https://connect.facebook.net/en_US/fbevents.js');
      window.fbq('consent', 'grant');
      window.fbq('init', pixelId);
      window.fbq('track', 'PageView');
    },
    track: function (name, custom) {
      if (!loaded) return;
      window.fbq(custom ? 'trackCustom' : 'track', name);
    },
    // Refus ou retrait : plus aucun envoi, cookies Meta effacés.
    revoke: function () {
      if (loaded) window.fbq('consent', 'revoke');
      dropCookie('_fbp');
      dropCookie('_fbc');
    }
  };
})();

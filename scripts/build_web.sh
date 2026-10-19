#!/bin/sh
# Construit la version web (app.auryelvoyance.com) avec la config Firebase web
# (identifiants publics) et l'API de prod, puis copie le résultat dans
# ~/Developer/auryel-release/web/auryel-web (dossier à glisser dans Netlify).
set -e
cd "$(dirname "$0")/.."
flutter build web --release \
  --dart-define=AURYEL_API_BASE_URL=https://web-production-93330.up.railway.app \
  --dart-define=FIREBASE_WEB_API_KEY=AIzaSyDMgO0WGmUXN8q3LhvDvJWCSiNtfXKPzic \
  --dart-define=FIREBASE_WEB_APP_ID=1:458827194046:web:6ec269df3405fc6ffc48ef \
  --dart-define=FIREBASE_WEB_MESSAGING_SENDER_ID=458827194046 \
  --dart-define=FIREBASE_WEB_PROJECT_ID=auryel-f9e40 \
  --dart-define=FIREBASE_WEB_VAPID_KEY=BIGYKJycGxg4bA554gEHdpJf_S9gR2ragXfC5P85-ivjiw9t3YX07GwwKaCv-cfun69ojUEemVj7bbRv3vp6JLE
# Chargement plus léger : la police Phosphor « Duotone » (≈ 550 Ko) n'est
# utilisée nulle part ; Flutter web télécharge pourtant toutes les polices du
# FontManifest au démarrage. Retirée seulement si aucun code ne s'en sert.
if ! grep -rqE "PhosphorIconsDuotone|PhosphorDuotone" lib; then
  python3 - build/web/assets/FontManifest.json <<'PY'
import json, sys
path = sys.argv[1]
fonts = json.load(open(path))
kept = [f for f in fonts if not f.get("family", "").endswith("PhosphorDuotone")]
if len(kept) != len(fonts):
    json.dump(kept, open(path, "w"), separators=(",", ":"))
PY
  rm -f build/web/assets/packages/phosphor_icons/lib/fonts/Phosphor-Duotone.ttf
fi
rm -rf ~/Developer/auryel-release/web/auryel-web
mkdir -p ~/Developer/auryel-release/web
cp -R build/web ~/Developer/auryel-release/web/auryel-web
echo "Prêt : ~/Developer/auryel-release/web/auryel-web"

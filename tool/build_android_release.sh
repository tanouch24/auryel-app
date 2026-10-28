#!/usr/bin/env bash
# Construit l'AAB Google Play AVEC la mesure Meta (App ID + Client Token),
# puis vérifie que les deux sont bien dedans avant de copier l'AAB dans
# ~/Developer/auryel-release/. Sans ça, l'appli publiée n'envoie rien à Meta
# (constaté le 28/10 : aucune version 1.1.x n'avait les --dart-define).
#
# Les valeurs viennent de ~/.auryel_meta_app_id et ~/.auryel_meta_client_token
# (chmod 600, hors dépôt). Le Client Token n'est jamais affiché.
set -euo pipefail

API_URL="https://web-production-93330.up.railway.app"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RELEASE_DIR="$HOME/Developer/auryel-release"
ID_FILE="$HOME/.auryel_meta_app_id"
TOKEN_FILE="$HOME/.auryel_meta_client_token"

for f in "$ID_FILE" "$TOKEN_FILE" "$ROOT/android/app/google-services.json"; do
  [ -s "$f" ] || { echo "Manquant : $f" >&2; exit 1; }
done
META_APP_ID="$(tr -d '[:space:]' < "$ID_FILE")"
META_CLIENT_TOKEN="$(tr -d '[:space:]' < "$TOKEN_FILE")"

# Côté Android (manifeste) : android/meta.properties, régénéré à chaque build.
(umask 077; printf 'metaAppId=%s\nmetaClientToken=%s\n' "$META_APP_ID" \
  "$META_CLIENT_TOKEN" > "$ROOT/android/meta.properties")

cd "$ROOT"
VERSION="$(grep '^version:' pubspec.yaml | awk '{print $2}')"
flutter build appbundle --release \
  --dart-define=AURYEL_API_BASE_URL="$API_URL" \
  --dart-define=AURYEL_META_APP_ID="$META_APP_ID" \
  --dart-define=AURYEL_META_CLIENT_TOKEN="$META_CLIENT_TOKEN"

AAB="$ROOT/build/app/outputs/bundle/release/app-release.aab"
CHECK="$(mktemp -d)"
trap 'rm -rf "$CHECK"' EXIT
unzip -q -o "$AAB" base/lib/arm64-v8a/libapp.so base/manifest/AndroidManifest.xml -d "$CHECK"
LIB="$CHECK/base/lib/arm64-v8a/libapp.so"
MANIFEST="$CHECK/base/manifest/AndroidManifest.xml"
ok=1
LC_ALL=C grep -aqF "$META_APP_ID" "$LIB" || { echo "KO : App ID absent du code Dart" >&2; ok=0; }
LC_ALL=C grep -aqF "$META_CLIENT_TOKEN" "$LIB" || { echo "KO : Client Token absent du code Dart" >&2; ok=0; }
LC_ALL=C grep -aqF "$META_APP_ID" "$MANIFEST" || { echo "KO : App ID absent du manifeste" >&2; ok=0; }
LC_ALL=C grep -aqF "$API_URL" "$LIB" || { echo "KO : adresse du serveur absente" >&2; ok=0; }
[ "$ok" = 1 ] || exit 1

cp "$AAB" "$RELEASE_DIR/auryel-$VERSION.aab"
echo "OK : Meta et serveur présents. AAB prêt : $RELEASE_DIR/auryel-$VERSION.aab"

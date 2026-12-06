#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Compila el Frontend PWA Astro y lo despliega en Firebase Hosting (Plan Spark $0)
# con rewrites same-origin hacia Cloud Run (lmu-paddock-gateway).
#
# Uso:
#   PROJECT_ID="mi-proyecto-gcp" ./deploy/gcp/deploy_frontend_firebase.sh
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
FRONTEND_DIR="$ROOT_DIR/frontend/paddock-dashboard"

PROJECT_ID="${PROJECT_ID:-$(gcloud config get-value project 2>/dev/null || true)}"
export PUBLIC_BACKEND_URL="${PUBLIC_BACKEND_URL:-same-origin}"

if [ -z "$PROJECT_ID" ]; then
    echo "ERROR: Define PROJECT_ID para desplegar Firebase Hosting."
    exit 1
fi

if command -v pnpm >/dev/null 2>&1; then
    PNPM_BIN=(pnpm)
else
    PNPM_BIN=(npx --yes pnpm)
fi

if command -v firebase >/dev/null 2>&1; then
    FIREBASE_BIN=(firebase)
else
    FIREBASE_BIN=(npx --yes firebase-tools)
fi

echo "=== [1/2] Compilando PWA Astro con PUBLIC_BACKEND_URL=$PUBLIC_BACKEND_URL ==="
"${PNPM_BIN[@]}" --dir "$FRONTEND_DIR" install --frozen-lockfile
"${PNPM_BIN[@]}" --dir "$FRONTEND_DIR" run build

echo "=== [2/2] Copiando dist/ a deploy/gcp/public y desplegando en Firebase Hosting (proyecto: $PROJECT_ID) ==="
rm -rf "$SCRIPT_DIR/public"
cp -r "$FRONTEND_DIR/dist" "$SCRIPT_DIR/public"
cd "$SCRIPT_DIR"
"${FIREBASE_BIN[@]}" deploy --only hosting --project "$PROJECT_ID"

#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Compila y sube el Frontend PWA (Astro + React + DuckDB-Wasm) a Amazon S3
# e invalida Amazon CloudFront (Always Free: 1 TB/mes, 10M req/mes).
#
# Uso:
#   S3_BUCKET="mi-bucket-lmu" \
#   CLOUDFRONT_DISTRIBUTION_ID="E123456789" \
#   PUBLIC_BACKEND_URL="same-origin" \
#   ./deploy/aws/deploy_frontend_s3.sh
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
FRONTEND_DIR="$ROOT_DIR/frontend/paddock-dashboard"
DIST_DIR="$FRONTEND_DIR/dist"

S3_BUCKET="${S3_BUCKET:-}"
CLOUDFRONT_DISTRIBUTION_ID="${CLOUDFRONT_DISTRIBUTION_ID:-}"
AWS_REGION="${AWS_REGION:-us-east-1}"
export PUBLIC_BACKEND_URL="${PUBLIC_BACKEND_URL:-same-origin}"

if [ -z "$S3_BUCKET" ]; then
    echo "ERROR: Debes definir S3_BUCKET. Ejemplo:"
    echo "  S3_BUCKET=lmu-paddock-pwa PUBLIC_BACKEND_URL=same-origin $0"
    exit 1
fi

echo "=== [1/4] Compilando PWA Astro con PUBLIC_BACKEND_URL=$PUBLIC_BACKEND_URL ==="
pnpm --dir "$FRONTEND_DIR" install --frozen-lockfile
pnpm --dir "$FRONTEND_DIR" run build

echo "=== [2/4] Sincronizando assets inmutables (_astro, cars, data) a s3://$S3_BUCKET ==="
for dir in "_astro" "cars" "data"; do
    if [ -d "$DIST_DIR/$dir" ]; then
        aws s3 sync "$DIST_DIR/$dir" "s3://$S3_BUCKET/$dir" \
            --region "$AWS_REGION" \
            --delete \
            --cache-control "public, max-age=31536000, immutable"
    fi
done

echo "=== [3/4] Subiendo HTML y Service Worker (/sw.js sin caché agresiva) ==="
aws s3 sync "$DIST_DIR" "s3://$S3_BUCKET" \
    --region "$AWS_REGION" \
    --exclude "_astro/*" \
    --exclude "cars/*" \
    --exclude "data/*" \
    --exclude "sw.js" \
    --delete \
    --cache-control "public, max-age=300"

if [ -f "$DIST_DIR/sw.js" ]; then
    aws s3 cp "$DIST_DIR/sw.js" "s3://$S3_BUCKET/sw.js" \
        --region "$AWS_REGION" \
        --content-type "application/javascript" \
        --cache-control "public, max-age=0, must-revalidate"
fi

if [ -n "$CLOUDFRONT_DISTRIBUTION_ID" ]; then
    echo "=== [4/4] Invalidando caché en CloudFront ($CLOUDFRONT_DISTRIBUTION_ID) ==="
    aws cloudfront create-invalidation \
        --distribution-id "$CLOUDFRONT_DISTRIBUTION_ID" \
        --paths "/index.html" "/sw.js" "/*" >/dev/null
    echo "[+] Invalidación enviada."
else
    echo "=== [4/4] CLOUDFRONT_DISTRIBUTION_ID no definido; omitiendo invalidación ==="
fi

echo "[OK] Frontend desplegado en S3."

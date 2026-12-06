#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Despliegue en Google Cloud Run (Always Free Permanente — $0 USD)
# Topología Opción B: 5 Microservicios Independientes + API Gateway
#
# Cuota Always Free de Cloud Run (Tier 1 US):
#   - 2,000,000 peticiones/mes
#   - 180,000 vCPU-segundos/mes
#   - 360,000 GiB-segundos/mes
#   - Artifact Registry: 0.5 GB Always Free (con cleanup policy keepCount=2)
#
# Uso:
#   PROJECT_ID="mi-proyecto-gcp" \
#   REGION="us-central1" \
#   REDIS_URL="rediss://default:token@host.upstash.io:6379" \
#   ./deploy/gcp/deploy_cloud_run_microservices.sh
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
BACKEND_DIR="$ROOT_DIR/backend"

PROJECT_ID="${PROJECT_ID:-$(gcloud config get-value project 2>/dev/null || true)}"
REGION="${REGION:-us-central1}"
REPO_NAME="${REPO_NAME:-lmu-paddock}"
REDIS_URL="${REDIS_URL:-}"

if [ -z "$PROJECT_ID" ]; then
    echo "ERROR: Define PROJECT_ID o ejecuta 'gcloud config set project <TU_PROYECTO>'."
    exit 1
fi

case "$REGION" in
    us-central1|us-east1|us-west1)
        ;;
    *)
        echo "ERROR: La región '$REGION' NO entra en la cuota Always Free de Cloud Run."
        echo "Usa estrictamente: us-central1, us-east1 o us-west1."
        exit 1
        ;;
esac

IMAGE_URI="${REGION}-docker.pkg.dev/${PROJECT_ID}/${REPO_NAME}/lmu-backend:latest"

echo "=== [1/5] Habilitando APIs gratuitas en proyecto $PROJECT_ID ==="
gcloud services enable \
    run.googleapis.com \
    artifactregistry.googleapis.com \
    cloudbuild.googleapis.com \
    --project "$PROJECT_ID"

echo "=== [2/5] Configurando Artifact Registry ($REGION) con retención <= 0.5 GB ==="
if ! gcloud artifacts repositories describe "$REPO_NAME" --location="$REGION" --project="$PROJECT_ID" >/dev/null 2>&1; then
    gcloud artifacts repositories create "$REPO_NAME" \
        --repository-format=docker \
        --location="$REGION" \
        --description="LMU Paddock Microservices (Always Free <0.5GB)" \
        --project="$PROJECT_ID"
fi

POLICY_TMP="$(mktemp)"
cat > "$POLICY_TMP" <<'EOF'
[
  {
    "name": "keep-latest-2",
    "action": {"type": "Keep"},
    "mostRecentVersions": {"keepCount": 2}
  }
]
EOF
gcloud artifacts repositories set-cleanup-policies "$REPO_NAME" \
    --location="$REGION" \
    --policy="$POLICY_TMP" \
    --project="$PROJECT_ID" >/dev/null 2>&1 || true
rm -f "$POLICY_TMP"

echo "=== [3/5] Compilando UNA imagen compartida en Cloud Build (2,500 min/mes gratis) ==="
gcloud builds submit "$BACKEND_DIR" \
    --tag "$IMAGE_URI" \
    --project "$PROJECT_ID"

COMMON_ENV="SINGLE_PROCESS_CLUSTER=1"
if [ -n "$REDIS_URL" ]; then
    COMMON_ENV="${COMMON_ENV},REDIS_URL=${REDIS_URL}"
fi

deploy_ms() {
    local svc_name="$1"
    local module_path="$2"
    local mem="$3"

    echo "  -> Desplegando microservicio independiente $svc_name ($mem, min=0, max=1)..." >&2
    gcloud run deploy "$svc_name" \
        --project="$PROJECT_ID" \
        --region="$REGION" \
        --image="$IMAGE_URI" \
        --platform=managed \
        --allow-unauthenticated \
        --port=8080 \
        --cpu=1 \
        --memory="$mem" \
        --cpu-throttling \
        --min-instances=0 \
        --max-instances=1 \
        --command="uvicorn" \
        --args="${module_path},--host,0.0.0.0,--port,8080" \
        --set-env-vars="NODE_ID=${svc_name},${COMMON_ENV}" \
        --quiet >/dev/null

    gcloud run services describe "$svc_name" \
        --project="$PROJECT_ID" \
        --region="$REGION" \
        --format="value(status.url)" | tail -n 1 | tr -d '\r'
}

echo "=== [4/5] Desplegando los 5 Microservicios Atómicos en Cloud Run ($REGION) ==="
URL_TRACK_MAP="$(deploy_ms "ms-track-map" "microservices.track_map_ms:app" "256Mi")"
URL_CAR_SETUP="$(deploy_ms "ms-car-setup" "microservices.car_setup_ms:app" "256Mi")"
URL_SESSION_CATALOG="$(deploy_ms "ms-session-catalog" "microservices.session_catalog_ms:app" "512Mi")"
URL_TELEMETRY_PACK="$(deploy_ms "ms-telemetry-pack" "microservices.telemetry_pack_ms:app" "512Mi")"
URL_ROOM_SYNC="$(deploy_ms "ms-room-sync" "microservices.room_sync_ms:app" "256Mi")"

echo "  [+] ms-track-map       -> $URL_TRACK_MAP"
echo "  [+] ms-car-setup       -> $URL_CAR_SETUP"
echo "  [+] ms-session-catalog -> $URL_SESSION_CATALOG"
echo "  [+] ms-telemetry-pack  -> $URL_TELEMETRY_PACK"
echo "  [+] ms-room-sync       -> $URL_ROOM_SYNC"

echo "=== [5/5] Desplegando Gateway API (lmu-paddock-gateway) conectado a los 5 Microservicios ==="
GATEWAY_ENV="${COMMON_ENV},NODE_ID=api-gateway-gcp"
GATEWAY_ENV="${GATEWAY_ENV},MS_TRACK_MAP_URL=${URL_TRACK_MAP}"
GATEWAY_ENV="${GATEWAY_ENV},MS_CAR_SETUP_URL=${URL_CAR_SETUP}"
GATEWAY_ENV="${GATEWAY_ENV},MS_SESSION_CATALOG_URL=${URL_SESSION_CATALOG}"
GATEWAY_ENV="${GATEWAY_ENV},MS_TELEMETRY_PACK_URL=${URL_TELEMETRY_PACK}"
GATEWAY_ENV="${GATEWAY_ENV},MS_ROOM_SYNC_URL=${URL_ROOM_SYNC}"

gcloud run deploy "lmu-paddock-gateway" \
    --project="$PROJECT_ID" \
    --region="$REGION" \
    --image="$IMAGE_URI" \
    --platform=managed \
    --allow-unauthenticated \
    --port=8080 \
    --cpu=1 \
    --memory="512Mi" \
    --cpu-throttling \
    --min-instances=0 \
    --max-instances=1 \
    --command="uvicorn" \
    --args="gateway_main:app,--host,0.0.0.0,--port,8080" \
    --set-env-vars="$GATEWAY_ENV" \
    --quiet

GATEWAY_URL="$(gcloud run services describe "lmu-paddock-gateway" --project="$PROJECT_ID" --region="$REGION" --format="value(status.url)")"

echo ""
echo "=================================================================="
echo " [OK] Despliegue GCP Always Free completado"
echo " Gateway URL : $GATEWAY_URL"
echo " Healthcheck : ${GATEWAY_URL}/health"
echo "=================================================================="
echo "Siguiente paso (Frontend Firebase Spark \$0):"
echo "  PROJECT_ID=\"$PROJECT_ID\" ./deploy/gcp/deploy_frontend_firebase.sh"

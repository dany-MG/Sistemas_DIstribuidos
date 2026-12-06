#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Despliegue en Microsoft Azure (Azure for Students / IPN) — $0 USD Always Free
# Topología Opción B: 5 Microservicios Independientes + Gateway + Static Web Apps
#
# Cuota Always Free de Azure Container Apps (Consumption):
#   - 180,000 vCPU-segundos/mes
#   - 360,000 GiB-segundos/mes
#   - 2,000,000 peticiones/mes
# Nota: Usa GitHub Container Registry (ghcr.io, $0) en lugar de ACR (~$5/mes).
#
# Uso:
#   AZURE_REGION="westus3" \
#   GHCR_IMAGE="ghcr.io/tu-usuario/lmu-paddock-backend:latest" \
#   REDIS_URL="rediss://default:token@host.upstash.io:6379" \
#   ./deploy/azure/deploy_azure_microservices.sh
# ==============================================================================

AZURE_REGION="${AZURE_REGION:-}"
GHCR_IMAGE="${GHCR_IMAGE:-}"
RESOURCE_GROUP="${RESOURCE_GROUP:-rg-lmu-paddock}"
ACA_ENV="${ACA_ENV:-env-lmu-paddock}"
REDIS_URL="${REDIS_URL:-}"

if [ -z "$AZURE_REGION" ] || [ -z "$GHCR_IMAGE" ]; then
    echo "ERROR: Debes definir AZURE_REGION (una de tus 5 regiones permitidas) y GHCR_IMAGE."
    echo "Ejemplo:"
    echo "  AZURE_REGION=westus3 GHCR_IMAGE=ghcr.io/usuario/lmu-paddock-backend:latest $0"
    echo "Ejecuta primero ./deploy/azure/enable_student_providers.sh para ver tus regiones permitidas."
    exit 1
fi

echo "=== [1/5] Validando región '$AZURE_REGION' contra política de Azure for Students ==="
ALLOWED_LOCATIONS="$(az policy assignment list --query "[?contains(displayName, 'Allowed') || contains(policyDefinitionId, 'e56962a6-4747-49cd-b67b-bf8b01975c4c') || contains(name, 'location')].parameters.listOfAllowedLocations.value[]" -o tsv 2>/dev/null || true)"
if [ -n "$ALLOWED_LOCATIONS" ]; then
    if ! echo "$ALLOWED_LOCATIONS" | tr '[:upper:]' '[:lower:]' | grep -qx "$(echo "$AZURE_REGION" | tr '[:upper:]' '[:lower:]')"; then
        echo "ERROR: La región '$AZURE_REGION' NO está en tus regiones permitidas por Azure for Students:"
        echo "$ALLOWED_LOCATIONS"
        exit 1
    fi
fi

echo "=== [2/5] Creando Grupo de Recursos ($RESOURCE_GROUP) en $AZURE_REGION ==="
az group create --name "$RESOURCE_GROUP" --location "$AZURE_REGION" --output none

echo "=== [3/5] Creando Container Apps Environment ($ACA_ENV) ==="
if ! az containerapp env show --name "$ACA_ENV" --resource-group "$RESOURCE_GROUP" >/dev/null 2>&1; then
    az containerapp env create \
        --name "$ACA_ENV" \
        --resource-group "$RESOURCE_GROUP" \
        --location "$AZURE_REGION" \
        --output none
fi

deploy_aca_ms() {
    local app_name="$1"
    local module_path="$2"
    local cpu="$3"
    local mem="$4"

    local env_args=("NODE_ID=${app_name}" "SINGLE_PROCESS_CLUSTER=1")
    if [ -n "$REDIS_URL" ]; then
        env_args+=("REDIS_URL=${REDIS_URL}")
    fi

    echo "  -> Desplegando $app_name ($cpu vCPU, $mem RAM, min=0, max=1, ingress=internal)..." >&2
    az containerapp create \
        --name "$app_name" \
        --resource-group "$RESOURCE_GROUP" \
        --environment "$ACA_ENV" \
        --image "$GHCR_IMAGE" \
        --ingress internal \
        --target-port 8080 \
        --cpu "$cpu" \
        --memory "$mem" \
        --min-replicas 0 \
        --max-replicas 1 \
        --command '["uvicorn"]' \
        --args "[\"${module_path}\",\"--host\",\"0.0.0.0\",\"--port\",\"8080\"]" \
        --env-vars "${env_args[@]}" \
        --output none

    az containerapp show \
        --name "$app_name" \
        --resource-group "$RESOURCE_GROUP" \
        --query "properties.configuration.ingress.fqdn" \
        -o tsv | tail -n 1 | tr -d '\r'
}

echo "=== [4/5] Desplegando los 5 Microservicios Atómicos (Min Replicas = 0 para \$0 USD) ==="
FQDN_TRACK_MAP="$(deploy_aca_ms "ms-track-map" "microservices.track_map_ms:app" "0.25" "0.5Gi")"
FQDN_CAR_SETUP="$(deploy_aca_ms "ms-car-setup" "microservices.car_setup_ms:app" "0.25" "0.5Gi")"
FQDN_SESSION_CATALOG="$(deploy_aca_ms "ms-session-catalog" "microservices.session_catalog_ms:app" "0.5" "1.0Gi")"
FQDN_TELEMETRY_PACK="$(deploy_aca_ms "ms-telemetry-pack" "microservices.telemetry_pack_ms:app" "0.5" "1.0Gi")"
FQDN_ROOM_SYNC="$(deploy_aca_ms "ms-room-sync" "microservices.room_sync_ms:app" "0.25" "0.5Gi")"

echo "  [+] ms-track-map       -> https://${FQDN_TRACK_MAP}"
echo "  [+] ms-car-setup       -> https://${FQDN_CAR_SETUP}"
echo "  [+] ms-session-catalog -> https://${FQDN_SESSION_CATALOG}"
echo "  [+] ms-telemetry-pack  -> https://${FQDN_TELEMETRY_PACK}"
echo "  [+] ms-room-sync       -> https://${FQDN_ROOM_SYNC}"

echo "=== [5/5] Desplegando API Gateway Externo (lmu-paddock-gateway) ==="
GW_ENV_ARGS=(
    "NODE_ID=api-gateway-azure"
    "SINGLE_PROCESS_CLUSTER=1"
    "PORT=8080"
    "MS_TRACK_MAP_URL=https://${FQDN_TRACK_MAP}"
    "MS_CAR_SETUP_URL=https://${FQDN_CAR_SETUP}"
    "MS_SESSION_CATALOG_URL=https://${FQDN_SESSION_CATALOG}"
    "MS_TELEMETRY_PACK_URL=https://${FQDN_TELEMETRY_PACK}"
    "MS_ROOM_SYNC_URL=https://${FQDN_ROOM_SYNC}"
)
if [ -n "$REDIS_URL" ]; then
    GW_ENV_ARGS+=("REDIS_URL=${REDIS_URL}")
fi

az containerapp create \
    --name "lmu-paddock-gateway" \
    --resource-group "$RESOURCE_GROUP" \
    --environment "$ACA_ENV" \
    --image "$GHCR_IMAGE" \
    --ingress external \
    --target-port 8080 \
    --cpu "0.5" \
    --memory "1.0Gi" \
    --min-replicas 0 \
    --max-replicas 1 \
    --command '["uvicorn"]' \
    --args '["gateway_main:app","--host","0.0.0.0","--port","8080"]' \
    --env-vars "${GW_ENV_ARGS[@]}" \
    --output none

GATEWAY_FQDN="$(az containerapp show --name "lmu-paddock-gateway" --resource-group "$RESOURCE_GROUP" --query "properties.configuration.ingress.fqdn" -o tsv)"

echo ""
echo "=================================================================="
echo " [OK] Backend Opción B desplegado en Azure Container Apps (\$0 USD)"
echo " Gateway HTTPS : https://${GATEWAY_FQDN}"
echo " Healthcheck   : https://${GATEWAY_FQDN}/health"
echo "=================================================================="
echo "Siguiente paso — Frontend en Azure Static Web Apps (Plan Free):"
echo "  PUBLIC_BACKEND_URL=https://${GATEWAY_FQDN}"
echo "  Configura esa variable en el Build de Static Web Apps / GitHub Actions."

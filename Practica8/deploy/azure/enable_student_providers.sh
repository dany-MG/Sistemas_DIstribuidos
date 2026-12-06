#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Desbloqueo y activación de TODOS los servicios y Resource Providers necesarios
# en Azure for Students (Cuenta Institucional IPN @alumno.ipn.mx).
#
# Qué hace este script:
#   1. Verifica que estés autenticado en la suscripción "Azure for Students"
#      (y te advierte si estás atrapado en el tenant restringido del IPN).
#   2. Lee Azure Policy para imprimir tus 5 REGIONES PERMITIDAS exactas
#      ("Allowed resource deployment regions").
#   3. Registra TODOS los proveedores de recursos de Azure necesarios para
#      contenedores, web estática, almacenamiento, Cosmos DB, Redis, monitoreo, etc.
#   4. Espera a que los proveedores críticos pasen a estado "Registered".
#   5. Instala/actualiza la extensión 'containerapp' de Azure CLI.
# ==============================================================================

echo "=================================================================="
echo " Activación de Servicios Azure for Students (Cuenta IPN)"
echo "=================================================================="

if ! command -v az >/dev/null 2>&1; then
    echo "ERROR: No se encontró Azure CLI ('az')."
    echo "Puedes ejecutarlo gratis desde Azure Cloud Shell (https://shell.azure.com)"
    echo "o instalarlo localmente con: curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash"
    exit 1
fi

echo "=== [1/5] Verificando suscripción activa ==="
if ! az account show >/dev/null 2>&1; then
    echo "No hay sesión activa. Ejecutando 'az login'..."
    az login --use-device-code
fi

SUB_NAME="$(az account show --query name -o tsv || true)"
SUB_ID="$(az account show --query id -o tsv || true)"
TENANT_ID="$(az account show --query tenantId -o tsv || true)"

if [ -z "$SUB_ID" ]; then
    echo ""
    echo "ATENCIÓN: Tu cuenta no tiene una suscripción seleccionada en este tenant ($TENANT_ID)."
    echo "En cuentas del IPN esto ocurre al iniciar sesión en el directorio corporativo del IPN."
    echo "Suscripciones detectadas:"
    az account list -o table || true
    echo "Ejecuta 'az login --tenant <TENANT_DE_AZURE_FOR_STUDENTS>' o cambia de directorio en portal.azure.com."
    exit 1
fi

echo "  [+] Suscripción : $SUB_NAME"
echo "  [+] ID          : $SUB_ID"
echo "  [+] Tenant ID   : $TENANT_ID"

echo ""
echo "=== [2/5] Detectando tus Regiones Permitidas (Azure Policy: Allowed Locations) ==="
ALLOWED_LOCATIONS="$(az policy assignment list --query "[?contains(displayName, 'Allowed') || contains(policyDefinitionId, 'e56962a6-4747-49cd-b67b-bf8b01975c4c') || contains(name, 'location')].parameters.listOfAllowedLocations.value[]" -o tsv 2>/dev/null || true)"

if [ -n "$ALLOWED_LOCATIONS" ]; then
    echo "  Tus regiones autorizadas por Microsoft para esta suscripción son:"
    while IFS= read -r loc; do
        [ -n "$loc" ] && echo "    * $loc"
    done <<< "$ALLOWED_LOCATIONS"
else
    echo "  [*] No se detectó restricción explícita vía listOfAllowedLocations; consultando resumen de políticas:"
    az policy assignment list --query "[].{Name:displayName, Parameters:parameters}" -o json || true
    echo "  [*] Nota: Puedes ver tus 5 regiones exactas en Portal -> Policy -> Asignaciones -> Allowed resource deployment regions."
fi

echo ""
echo "=== [3/5] Registrando TODOS los Proveedores de Recursos en la suscripción ==="
PROVIDERS=(
    "Microsoft.App"
    "Microsoft.Web"
    "Microsoft.OperationalInsights"
    "Microsoft.Storage"
    "Microsoft.DocumentDB"
    "Microsoft.ContainerRegistry"
    "Microsoft.Compute"
    "Microsoft.Network"
    "Microsoft.Insights"
    "Microsoft.ManagedIdentity"
    "Microsoft.KeyVault"
    "Microsoft.Cache"
    "Microsoft.DBforPostgreSQL"
    "Microsoft.ServiceBus"
    "Microsoft.SignalRService"
    "Microsoft.CognitiveServices"
)

for ns in "${PROVIDERS[@]}"; do
    STATE="$(az provider show --namespace "$ns" --query "registrationState" -o tsv 2>/dev/null || echo "Unknown")"
    if [ "$STATE" = "Registered" ]; then
        echo "  [OK] $ns -> Ya registrado"
    else
        echo "  [->] Registrando $ns (estado actual: $STATE)..."
        az provider register --namespace "$ns" >/dev/null 2>&1 || echo "       [!] Advertencia al registrar $ns (puede requerir permisos o no aplicar a Student)"
    fi
done

echo ""
echo "=== [4/5] Esperando activación de los proveedores críticos para la arquitectura ==="
CRITICAL_PROVIDERS=(
    "Microsoft.App"
    "Microsoft.Web"
    "Microsoft.OperationalInsights"
    "Microsoft.Storage"
    "Microsoft.DocumentDB"
)

DEADLINE=$((SECONDS + 180))
while [ $SECONDS -lt $DEADLINE ]; do
    PENDING=0
    for ns in "${CRITICAL_PROVIDERS[@]}"; do
        STATE="$(az provider show --namespace "$ns" --query "registrationState" -o tsv 2>/dev/null || echo "Unknown")"
        if [ "$STATE" != "Registered" ]; then
            PENDING=$((PENDING + 1))
        fi
    done
    if [ "$PENDING" -eq 0 ]; then
        break
    fi
    echo "  ... esperando a que terminen de registrarse $PENDING proveedor(es) crítico(s) (10s)..."
    sleep 10
done

echo ""
echo "Estado final de proveedores registrados:"
az provider list --query "[?namespace=='Microsoft.App' || namespace=='Microsoft.Web' || namespace=='Microsoft.OperationalInsights' || namespace=='Microsoft.Storage' || namespace=='Microsoft.DocumentDB' || namespace=='Microsoft.ContainerRegistry' || namespace=='Microsoft.Compute' || namespace=='Microsoft.Network' || namespace=='Microsoft.Insights' || namespace=='Microsoft.ManagedIdentity'].{Provider:namespace, State:registrationState}" -o table

echo ""
echo "=== [5/5] Instalando/actualizando extensión 'containerapp' de Azure CLI ==="
az extension add --name containerapp --upgrade --yes >/dev/null 2>&1 || az extension add --name containerapp --upgrade

echo ""
echo "=================================================================="
echo " [OK] Servicios listos en tu suscripción Azure for Students."
echo " Siguiente paso: elige UNA de tus regiones permitidas arriba y ejecuta:"
echo "   AZURE_REGION=<tu-region> GHCR_IMAGE=ghcr.io/<usuario>/lmu-paddock-backend:latest ./deploy/azure/deploy_azure_microservices.sh"
echo "=================================================================="

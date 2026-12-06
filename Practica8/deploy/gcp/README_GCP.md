# Migración a Google Cloud Platform — GCP (Always Free Permanente — Opción B)

## Servicios Utilizados (Capa Always Free Permanente, $0 USD)
- **Google Cloud Run (`us-central1`):** **Always Free permanente** (2,000,000 req/mes + 180,000 vCPU-s + 360,000 GiB-s). Despliega los **5 microservicios independientes + el Gateway API** usando `--min-instances=0 --max-instances=1` y `--cpu-throttling`.
- **Cloud Build:** 2,500 minutos de compilación gratuitos al mes.
- **Artifact Registry (`us-central1`):** 0.5 GB gratuitos; se configura política de limpieza (`keepCount: 2`) con **1 sola imagen base compartida** (~230 MB) para los 6 contenedores.
- **Firebase Hosting (Plan Spark $0):** HTTPS gratuito (`*.web.app`), CDN global y *rewrites* en el mismo origen hacia `lmu-paddock-gateway` en `us-central1`.
- **Estado Compartido Opcional ($0 USD):** Para sincronizar el reloj maestro entre los 5 contenedores separados sin gastar saldo GCP, crea una base gratuita en **Upstash Redis Free Tier** (256 MB, 500k comandos/mes, $0 sin tarjeta) y pásala en `REDIS_URL`.

> **Reglas estrictas para mantener $0.00 USD en GCP:**
> 1. Despliega **únicamente** en `us-central1`, `us-east1` o `us-west1`.
> 2. Mantén siempre `--min-instances=0` en todos los servicios Cloud Run.
> 3. Crea un **Billing Budget** de `$1.00 USD` en *Facturación → Presupuestos y alertas*.

---

## Paso 1: Desplegar los 5 Microservicios + Gateway en Cloud Run
```bash
gcloud auth login
export PROJECT_ID="tu-proyecto-gcp"
export REGION="us-central1"
# Opcional pero recomendado para Opción B distribuida (Upstash Redis Free):
# export REDIS_URL="rediss://default:TU_TOKEN@tu-instancia.upstash.io:6379"

chmod +x deploy/gcp/deploy_cloud_run_microservices.sh deploy/gcp/deploy_frontend_firebase.sh
./deploy/gcp/deploy_cloud_run_microservices.sh
```

## Paso 2: Desplegar Frontend PWA en Firebase Hosting (Same-Origin)
```bash
npm install -g firebase-tools   # si aún no tienes firebase CLI
firebase login
PROJECT_ID="tu-proyecto-gcp" ./deploy/gcp/deploy_frontend_firebase.sh
```
Accede a `https://tu-proyecto-gcp.web.app/health` para comprobar que el Gateway enruta correctamente a los 5 microservicios en Cloud Run.

---

## Alternativa VM 24/7 Always Free (Sin Cold Starts)
Si prefieres tener Redis y los 6 contenedores corriendo 24/7 en lugar de escalar a cero en Cloud Run:
1. Crea 1 VM **Compute Engine `e2-micro`** en `us-central1` con **30 GB de Standard Persistent Disk** (*nunca Balanced ni SSD*).
2. Ejecuta `docker compose -f deploy/aws/docker-compose.aws.yml up -d --build`.

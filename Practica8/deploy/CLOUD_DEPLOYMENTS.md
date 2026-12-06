# Registro de Despliegues en la Nube e Incidentes Resueltos — LMU Paddock Dashboard (Prácticas 6, 7 y 8)

Este archivo documenta las **9 URLs públicas verificadas (3 versiones × 3 nubes)**, las configuraciones aplicadas bajo capa gratuita (**$0 USD**), la recuperación de versiones desde Git (`6b8213d` para P6, `214c4b5` para P7 y versión actual para P8) y todos los incidentes reales resueltos para el reporte final.

## Matriz Maestra de los 9 Despliegues Verificados ($0.00 USD)

| Versión / Arquitectura | AWS (`us-east-2`) | GCP (`us-central1`) | Microsoft Azure IPN (`eastus2`) |
| :--- | :--- | :--- | :--- |
| **Práctica 6 — Servicios Web** (`Practica6/`, commit `6b8213d`) | `https://djrn34l6x5ha4.cloudfront.net` | `https://lmu-p6-servicios-web-431365095799.us-central1.run.app` | `https://lmu-p6-servicios-web.ashymushroom-197026ed.eastus2.azurecontainerapps.io` |
| **Práctica 7 — Aplicación Web Progresiva / PWA** (`Practica7/`, commit `214c4b5`) | `https://d1cmfvv8l19r8.cloudfront.net` | `https://lmu-p7-pwa-431365095799.us-central1.run.app` | `https://lmu-p7-pwa.ashymushroom-197026ed.eastus2.azurecontainerapps.io` |
| **Práctica 8 — Microservicios** (`Practica8/`, Opción B: 5 MS + Gateway) | `https://d17r5fu7ew98ti.cloudfront.net` | `https://lmu-paddock.web.app` | `https://ambitious-meadow-07c57360f.3.azurestaticapps.net` |

---

## 1. Amazon Web Services (AWS Free Tier + Always Free) — 3/3 COMPLETADO
- **Estado:** Verificado y funcionando en producción (3 versiones sobre 1 única instancia EC2 `ec2-3-141-190-168.us-east-2.compute.amazonaws.com`)
- **Dominio HTTPS P8 (Microservicios — CloudFront + S3 OAC + EC2 `:8080`):** `https://d17r5fu7ew98ti.cloudfront.net`
- **Dominio HTTPS P6 (Servicios Web — CloudFront + EC2 `:8081`):** `https://djrn34l6x5ha4.cloudfront.net` (`lmu-aws-p6`, `--memory=320m`, `ghcr.io/dany-mg/lmu-p6-servicios-web:latest`)
- **Dominio HTTPS P7 (PWA — CloudFront + EC2 `:8082`):** `https://d1cmfvv8l19r8.cloudfront.net` (`lmu-aws-p7`, `--memory=180m`, `ghcr.io/dany-mg/lmu-p7-pwa:latest`)
- **Healthcheck Distribuido P8:** `https://d17r5fu7ew98ti.cloudfront.net/health`
- **Frontend Estático PWA:** Amazon S3 (`lmu-paddock-bucket`, región `us-east-2` / Ohio) con acceso privado OAC desde CloudFront (`public, same-origin`)
- **Backend y Microservicios:** Instancia EC2 Free Tier (Ubuntu 24.04 LTS, `us-east-2`) ejecutando `deploy/aws/docker-compose.aws.yml`:
  - `lmu-aws-gateway` (`gateway_main:app`, puerto `8080`)
  - `lmu-aws-ms-track-map` (`microservices.track_map_ms:app`, `:8021`)
  - `lmu-aws-ms-car-setup` (`microservices.car_setup_ms:app`, `:8022`)
  - `lmu-aws-ms-session-catalog` (`microservices.session_catalog_ms:app`, `:8023`)
  - `lmu-aws-ms-telemetry-pack` (`microservices.telemetry_pack_ms:app`, `:8024`)
  - `lmu-aws-ms-room-sync` (`microservices.room_sync_ms:app`, `:8025`)
  - `lmu-aws-redis` (`redis:7-alpine`, estado MC-MS y caché compartida)
- **Behaviors de CloudFront:** `/node1/*`, `/node2/*`, `/api/*`, `/ms/*`, `/health` → EC2:8080 (`CachingDisabled`, `AllViewerExceptHostHeader`); `/sw.js` → S3 (`CachingDisabled`); `*` → S3 (SPA con Error Pages `403`/`404` → `/index.html` 200; WAF desactivado).

### Incidentes y Soluciones Aplicadas en AWS
1. **Regla SSH automática por IPv6 en Security Group (`My IP`):** Al elegir `My IP`, AWS insertó la dirección IPv6 del cliente, bloqueando conexiones IPv4/EC2 Instance Connect. *Solución:* Cambiar SSH (22) y Custom TCP (8080) a `0.0.0.0/0` antes de lanzar la instancia.
2. **Error `refused to connect` al consultar `<IP>:8080` recién creada la EC2:** La instancia arrancó sin contenedores escuchando hasta completar `./deploy/aws/setup_ec2_free_tier.sh` (creación de 1 GB swap + Docker Compose de 7 servicios). *Solución:* Esperar el build en EC2 y verificar `http://<IP>:8080/health`.
3. **Cambio de interfaz en consola S3 para Metadata de `sw.js`:** La nueva UI de S3 movió/ocultó la edición directa de `Cache-Control` esperada en `Object actions`. *Solución:* Se creó un *Behavior* dedicado para `/sw.js` en CloudFront con `Cache policy: CachingDisabled`, evitando caché obsoleta del Service Worker sin depender de metadatos en S3.
4. **Nueva UI paso a paso de CloudFront (OAC integrado y selector de plan):** *Solución:* Selección explícita de plan *Pay as you go* (cubierto por Always Free 1 TB/mes), casilla *Allow private S3 bucket access to CloudFront* y desactivación expresa de WAF para evitar cobros extra.

---

## 2. Google Cloud Platform (GCP Always Free) — COMPLETADO
- **Estado:** Verificado y funcionando en producción
- **Dominio HTTPS (Firebase Hosting Spark):** `https://lmu-paddock.web.app` — **Versión P8 (Microservicios)**
- **URL Pública P6 (Servicios Web — Cloud Run `us-central1`, `min=0`):** `https://lmu-p6-servicios-web-431365095799.us-central1.run.app`
- **URL Pública P7 (PWA — Cloud Run `us-central1`, `min=0`):** `https://lmu-p7-pwa-431365095799.us-central1.run.app`
- **Firebase Console:** `https://console.firebase.google.com/project/lmu-paddock/overview`
- **Proyecto GCP:** `lmu-paddock` (Región Cloud Run: `us-central1`)
- **Gateway URL (Cloud Run):** `https://lmu-paddock-gateway-vokb7jabba-uc.a.run.app`
- **Healthcheck Distribuido:** `https://lmu-paddock-gateway-vokb7jabba-uc.a.run.app/health` y `https://lmu-paddock.web.app/health` (`"deployment_topology": "distributed_microservices"`)
- **Microservicios Cloud Run (`us-central1`, `--min-instances=0`, `--max-instances=1`, `--cpu-throttling`):**
  - `ms-track-map` (`256Mi`), `ms-car-setup` (`256Mi`), `ms-session-catalog` (`512Mi`), `ms-telemetry-pack` (`512Mi`), `ms-room-sync` (`256Mi`)
- **Estado Distribuido Externo:** Upstash Redis Free Tier (`us-east-1`, TLS `rediss://`)
- **Control de Costos:** Presupuesto con *Spend cap enforcement* de `$1.00 USD` aplicado sobre `Cloud Run (run.googleapis.com)` + política `keepCount=2` en Artifact Registry (`< 0.5 GB` Always Free).

### Incidentes y Soluciones Aplicadas en GCP
1. **`PERMISSION_DENIED` al ejecutar `gcloud builds submit` (Cloud Build):** Al habilitar `cloudbuild.googleapis.com` por primera vez, la propagación IAM de `roles/serviceusage.serviceUsageConsumer` bloqueó la compilación remota. *Solución:* Compilar y publicar la imagen directamente desde Cloud Shell con `docker build` + `docker push` hacia `us-central1-docker.pkg.dev/lmu-paddock/lmu-paddock/lmu-backend:latest` (además evita crear buckets multi-región automáticos de Cloud Build en Cloud Storage).
2. **Captura contaminada de URLs en `deploy_cloud_run_microservices.sh`:** Los mensajes `echo "  -> Desplegando..."` iban a `stdout` dentro de `$(...)`. *Solución:* Redirigir logs informativos a `>&2` (`stderr`) y filtrar con `| tail -n 1 | tr -d '\r'`.
3. **Timeout del startup probe en `ms-track-map` por corte de línea al pegar comando largo:** Al pegarse comandos multilínea con `\`, Bash cortó antes de `--command=uvicorn`, haciendo que Cloud Run arrancara en el puerto por defecto `8000` en lugar de `8080`. *Solución:* Ejecutar el despliegue mediante un archivo de script temporal con arreglos Bash (`opts=(...)`) y cero barras invertidas.
4. **Nueva UI de Firebase Console (`Crear un proyecto de Firebase nuevo` vs proyecto automático `lmu-paddock-1ed54`):** El usuario observó un proyecto distinto (`lmu-paddock-1ed54`) ya listado y no encontraba "Agregar proyecto". *Solución:* Usar *Crear un proyecto de Firebase nuevo* vinculándolo explícitamente al proyecto GCP existente `lmu-paddock` (donde residen los 6 servicios Cloud Run).
5. **Error `../../frontend/paddock-dashboard/dist is outside of project directory` en `firebase deploy`:** Firebase CLI rechaza rutas relativas padre fuera de `deploy/gcp/`. *Solución:* Copiar el build compilado a `deploy/gcp/public` y actualizar `"public": "public"` tanto en `deploy/gcp/firebase.json` como en `deploy/gcp/deploy_frontend_firebase.sh`.

---

## 3. Microsoft Azure — Cuenta Institucional IPN (`Azure for Students`) — COMPLETADO
- **Estado:** Verificado y funcionando en producción
- **Cuenta / Directorio:** Cuenta institucional IPN (`dmanriqueg2000@alumno.ipn.mx`), directorio `Instituto Politecnico Nacional (correo.ipn.mx)`, suscripción `Azure subscription 1` (`Azure for Students`, `$100 USD` anuales sin tarjeta)
- **Dominio HTTPS Frontend (Azure Static Web Apps — SKU `Free`):** `https://ambitious-meadow-07c57360f.3.azurestaticapps.net` (`swa-lmu-paddock`, región `eastus2`) — **Versión P8 (Microservicios)**
- **URL Pública P6 (Servicios Web — Azure Container Apps `min=0`):** `https://lmu-p6-servicios-web.ashymushroom-197026ed.eastus2.azurecontainerapps.io` (`ghcr.io/dany-mg/lmu-p6-servicios-web:latest`)
- **URL Pública P7 (PWA — Azure Container Apps `min=0`):** `https://lmu-p7-pwa.ashymushroom-197026ed.eastus2.azurecontainerapps.io` (`ghcr.io/dany-mg/lmu-p7-pwa:latest`)
- **Gateway URL (Azure Container Apps — Ingress External):** `https://lmu-paddock-gateway.ashymushroom-197026ed.eastus2.azurecontainerapps.io`
- **Healthcheck Distribuido:** `https://lmu-paddock-gateway.ashymushroom-197026ed.eastus2.azurecontainerapps.io/health`
- **Resource Group / Environment:** `rg-lmu-paddock` / `env-lmu-paddock` (`eastus2`, Log Analytics `workspace-rglmupaddockV6wI`)
- **Microservicios Azure Container Apps (`eastus2`, `--ingress internal`, `--min-replicas 0`, `--max-replicas 1`):**
  - `ms-track-map` (`0.25 vCPU / 0.5Gi`): `https://ms-track-map.internal.ashymushroom-197026ed.eastus2.azurecontainerapps.io`
  - `ms-car-setup` (`0.25 vCPU / 0.5Gi`): `https://ms-car-setup.internal.ashymushroom-197026ed.eastus2.azurecontainerapps.io`
  - `ms-session-catalog` (`0.5 vCPU / 1.0Gi`): `https://ms-session-catalog.internal.ashymushroom-197026ed.eastus2.azurecontainerapps.io`
  - `ms-telemetry-pack` (`0.5 vCPU / 1.0Gi`): `https://ms-telemetry-pack.internal.ashymushroom-197026ed.eastus2.azurecontainerapps.io`
  - `ms-room-sync` (`0.25 vCPU / 0.5Gi`): `https://ms-room-sync.internal.ashymushroom-197026ed.eastus2.azurecontainerapps.io`
- **Registro de Imagen ($0 USD):** GitHub Container Registry `ghcr.io/dany-mg/lmu-paddock-backend:latest` (compilada vía GitHub Actions `.github/workflows/publish-backend-ghcr.yml`, visibilidad `Public`, evitando ACR de ~$5 USD/mes)
- **Estado Distribuido Externo:** Upstash Redis Free Tier (`us-east-1`, TLS `rediss://`)
- **Control de Costos:** Presupuesto de alerta en *Cost Management* (`$10 USD` sobre crédito anual de `$100 USD`), Cloud Shell en modo *"No storage account required"* y `--min-replicas 0` en los 6 contenedores (Consumption Always Free: `180,000 vCPU-s/mes` y `360,000 GiB-s/mes`).

### Incidentes y Soluciones Aplicadas en Microsoft Azure (IPN)
1. **16 Proveedores de Recursos inicialmente bloqueados (`NotRegistered`):** En la suscripción estudiantil IPN los proveedores (`Microsoft.App`, `Microsoft.Web`, `Microsoft.OperationalInsights`, `Microsoft.Storage`, `Microsoft.DocumentDB`, `Microsoft.ContainerRegistry`, `Microsoft.Compute`, `Microsoft.Network`, etc.) venían inactivos por defecto. *Solución:* Ejecución de `deploy/azure/enable_student_providers.sh`, registrando todos los proveedores e instalando la extensión `containerapp` de Azure CLI.
2. **Error `Permission denied` al ejecutar `./deploy/azure/enable_student_providers.sh` en Cloud Shell:** Al seleccionar *"No storage account required"* para evitar cobros de Storage, el volumen efímero restringió ejecución directa con `./`. *Solución:* Invocar los scripts explícitamente mediante `bash deploy/azure/...`.
3. **Verificación de directorio IPN y políticas regionales (`[]`):** La suscripción estudiantil operaba dentro del mismo directorio `Instituto Politecnico Nacional (correo.ipn.mx)` (confirmado por el indicador `Upgrade`) y `az policy assignment list --disable-scope-strict-match` devolvió `[]`, permitiendo el despliegue directo en `eastus2`.
4. **Publicación gratuita en GHCR sin crear PAT manual:** Para evitar Azure Container Registry (~`$5/mes`) y errores de scopes en tokens manuales, se creó `.github/workflows/publish-backend-ghcr.yml` (usando `secrets.GITHUB_TOKEN` y normalizando a minúsculas `dany-mg`) y se cambió la visibilidad del paquete a `Public`.
5. **Error `unrecognized arguments: --host 0.0.0.0 --port 8080` en `az containerapp create`:** Azure CLI interpretó `--host` y `--port` como flags propios al pasarlos como tokens separados en `--args`. *Solución:* Actualizar `deploy/azure/deploy_azure_microservices.sh` (commit `cae18eb`) pasando `--command '["uvicorn"]'` y `--args '["<modulo>","--host","0.0.0.0","--port","8080"]'` como arreglos JSON.
6. **Conflicto de `git pull` en Cloud Shell tras `chmod +x`:** Los permisos locales modificados impidieron aplicar `cae18eb`. *Solución:* `git reset --hard origin/main` antes de re-ejecutar `bash deploy/azure/deploy_azure_microservices.sh`.
7. **Despliegue directo del Frontend en Static Web Apps (`Free`) con `PUBLIC_BACKEND_URL`:** Para evitar que el workflow autogenerado de Azure compilara sin la variable del Gateway, se creó `swa-lmu-paddock` vía `az staticwebapp create --sku Free`, se compiló Astro apuntando a `https://lmu-paddock-gateway.ashymushroom-197026ed.eastus2.azurecontainerapps.io` y se publicó con `@azure/static-web-apps-cli` obteniendo `https://ambitious-meadow-07c57360f.3.azurestaticapps.net`.

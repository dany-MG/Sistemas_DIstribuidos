# Registro de Despliegues en la Nube e Incidentes Resueltos — LMU Paddock Dashboard (Practica6)

Este archivo documenta las URLs públicas, configuraciones verificadas, incidentes reales encontrados durante el despliegue y las soluciones aplicadas en cada proveedor de nube bajo capa gratuita (**$0 USD**) con la arquitectura **Opción B (5 Microservicios Independientes + API Gateway)** para el reporte final.

---

## 1. Amazon Web Services (AWS Free Tier + Always Free) — COMPLETADO
- **Estado:** Verificado y funcionando en producción
- **Dominio HTTPS (CloudFront Always Free):** `https://d17r5fu7ew98ti.cloudfront.net`
- **Healthcheck Distribuido:** `https://d17r5fu7ew98ti.cloudfront.net/health`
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
- **Dominio HTTPS (Firebase Hosting Spark):** `https://lmu-paddock.web.app`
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

## 3. Microsoft Azure — Cuenta Institucional IPN (`Azure for Students`) — PENDIENTE
- **Estado:** Pendiente de activación de proveedores y despliegue
- **Dominio HTTPS (Azure Static Web Apps Free):** *(pendiente)*
- **Gateway URL (Azure Container Apps Consumption):** *(pendiente)*
- **Región Permitida (`Allowed Locations`):** *(pendiente)*

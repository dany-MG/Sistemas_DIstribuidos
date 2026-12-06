# Registro de Despliegues en la Nube — LMU Paddock Dashboard (Practica6)

Este archivo documenta las URLs públicas y configuraciones verificadas en cada proveedor de nube bajo capa gratuita (**$0 USD**) con la arquitectura **Opción B (5 Microservicios Independientes + API Gateway)** para incluirlas en el reporte final.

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
- **Behaviors de CloudFront:** `/node1/*`, `/node2/*`, `/api/*`, `/ms/*`, `/health` → EC2:8080 (`CachingDisabled`); `/sw.js` → S3 (`CachingDisabled`); `*` → S3 (SPA con Error Pages `403`/`404` → `/index.html` 200).

---

## 2. Google Cloud Platform (GCP Always Free) — PENDIENTE
- **Estado:** Pendiente de despliegue
- **Dominio HTTPS (Firebase Hosting Spark):** *(pendiente)*
- **Gateway URL (Cloud Run `us-central1`):** *(pendiente)*
- **Microservicios Cloud Run:** `ms-track-map`, `ms-car-setup`, `ms-session-catalog`, `ms-telemetry-pack`, `ms-room-sync`

---

## 3. Microsoft Azure — Cuenta Institucional IPN (`Azure for Students`) — PENDIENTE
- **Estado:** Pendiente de activación de proveedores y despliegue
- **Dominio HTTPS (Azure Static Web Apps Free):** *(pendiente)*
- **Gateway URL (Azure Container Apps Consumption):** *(pendiente)*
- **Región Permitida (`Allowed Locations`):** *(pendiente)*

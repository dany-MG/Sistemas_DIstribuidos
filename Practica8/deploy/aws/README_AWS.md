# Migración a AWS ($0 USD / Free Tier — Opción B: 5 Microservicios + Gateway)

## Servicios Utilizados (Capa Gratuita)
- **Amazon EC2 (`t2.micro` o `t3.micro`, 1 instancia en `us-east-1`):** 750 horas/mes gratis por 12 meses + 20 GB EBS `gp3` (dentro de los 30 GB gratis). Ejecuta **Redis + 5 Microservicios independientes + API Gateway**.
- **Amazon S3 (1 bucket privado en `us-east-1`):** 5 GB + 20,000 GET gratis por 12 meses. Aloja el build estático de Astro (`dist/`).
- **Amazon CloudFront:** **Always Free permanente** (1 TB de salida/mes + 10M peticiones/mes). Provee HTTPS (`*.cloudfront.net`) y enruta frontend + backend bajo el mismo dominio sin CORS ni pagar Load Balancer.

> **NUNCA crear en AWS para mantener $0.00 USD:**
> - **AWS App Runner** (cobra por hora aprovisionada sin capa gratuita permanente).
> - **Application Load Balancer (ALB)**, **NAT Gateway**, o **ElastiCache** (~$15–$35 USD/mes c/u).
> - Más de **1 instancia EC2** corriendo simultáneamente.

---

## Paso 0: Alerta de Presupuesto $0.01 USD (Obligatorio)
1. Ingresa a **AWS Billing and Cost Management → Budgets → Create budget**.
2. Selecciona **Use a template (simplified) → Zero spend budget** e ingresa tu correo.
3. En **Billing Preferences**, activa **Receive AWS Free Tier alerts**.

---

## Paso 1: Crear y Preparar EC2 (`t2.micro` / `t3.micro`)
1. En **EC2 → Launch instance** (`us-east-1`):
   - **AMI:** Ubuntu Server 24.04 LTS (*Free tier eligible*).
   - **Instance type:** `t2.micro` o `t3.micro` (*Free tier eligible*).
   - **Storage:** `20 GiB gp3`.
   - **Security Group:** Abrir puerto `22` (My IP) y puerto `8080` (TCP).
2. Conéctate por SSH, clona el repositorio y ejecuta:
   ```bash
   chmod +x deploy/aws/setup_ec2_free_tier.sh
   ./deploy/aws/setup_ec2_free_tier.sh
   ```
3. Anota el **Public IPv4 DNS** de tu EC2 (ejemplo: `ec2-xx-xx-xx-xx.compute-1.amazonaws.com`).

---

## Paso 2: Bucket S3 Privado + CloudFront Unificado (S3 + EC2)
1. Crea un bucket S3 en `us-east-1` (ej. `lmu-paddock-pwa-tuusuario`) manteniendo **Block all public access = ON**.
2. Sube el frontend compilado en modo `same-origin`:
   ```bash
   chmod +x deploy/aws/deploy_frontend_s3.sh
   S3_BUCKET="lmu-paddock-pwa-tuusuario" PUBLIC_BACKEND_URL="same-origin" ./deploy/aws/deploy_frontend_s3.sh
   ```
3. En **CloudFront → Create distribution**:
   - **Origin 1 (Default):** Tu bucket S3 con **Origin Access Control (OAC)** (acepta aplicar la política recomendada al bucket S3).
   - **Error pages:** Configura `403` y `404` -> `/index.html` con código `200` (soporte SPA).
   - **Origin 2 (Backend):** Pega el **Public IPv4 DNS** del EC2, protocolo **HTTP only**, puerto **8080**.
   - **Behaviors (apuntando a Origin 2):** Crea 5 behaviors con `Viewer protocol policy = Redirect HTTP to HTTPS`, `Allowed HTTP methods = GET, HEAD, OPTIONS, PUT, POST, PATCH, DELETE`, `Cache policy = CachingDisabled` y `Origin request policy = AllViewerExceptHostHeader`:
     - `/node1/*`
     - `/node2/*`
     - `/api/*`
     - `/ms/*`
     - `/health`
4. Abre `https://<tu-distribucion>.cloudfront.net/health` y verifica `"deployment_topology": "distributed_microservices"` con los 5 microservicios en `"online"`.

---

## Alternativa 100% Always Free (Sin caducidad tras los 12 meses)
Cuando terminen tus 12 meses de Free Tier en EC2/S3, puedes migrar los contenedores a **AWS Lambda (Container Image con Mangum)** + **Lambda Function URL** (1M req/mes + 400,000 GB-s **Always Free permanente**) y mantener CloudFront (1 TB/mes **Always Free**).

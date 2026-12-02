# Migración a Microsoft Azure con Cuenta Institucional IPN (Azure for Students — $0 USD)

## Parte A: Desbloquear y Activar TODOS los Servicios en tu Cuenta `@alumno.ipn.mx`

En cuentas institucionales del IPN con **Azure for Students** ya activada, algunos servicios aparecen bloqueados o arrojan errores por 3 motivos exactos:

1. **Tenant equivocado al abrir el portal:**
   - Entra a `https://portal.azure.com/`, haz clic en tu perfil (arriba a la derecha) → **Cambiar directorio (Switch directory)**.
   - Asegúrate de seleccionar el directorio donde aparece tu suscripción **Azure for Students** (con rol *Owner*), **no** el directorio corporativo del IPN.
2. **Proveedores de recursos sin registrar (`NotRegistered`):**
   - Servicios como Container Apps (`Microsoft.App`), Static Web Apps (`Microsoft.Web`), Cosmos DB (`Microsoft.DocumentDB`) o Monitor (`Microsoft.OperationalInsights`) vienen desactivados por defecto.
3. **Política automática de 5 Regiones (`Allowed resource deployment regions`):**
   - Azure for Students restringe los despliegues exclusivamente a 5 regiones asignadas a tu suscripción; desplegar fuera de ellas provoca rechazo inmediato de política.

### Script Automático de Activación Total
Abre **Azure Cloud Shell (Bash)** en `https://shell.azure.com` (o usa `az` localmente) y ejecuta:

```bash
chmod +x deploy/azure/enable_student_providers.sh deploy/azure/deploy_azure_microservices.sh
./deploy/azure/enable_student_providers.sh
```

El script:
- Verifica tu suscripción `Azure for Students`.
- Extrae e imprime exactamente cuáles son tus **5 regiones permitidas**.
- Registra los **16 Proveedores de Recursos** principales (`Microsoft.App`, `Microsoft.Web`, `Microsoft.OperationalInsights`, `Microsoft.Storage`, `Microsoft.DocumentDB`, `Microsoft.Compute`, `Microsoft.Network`, `Microsoft.Insights`, etc.).
- Instala la extensión `containerapp`.

---

## Parte B: Protección del Crédito de $100 USD (Mantener Gasto $0.00)

1. En Azure Portal busca **Cost Management + Billing → Budgets → Add**.
2. Crea un presupuesto de **$10 USD** (10% de tu crédito gratuito) con correo de alerta.
3. **NUNCA crees Azure Container Registry (ACR)** porque cuesta ~$5 USD/mes de tu crédito estudiantil. Usaremos **GitHub Container Registry (`ghcr.io`)**, que es **$0 USD**.

---

## Parte C: Despliegue Opción B (5 Microservicios + Gateway + Static Web Apps)

1. **Publica la imagen del backend en `ghcr.io` ($0 USD):**
   - Localmente (o usando `deploy/azure/github-actions-azure.yml.example`):
     ```bash
     docker build -t ghcr.io/<TU_USUARIO_GITHUB>/lmu-paddock-backend:latest ./backend
     docker push ghcr.io/<TU_USUARIO_GITHUB>/lmu-paddock-backend:latest
     ```
   - Asegúrate en GitHub Packages que la visibilidad de `lmu-paddock-backend` sea **Public** (o configura credenciales de lectura).
2. **(Opcional para sincronización MC-MS distribuida)** Crea una instancia gratuita en **Upstash Redis Free Tier** ($0 USD) y exporta `REDIS_URL`.
3. **Despliega los 5 microservicios + Gateway en Azure Container Apps (Consumption Always Free):**
   ```bash
   AZURE_REGION="<UNA_DE_TUS_5_REGIONES_PERMITIDAS>" \
   GHCR_IMAGE="ghcr.io/<TU_USUARIO_GITHUB>/lmu-paddock-backend:latest" \
   ./deploy/azure/deploy_azure_microservices.sh
   ```
   Todos los contenedores quedan con `--min-replicas 0 --max-replicas 1`, dentro de la cuota **Always Free** (`180,000 vCPU-s/mes` y `360,000 GiB-s/mes`).
4. **Despliega el Frontend PWA en Azure Static Web Apps (SKU `Free`):**
   - Ya incluimos [staticwebapp.config.json](../../frontend/paddock-dashboard/public/staticwebapp.config.json) para conservar el Service Worker `/sw.js` y las rutas SPA.
   - Crea el recurso **Static Web App (Plan: Free)** en el portal de Azure conectado a tu repo GitHub con:
     - `App location`: `/frontend/paddock-dashboard`
     - `Output location`: `dist`
     - Variable `AZURE_GATEWAY_URL`: `https://<FQDN-DEVUELTO-EN-EL-PASO-3>`

#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Prepara una instancia EC2 Free Tier (Ubuntu 24.04 LTS, t2.micro / t3.micro)
# para ejecutar el Clúster Opción B (5 Microservicios + Gateway + Redis) en $0 USD
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
COMPOSE_FILE="$SCRIPT_DIR/docker-compose.aws.yml"

echo "=== [1/4] Configurando archivo Swap (1 GB) para proteger 1 GB RAM de Free Tier ==="
if ! swapon --show | grep -q "/swapfile"; then
    sudo fallocate -l 1G /swapfile || sudo dd if=/dev/zero of=/swapfile bs=1M count=1024
    sudo chmod 600 /swapfile
    sudo mkswap /swapfile
    sudo swapon /swapfile
    echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab >/dev/null
    echo "[+] Swap de 1 GB activado."
else
    echo "[*] Swap ya se encuentra activo."
fi

echo "=== [2/4] Verificando Docker y Docker Compose v2 ==="
if ! command -v docker >/dev/null 2>&1; then
    sudo apt-get update -y
    sudo apt-get install -y ca-certificates curl gnupg
    curl -fsSL https://get.docker.com | sudo sh
    sudo usermod -aG docker "$USER"
fi

if ! docker compose version >/dev/null 2>&1; then
    sudo apt-get update -y
    sudo apt-get install -y docker-compose-plugin
fi

echo "=== [3/4] Construyendo e iniciando 5 Microservicios + Gateway + Redis ==="
sudo docker compose -f "$COMPOSE_FILE" up -d --build

echo "=== [4/4] Verificando estado de salud del Gateway ==="
sleep 4
curl -fsS http://127.0.0.1:8080/health || echo "[!] El contenedor aún está inicializando; revisa 'sudo docker compose -f $COMPOSE_FILE logs -f'"
echo ""
echo "[OK] Clúster AWS Opción B activo en puerto 8080."

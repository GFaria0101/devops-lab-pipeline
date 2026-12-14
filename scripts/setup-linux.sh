#!/usr/bin/env bash
# Instala as ferramentas do laboratório em Ubuntu/Debian (ou WSL2 com Ubuntu).
# Uso: sudo ./scripts/setup-linux.sh
set -euo pipefail

KUBECTL_VERSION="v1.31.2"
KIND_VERSION="v0.25.0"
ARCH="$(dpkg --print-architecture)"

log() { echo -e "\n\033[1;34m==> $*\033[0m"; }

if [[ $EUID -ne 0 ]]; then
  echo "Execute como root: sudo $0" >&2
  exit 1
fi

log "Pacotes básicos"
apt-get update
apt-get install -y ca-certificates curl gnupg lsb-release git make python3 python3-venv unzip

log "Docker Engine"
if ! command -v docker >/dev/null; then
  install -m 0755 -d /etc/apt/keyrings
  . /etc/os-release
  curl -fsSL "https://download.docker.com/linux/${ID}/gpg" -o /etc/apt/keyrings/docker.asc
  echo "deb [arch=${ARCH} signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/${ID} ${VERSION_CODENAME} stable" \
    > /etc/apt/sources.list.d/docker.list
  apt-get update
  apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi
# Permite usar docker sem sudo (requer novo login)
if [[ -n "${SUDO_USER:-}" ]]; then
  usermod -aG docker "$SUDO_USER"
fi

log "kubectl ${KUBECTL_VERSION}"
curl -fsSLo /usr/local/bin/kubectl "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/${ARCH}/kubectl"
chmod +x /usr/local/bin/kubectl

log "kind ${KIND_VERSION}"
curl -fsSLo /usr/local/bin/kind "https://kind.sigs.k8s.io/dl/${KIND_VERSION}/kind-linux-${ARCH}"
chmod +x /usr/local/bin/kind

log "Terraform"
if ! command -v terraform >/dev/null; then
  curl -fsSL https://apt.releases.hashicorp.com/gpg | gpg --dearmor -o /usr/share/keyrings/hashicorp.gpg
  echo "deb [signed-by=/usr/share/keyrings/hashicorp.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" \
    > /etc/apt/sources.list.d/hashicorp.list
  apt-get update
  apt-get install -y terraform
fi

log "Versões instaladas"
docker --version
docker compose version
kubectl version --client
kind version
terraform version | head -n1
git --version

echo -e "\nPronto! Faça logout/login para usar o docker sem sudo."

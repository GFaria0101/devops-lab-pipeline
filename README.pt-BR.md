# Laboratório DevOps — Linux · Git · Docker · Kubernetes · Jenkins · Terraform · Prometheus · Grafana

[English](README.md) · **Português (Brasil)**

Projeto prático de ponta a ponta: uma API Python é versionada no **Git**, testada e
empacotada pelo **Jenkins** em uma imagem **Docker**, publicada em um cluster
**Kubernetes** provisionado com **Terraform**, e monitorada por **Prometheus** com
dashboards no **Grafana** — tudo rodando localmente em uma máquina **Linux**.

## Arquitetura

```
  dev ──git push────► GitHub
                            │ (poll a cada 2 min)
                            ▼
                   ┌──────────────────┐
                   │     Jenkins      │  lint + pytest → docker build → kind load
                   └────────┬─────────┘  → kubectl apply → smoke test (rollback se falhar)
                            ▼
  ┌──────────── Cluster Kubernetes (kind) — criado pelo Terraform ────────────┐
  │  ns devops-lab                     ns monitoring (Helm kube-prometheus-stack)│
  │  ┌──────────────┐  /metrics   ┌────────────┐      ┌─────────┐             │
  │  │ app (2 pods) │◄────────────│ Prometheus │◄─────│ Grafana │             │
  │  └──────────────┘ ServiceMon. └────────────┘      └─────────┘             │
  │     :30080                     :30090 + alertas     :30030 + dashboard    │
  └────────────────────────────────────────────────────────────────────────────┘
```

| Ferramenta | Onde aparece |
|---|---|
| **Linux** | `scripts/setup-linux.sh` (instala tudo), `Makefile`, scripts bash, imagem com usuário não-root |
| **Git** | Versionamento, `.gitignore`/`.gitattributes`, Jenkins faz checkout e *poll* do repositório no GitHub a cada 2 min |
| **Docker** | `Dockerfile` multi-stage, `docker-compose.yml` (ambiente rápido), Jenkins em container |
| **Kubernetes** | `k8s/` — Deployment com probes/limites/rolling update, Service, ServiceMonitor, PrometheusRule |
| **Jenkins** | `Jenkinsfile` (pipeline declarativo) + `jenkins/` (imagem, plugins, JCasC com job pré-criado) |
| **Terraform** | `terraform/` — cria o cluster kind e instala Prometheus+Grafana via Helm + dashboard |
| **Prometheus** | Métricas da app (`/metrics`), scrape, regras de alerta (app fora, erro >5%, p95 >500ms) |
| **Grafana** | Datasource e dashboard provisionados como código |

## Estrutura

```
.
├── app/                    # API Flask instrumentada (prometheus_client)
├── tests/                  # Testes pytest
├── Dockerfile              # Imagem multi-stage, não-root, com HEALTHCHECK
├── docker-compose.yml      # App + Prometheus + Grafana (modo rápido)
├── k8s/                    # Manifestos Kubernetes (kustomize)
├── terraform/              # Cluster kind + kube-prometheus-stack
├── jenkins/                # Jenkins com Docker CLI, kubectl, kind e JCasC
├── Jenkinsfile             # Pipeline CI/CD
├── monitoring/             # Configuração do Prometheus e Grafana
├── scripts/                # Setup do Linux e gerador de carga
└── Makefile                # Atalhos (make help)
```

## Pré-requisitos

Ubuntu 22.04/24.04 (ou **WSL2 com Ubuntu** no Windows), ~8 GB de RAM livres.

```bash
git clone https://github.com/GFaria0101/devops-lab-pipeline.git
cd devops-lab-pipeline
make setup        # instala Docker, kubectl, kind, Terraform (pede sudo)
# faça logout/login para usar docker sem sudo
```

## Modo 1 — Rápido (só Docker Compose)

```bash
make compose-up
./scripts/load-test.sh http://localhost:5000 120
```

- App: http://localhost:5000
- Prometheus: http://localhost:9090 (veja *Alerts*)
- Grafana: http://localhost:3000 (admin/admin) → pasta **DevOps Lab**

## Modo 2 — Completo (Terraform + Kubernetes + Jenkins)

```bash
# 1. Infraestrutura como código
make infra-up                 # cluster kind + Prometheus + Grafana (~5 min)
kubectl get nodes

# 2. Git: o Jenkins lê o código direto do GitHub (branch main).
#    Para usar um fork:  export GIT_REPO_URL=https://github.com/<voce>/devops-lab-pipeline.git

# 3. Jenkins (já vem com usuário admin e o job "devops-lab" criados)
make jenkins-up               # http://localhost:8088  (admin/admin)
#    Abra o job "devops-lab" → "Build with Parameters" (ou espere o poll do Git)

# 4. Gere tráfego e veja os gráficos/alertas
make load-test
make urls
```

| Serviço | URL |
|---|---|
| App no Kubernetes | http://localhost:30080 |
| Grafana | http://localhost:30030 (admin / `grafana_admin_password`) |
| Prometheus | http://localhost:30090 |
| Jenkins | http://localhost:8088 |

### Ciclo de CI/CD na prática

1. Altere algo em `app/app.py` (ex.: a mensagem do `/`).
2. `git commit -am "feat: nova mensagem" && git push`
3. Em até 2 minutos o Jenkins detecta o push no GitHub, roda os testes, constrói
   `devops-lab-app:<build>-<sha>`, faz o deploy com *rolling update* e valida.
4. Se algo falhar, o pipeline executa `kubectl rollout undo` automaticamente.

### Endpoints da API

| Rota | Descrição |
|---|---|
| `/` | Versão da aplicação |
| `/health`, `/ready` | Liveness / readiness probes |
| `/api/items`, `/api/items/<id>` | Lista os itens ou busca um pelo id (404 se não existir) |
| `/api/slow` | Latência aleatória (0,1–1,5 s) → dispara alerta de p95 |
| `/api/flaky` | Falha 20% das vezes (`ERROR_RATE`) → dispara alerta de erros |
| `/metrics` | Métricas no formato Prometheus |

## Limpeza

```bash
make jenkins-down
make infra-down
make compose-down
```

## Observações

- Jenkins roda como `root` e acessa o `docker.sock` **apenas para laboratório**; em
  produção use agentes dedicados e um registry (ECR, GHCR, Harbor) no lugar do `kind load`.
- O estado do Terraform fica local; em equipe, use um backend remoto (S3, GCS, Terraform Cloud).
- Para trocar o kind por um cluster na nuvem (EKS/GKE/AKS), basta substituir o recurso
  `kind_cluster` pelo módulo do provedor — o restante (Helm, manifests, pipeline) é igual.

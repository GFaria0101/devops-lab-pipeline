# DevOps Lab — Linux · Git · Docker · Kubernetes · Jenkins · Terraform · Prometheus · Grafana

**English** · [Português (Brasil)](README.pt-BR.md)

An end-to-end hands-on project: a Python API is versioned in **Git**, tested and
packaged by **Jenkins** into a **Docker** image, deployed to a **Kubernetes** cluster
provisioned with **Terraform**, and monitored by **Prometheus** with dashboards in
**Grafana** — all running locally on a **Linux** machine.

## Architecture

```
  dev ──git push────► GitHub
                            │ (polled every 2 min)
                            ▼
                   ┌──────────────────┐
                   │     Jenkins      │  lint + pytest → docker build → kind load
                   └────────┬─────────┘  → kubectl apply → smoke test (rollback on failure)
                            ▼
  ┌────────────── Kubernetes cluster (kind) — created by Terraform ───────────┐
  │  ns devops-lab                     ns monitoring (Helm kube-prometheus-stack)│
  │  ┌──────────────┐  /metrics   ┌────────────┐      ┌─────────┐             │
  │  │ app (2 pods) │◄────────────│ Prometheus │◄─────│ Grafana │             │
  │  └──────────────┘ ServiceMon. └────────────┘      └─────────┘             │
  │     :30080                     :30090 + alerts      :30030 + dashboard    │
  └────────────────────────────────────────────────────────────────────────────┘
```

| Tool | Where it shows up |
|---|---|
| **Linux** | `scripts/setup-linux.sh` (installs everything), `Makefile`, bash scripts, image running as a non-root user |
| **Git** | Version control, `.gitignore`/`.gitattributes`, Jenkins checks out and polls the GitHub repository every 2 min |
| **Docker** | Multi-stage `Dockerfile`, `docker-compose.yml` (quick environment), Jenkins in a container |
| **Kubernetes** | `k8s/` — Deployment with probes/limits/rolling update, Service, ServiceMonitor, PrometheusRule |
| **Jenkins** | `Jenkinsfile` (declarative pipeline) + `jenkins/` (image, plugins, JCasC with a pre-created job) |
| **Terraform** | `terraform/` — creates the kind cluster and installs Prometheus + Grafana via Helm, plus the dashboard |
| **Prometheus** | App metrics (`/metrics`), scraping, alert rules (app down, errors >5%, p95 >500 ms) |
| **Grafana** | Data source and dashboard provisioned as code |

## Layout

```
.
├── app/                    # Instrumented Flask API (prometheus_client)
├── tests/                  # pytest tests
├── Dockerfile              # Multi-stage, non-root image with HEALTHCHECK
├── docker-compose.yml      # App + Prometheus + Grafana (quick mode)
├── k8s/                    # Kubernetes manifests (kustomize)
├── terraform/              # kind cluster + kube-prometheus-stack
├── jenkins/                # Jenkins with Docker CLI, kubectl, kind and JCasC
├── Jenkinsfile             # CI/CD pipeline
├── monitoring/             # Prometheus and Grafana configuration
├── scripts/                # Linux setup and load generator
└── Makefile                # Shortcuts (make help)
```

## Prerequisites

Ubuntu 22.04/24.04 (or **WSL2 with Ubuntu** on Windows), ~8 GB of free RAM.

```bash
git clone https://github.com/GFaria0101/devops-lab-pipeline.git
cd devops-lab-pipeline
make setup        # installs Docker, kubectl, kind, Terraform (asks for sudo)
# log out and back in to use docker without sudo
```

## Mode 1 — Quick (Docker Compose only)

```bash
make compose-up
./scripts/load-test.sh http://localhost:5000 120
```

- App: http://localhost:5000
- Prometheus: http://localhost:9090 (see *Alerts*)
- Grafana: http://localhost:3000 (admin/admin) → **DevOps Lab** folder

## Mode 2 — Full (Terraform + Kubernetes + Jenkins)

```bash
# 1. Infrastructure as code
make infra-up                 # kind cluster + Prometheus + Grafana (~5 min)
kubectl get nodes

# 2. Git: Jenkins reads the code straight from GitHub (main branch).
#    To use a fork:  export GIT_REPO_URL=https://github.com/<you>/devops-lab-pipeline.git

# 3. Jenkins (comes with the admin user and the "devops-lab" job already created)
make jenkins-up               # http://localhost:8088  (admin/admin)
#    Open the "devops-lab" job → "Build with Parameters" (or wait for the Git poll)

# 4. Generate traffic and watch the charts/alerts
make load-test
make urls
```

| Service | URL |
|---|---|
| App on Kubernetes | http://localhost:30080 |
| Grafana | http://localhost:30030 (admin / `grafana_admin_password`) |
| Prometheus | http://localhost:30090 |
| Jenkins | http://localhost:8088 |

### The CI/CD loop in practice

1. Change something in `app/app.py` (e.g. the `/` message).
2. `git commit -am "feat: new message" && git push`
3. Within 2 minutes Jenkins detects the push on GitHub, runs the tests, builds
   `devops-lab-app:<build>-<sha>`, deploys it with a *rolling update* and validates it.
4. If anything fails, the pipeline runs `kubectl rollout undo` automatically.

### API endpoints

| Route | Description |
|---|---|
| `/` | Application version |
| `/health`, `/ready` | Liveness / readiness probes |
| `/api/items`, `/api/items/<id>` | Lists items or fetches one by id (404 if missing) |
| `/api/slow` | Random latency (0.1–1.5 s) → triggers the p95 alert |
| `/api/flaky` | Fails 20% of the time (`ERROR_RATE`) → triggers the error alert |
| `/metrics` | Metrics in Prometheus format |

## Cleanup

```bash
make jenkins-down
make infra-down
make compose-down
```

## Notes

- Jenkins runs as `root` and uses `docker.sock` **for lab purposes only**; in
  production, use dedicated agents and a registry (ECR, GHCR, Harbor) instead of `kind load`.
- Terraform state is kept locally; for team use, configure a remote backend (S3, GCS, Terraform Cloud).
- To swap kind for a cloud cluster (EKS/GKE/AKS), replace the `kind_cluster` resource
  with the provider's module — everything else (Helm, manifests, pipeline) stays the same.

.DEFAULT_GOAL := help
SHELL := /bin/bash

IMAGE   ?= devops-lab-app
CLUSTER ?= devops-lab

.PHONY: help setup test compose-up compose-down infra-up infra-down \
        deploy jenkins-up jenkins-down load-test urls clean

help: ## Lista os comandos disponíveis
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | \
	  awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2}'

setup: ## Instala Docker, kubectl, kind e Terraform (Ubuntu/Debian)
	sudo bash scripts/setup-linux.sh

test: ## Roda lint e testes unitários
	python3 -m venv .venv && . .venv/bin/activate && \
	pip install -q -r requirements-dev.txt && \
	flake8 app tests --max-line-length=100 && pytest -v

compose-up: ## Sobe app + Prometheus + Grafana com Docker Compose
	docker compose up -d --build
	@echo "App: http://localhost:5000 | Prometheus: http://localhost:9090 | Grafana: http://localhost:3000"

compose-down: ## Derruba o ambiente Docker Compose
	docker compose down -v

infra-up: ## Terraform: cria cluster kind + Prometheus/Grafana
	cd terraform && terraform init && terraform apply -auto-approve

infra-down: ## Terraform: destrói toda a infraestrutura
	cd terraform && terraform destroy -auto-approve

deploy: ## Deploy manual no cluster (sem Jenkins)
	docker build -t $(IMAGE):latest .
	kind load docker-image $(IMAGE):latest --name $(CLUSTER)
	kubectl apply -k k8s/
	kubectl -n devops-lab rollout restart deployment/$(IMAGE)
	kubectl -n devops-lab rollout status deployment/$(IMAGE) --timeout=180s

jenkins-up: ## Sobe o Jenkins (http://localhost:8088)
	docker compose -f jenkins/docker-compose.yml up -d --build

jenkins-down: ## Derruba o Jenkins
	docker compose -f jenkins/docker-compose.yml down

load-test: ## Gera tráfego no app do cluster (URL=... DURATION=...)
	bash scripts/load-test.sh $(or $(URL),http://localhost:30080) $(or $(DURATION),120)

urls: ## Mostra as URLs dos serviços
	@echo "Kubernetes -> App: http://localhost:30080 | Grafana: http://localhost:30030 | Prometheus: http://localhost:30090"
	@echo "Jenkins    -> http://localhost:8088"
	@echo "Compose    -> App: http://localhost:5000 | Grafana: http://localhost:3000 | Prometheus: http://localhost:9090"

clean: ## Remove arquivos temporários
	rm -rf .venv .pytest_cache reports **/__pycache__

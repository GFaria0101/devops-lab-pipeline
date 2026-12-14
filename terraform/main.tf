# -----------------------------------------------------------------------------
# 1) Cluster Kubernetes local com kind (Kubernetes-in-Docker)
# -----------------------------------------------------------------------------
resource "kind_cluster" "this" {
  name            = var.cluster_name
  node_image      = var.kubernetes_version
  wait_for_ready  = true
  kubeconfig_path = pathexpand("~/.kube/config")

  kind_config {
    kind        = "Cluster"
    api_version = "kind.x-k8s.io/v1alpha4"

    node {
      role = "control-plane"

      # NodePorts expostos no host Linux
      extra_port_mappings {
        container_port = 30080 # aplicação
        host_port      = 30080
      }
      extra_port_mappings {
        container_port = 30030 # Grafana
        host_port      = 30030
      }
      extra_port_mappings {
        container_port = 30090 # Prometheus
        host_port      = 30090
      }
    }

    node {
      role = "worker"
    }
  }
}

provider "kubernetes" {
  host                   = kind_cluster.this.endpoint
  client_certificate     = kind_cluster.this.client_certificate
  client_key             = kind_cluster.this.client_key
  cluster_ca_certificate = kind_cluster.this.cluster_ca_certificate
}

provider "helm" {
  kubernetes {
    host                   = kind_cluster.this.endpoint
    client_certificate     = kind_cluster.this.client_certificate
    client_key             = kind_cluster.this.client_key
    cluster_ca_certificate = kind_cluster.this.cluster_ca_certificate
  }
}

# -----------------------------------------------------------------------------
# 2) Stack de observabilidade: Prometheus Operator + Prometheus + Grafana
# -----------------------------------------------------------------------------
resource "kubernetes_namespace" "monitoring" {
  metadata {
    name = var.monitoring_namespace
  }
}

resource "helm_release" "kube_prometheus_stack" {
  name       = "kube-prometheus-stack"
  repository = "https://prometheus-community.github.io/helm-charts"
  chart      = "kube-prometheus-stack"
  version    = var.kube_prometheus_stack_version
  namespace  = kubernetes_namespace.monitoring.metadata[0].name
  timeout    = 600

  values = [yamlencode({
    prometheus = {
      service = { type = "NodePort", nodePort = 30090 }
      prometheusSpec = {
        # Descobre ServiceMonitors/PrometheusRules de qualquer namespace,
        # mesmo sem o label "release" do chart
        serviceMonitorSelectorNilUsesHelmValues = false
        podMonitorSelectorNilUsesHelmValues     = false
        ruleSelectorNilUsesHelmValues           = false
        retention                               = "7d"
      }
    }
    grafana = {
      adminPassword = var.grafana_admin_password
      service       = { type = "NodePort", nodePort = 30030 }
      sidecar = {
        dashboards = { enabled = true, label = "grafana_dashboard", searchNamespace = "ALL" }
      }
    }
    alertmanager = { enabled = true }

    # No kind, etcd, scheduler, controller-manager e kube-proxy expõem métricas
    # só em 127.0.0.1 dentro do nó: o Prometheus não alcança e dispara alarmes
    # falsos (TargetDown, etcdMembersDown...). Desliga a coleta e as regras deles.
    kubeEtcd              = { enabled = false }
    kubeScheduler         = { enabled = false }
    kubeControllerManager = { enabled = false }
    kubeProxy             = { enabled = false }
    defaultRules = {
      rules = {
        etcd                   = false
        kubeSchedulerAlerting  = false
        kubeSchedulerRecording = false
        kubeControllerManager  = false
        kubeProxy              = false
      }
    }
  })]
}

# -----------------------------------------------------------------------------
# 3) Dashboard da aplicação carregado automaticamente no Grafana (sidecar)
# -----------------------------------------------------------------------------
resource "kubernetes_config_map" "app_dashboard" {
  metadata {
    name      = "devops-lab-app-dashboard"
    namespace = kubernetes_namespace.monitoring.metadata[0].name
    labels = {
      grafana_dashboard = "1"
    }
  }

  data = {
    "devops-lab-app.json" = file("${path.module}/../monitoring/grafana/dashboards/devops-lab-app.json")
  }

  depends_on = [helm_release.kube_prometheus_stack]
}

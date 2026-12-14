variable "cluster_name" {
  description = "Nome do cluster kind"
  type        = string
  default     = "devops-lab"
}

variable "kubernetes_version" {
  description = "Imagem do node kind (versão do Kubernetes)"
  type        = string
  default     = "kindest/node:v1.31.2"
}

variable "monitoring_namespace" {
  description = "Namespace do Prometheus/Grafana"
  type        = string
  default     = "monitoring"
}

variable "kube_prometheus_stack_version" {
  description = "Versão do chart Helm kube-prometheus-stack"
  type        = string
  default     = "65.1.1"
}

variable "grafana_admin_password" {
  description = "Senha do admin do Grafana"
  type        = string
  sensitive   = true
  default     = "admin"
}

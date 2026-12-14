output "cluster_name" {
  value = kind_cluster.this.name
}

output "kubeconfig_path" {
  value = kind_cluster.this.kubeconfig_path
}

output "urls" {
  value = {
    app        = "http://localhost:30080"
    grafana    = "http://localhost:30030 (admin / senha definida em grafana_admin_password)"
    prometheus = "http://localhost:30090"
  }
}

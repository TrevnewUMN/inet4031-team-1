# [PREDICT ONLY] capstone: PodDisruptionBudgets for Flask and nginx.
# Live objects created with kubectl apply -f capstone/networking-cloud/manifests/{flask,nginx}-pdb.yaml
# We do not run tofu on the shared VM.

resource "kubernetes_pod_disruption_budget_v1" "flask" {
  metadata {
    name      = "flask-pdb"
    namespace = "default"
    labels = {
      app = "flask"
    }
  }
  spec {
    min_available = 1
    selector {
      match_labels = {
        app = "flask"
      }
    }
  }
}

resource "kubernetes_pod_disruption_budget_v1" "nginx" {
  metadata {
    name      = "nginx-pdb"
    namespace = "default"
    labels = {
      app = "nginx"
    }
  }
  spec {
    min_available = 1
    selector {
      match_labels = {
        app = "nginx"
      }
    }
  }
}

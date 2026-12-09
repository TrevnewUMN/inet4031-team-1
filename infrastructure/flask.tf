resource "kubernetes_deployment" "flask" {
  # [PREDICT ONLY] capstone: the HPA owns the replica count, so OpenTofu should not reset it
  lifecycle {
    ignore_changes = [spec[0].replicas]
  }

  metadata {
    name      = "flask"
    namespace = "default"
    labels = {
      app = "flask"
    }
  }

  spec {
    replicas = 3

    selector {
      match_labels = {
        app = "flask"
      }
    }

    strategy {
      type = "RollingUpdate"

      rolling_update {
        max_surge       = "1"
        max_unavailable = "0"
      }
    }

    template {
      metadata {
        labels = {
          app = "flask"
        }
      }

      spec {
        service_account_name            = "flask-app"
        automount_service_account_token = false
        enable_service_links            = false

        # [PREDICT ONLY] capstone: spread Flask pods across nodes (live change made with kubectl patch)
        topology_spread_constraint {
          max_skew           = 1
          topology_key       = "kubernetes.io/hostname"
          when_unsatisfiable = "ScheduleAnyway"
          label_selector {
            match_labels = {
              app = "flask"
            }
          }
        }

        container {
          name              = "flask"
          image             = "team1-flask:latest"
          image_pull_policy = "IfNotPresent"

          env_from {
            secret_ref {
              name = "flask-credentials"
            }
          }

          port {
            container_port = 5000
          }

          liveness_probe {
            exec {
              command = ["curl", "-f", "http://localhost:5000/health"]
            }
            failure_threshold = 6
            period_seconds    = 10
            timeout_seconds   = 10
          }

          # [PREDICT ONLY] capstone: readiness probe (live change made with kubectl patch)
          readiness_probe {
            exec {
              command = ["curl", "-f", "http://localhost:5000/health"]
            }
            failure_threshold = 3
            period_seconds    = 5
            timeout_seconds   = 5
          }

          resources {
            limits = {
              cpu    = "100m" # was 500m; the live cluster runs 100m (found with kubectl diff, Dec 2)
              memory = "256Mi"
            }
            requests = {
              cpu    = "100m"
              memory = "128Mi"
            }
          }

          security_context {
            allow_privilege_escalation = false
            read_only_root_filesystem  = true
            run_as_non_root            = true
            run_as_user                = 1000

            capabilities {
              drop = ["ALL"]
            }
          }
        }
      }
    }
  }
}

resource "kubernetes_service" "flask" {
  metadata {
    name      = "flask"
    namespace = "default"
    labels = {
      app = "flask"
    }
    annotations = {
      "prometheus.io/scrape" = "true"
      "prometheus.io/port"   = "5000"
      "prometheus.io/path"   = "/metrics"
    }
  }

  spec {
    selector = {
      app = "flask"
    }

    port {
      name        = "5000"
      port        = 5000
      target_port = 5000
    }
  }
}

# [PREDICT ONLY] capstone: Flask autoscaler (live object created with kubectl apply -f capstone/networking-cloud/manifests/flask-hpa.yaml)
resource "kubernetes_horizontal_pod_autoscaler_v2" "flask" {
  metadata {
    name      = "flask"
    namespace = "default"
    labels = {
      app = "flask"
    }
  }

  spec {
    min_replicas = 2
    max_replicas = 4

    scale_target_ref {
      api_version = "apps/v1"
      kind        = "Deployment"
      name        = "flask"
    }

    metric {
      type = "Resource"
      resource {
        name = "cpu"
        target {
          type                = "Utilization"
          average_utilization = 60
        }
      }
    }
  }
}

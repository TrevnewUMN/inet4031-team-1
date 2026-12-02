#!/usr/bin/env bash
# Rebuild the Team 1 app and the Networking & Cloud capstone on a CLEAN VM.
# Usage, from the repo root:  bash capstone/networking-cloud/scripts/rebuild.sh
# Rules (Shared VM rebuild): no sudo, no tofu, no Ansible. Tools are pre-installed.
# It refuses to run if a "team1" cluster already exists, so it can never overwrite
# the live cluster's secrets or settings.
set -euo pipefail

CLUSTER=team1
PORT=8091
SUBNET=100.97.1.0/24
IMAGE=team1-flask:latest
CAP=capstone/networking-cloud

step() { echo; echo "=== $(date +%T) $*"; }

[ -f README.md ] && [ -d manifests ] || { echo "Run this from the repo root."; exit 1; }

step "0. Tools"
for t in docker k3d kubectl helm k6 curl; do
  command -v "$t" >/dev/null || { echo "Missing tool: $t (ask the TA; do not install with sudo)"; exit 1; }
done

if k3d cluster list 2>/dev/null | awk 'NR>1 {print $1}' | grep -qx "$CLUSTER"; then
  echo "A cluster named $CLUSTER already exists. This script is for a clean VM only. Stopping."
  exit 1
fi

step "1. Cluster: 1 server, 2 agents, app on port $PORT, subnet $SUBNET"
k3d cluster create "$CLUSTER" --servers 1 --agents 2 \
  --port "$PORT:80@loadbalancer" \
  --k3s-arg "--disable=traefik@server:0" \
  --subnet "$SUBNET"
kubectl config use-context "k3d-$CLUSTER"
for i in $(seq 1 36); do [ "$(kubectl get nodes --no-headers 2>/dev/null | wc -l)" -ge 3 ] && break; sleep 5; done
kubectl wait --for=condition=Ready nodes --all --timeout=180s

step "2. Flask image: build and import into the cluster"
docker build --network host -t "$IMAGE" week-2/app
k3d image import "$IMAGE" -c "$CLUSTER"

step "3. App: database, Flask, nginx, Secrets, RBAC, NetworkPolicies (manifests/)"
kubectl apply -f manifests/

step "4. Capstone: Flask autoscaler and PodDisruptionBudgets"
kubectl apply -f "$CAP/manifests/flask-hpa.yaml" -f "$CAP/manifests/flask-pdb.yaml" -f "$CAP/manifests/nginx-pdb.yaml"

step "5. Wait for the app"
kubectl rollout status deployment/db --timeout=300s
kubectl rollout status deployment/flask --timeout=300s
kubectl rollout status deployment/nginx --timeout=300s

step "6. Prometheus in the monitoring namespace (Week 5 chart and values)"
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null 2>&1 || true
helm repo update prometheus-community >/dev/null
helm upgrade --install prometheus prometheus-community/prometheus --version 29.35.0 \
  --namespace monitoring --create-namespace -f week-5/prometheus-values.yaml

step "Done. Next: bash $CAP/scripts/proof-of-life.sh"

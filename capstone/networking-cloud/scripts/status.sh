#!/usr/bin/env bash
# Quick status check: nodes, Flask/nginx pods, HPA, PDBs, and response codes and times.
# Usage, from the repo root:  bash capstone/networking-cloud/scripts/status.sh
PORT=8091
echo "== $(date +%T)  context: $(kubectl config current-context)"
kubectl get nodes
echo
kubectl get pods -l 'app in (flask,nginx)' -o wide
echo
kubectl get hpa,pdb
echo
for path in /health /api/incidents; do
  curl -s -o /dev/null -m 15 -w "$path -> %{http_code} in %{time_total}s\n" "http://localhost:$PORT$path"
done

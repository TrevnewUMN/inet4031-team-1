#!/usr/bin/env bash
# Proof of life for the Networking & Cloud track (from the capstone guide's REBUILD.md):
# three nodes Ready; the HPA and PodDisruptionBudgets exist; /health returns 200 on our
# Kubernetes port; a 60-second k6 run completes.
# Usage, from the repo root:  bash capstone/networking-cloud/scripts/proof-of-life.sh
set -u
PORT=8091
CAP=capstone/networking-cloud
FAIL=0
check() { if [ "$1" = ok ]; then echo "PASS  $2"; else echo "FAIL  $2"; FAIL=1; fi; }

echo "## Proof of life - $(date)"
echo "# Context: $(kubectl config current-context)"

kubectl get nodes
READY=$(kubectl get nodes --no-headers 2>/dev/null | awk '$2=="Ready"' | wc -l)
[ "$READY" -eq 3 ] && check ok "3 nodes Ready" || check no "3 nodes Ready (found $READY)"

kubectl get hpa flask >/dev/null 2>&1 && check ok "HPA flask exists" || check no "HPA flask exists"
kubectl get pdb flask-pdb nginx-pdb >/dev/null 2>&1 && check ok "PDBs flask-pdb and nginx-pdb exist" || check no "PDBs flask-pdb and nginx-pdb exist"
kubectl get hpa,pdb

CODE=$(curl -s -o /dev/null -w "%{http_code}" "http://localhost:$PORT/health")
[ "$CODE" = 200 ] && check ok "/health returns 200 on port $PORT" || check no "/health returns 200 on port $PORT (got $CODE)"

echo "# 60-second k6 run:"
if k6 run --quiet "$CAP/k6/proof-of-life.js"; then check ok "60-second k6 run completed"; else check no "60-second k6 run completed"; fi

echo
[ "$FAIL" -eq 0 ] && echo "PROOF OF LIFE: PASS" || echo "PROOF OF LIFE: FAIL"
exit "$FAIL"

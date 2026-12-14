#!/usr/bin/env bash
# Collect the capstone evidence the same way every time.
# Mostly read-only: the only change is one short-lived busybox test pod (64Mi limit)
# for the NetworkPolicy denied test, which is deleted right after.
#
# Usage, from the repo root:
#   bash capstone/networking-cloud/scripts/collect-evidence.sh
# Output: capstone/networking-cloud/evidence/collected-<date>-<time>/
# Commit that folder with a pull request when you want to keep it.

set -u
N=1                      # team number: the app port is 8090 + N
PORT=$((8090 + N))
SA=system:serviceaccount:default:flask-app
OUT="capstone/networking-cloud/evidence/collected-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$OUT"

# run FILE 'command' : saves the command, its output and its exit code
run() {
  local file="$1"; shift
  {
    echo "\$ $*"
    bash -c "$*" 2>&1
    echo "(exit code $?)"
    echo
  } >> "$OUT/$file"
}

echo "Collecting evidence into $OUT ..."

# 1. Cluster and nodes
run 01-cluster.txt 'date'
run 01-cluster.txt 'k3d cluster list'
run 01-cluster.txt 'kubectl get nodes -o wide'

# 2. Workloads
run 02-workloads.txt 'kubectl get deploy,svc,pods -n default -o wide'

# 3. Scaling and disruption budgets (criteria 1 and 3)
run 03-scaling.txt 'kubectl get hpa,pdb -n default'
run 03-scaling.txt 'kubectl describe hpa flask -n default'

# 4. Memory requests, limits and real use (criterion 5)
run 04-resources.txt "kubectl get deploy -n default -o custom-columns='NAME:.metadata.name,REPLICAS:.spec.replicas,MEM_REQUEST:.spec.template.spec.containers[*].resources.requests.memory,MEM_LIMIT:.spec.template.spec.containers[*].resources.limits.memory'"
run 04-resources.txt 'kubectl top pods -A'
run 04-resources.txt 'kubectl top nodes'
run 04-resources.txt 'free -h'

# 5. NetworkPolicies (criterion 4)
run 05-networkpolicies.txt 'kubectl get networkpolicy -n default'
run 05-networkpolicies.txt 'kubectl describe networkpolicy -n default'

# 6. RBAC: the Flask service account should only read ConfigMaps
run 06-rbac.txt 'kubectl get serviceaccount,role,rolebinding -n default'
for check in "get configmaps" "list configmaps" "get secrets" "list pods" "delete pods" "create deployments"; do
  run 06-rbac.txt "kubectl auth can-i $check -n default --as=$SA"
done
run 06-rbac.txt "kubectl auth can-i list pods -n kube-system --as=$SA"
echo "Expected: yes for get/list configmaps, no for everything else." >> "$OUT/06-rbac.txt"

# 7. NetworkPolicy test: allowed path and denied path
run 07-networkpolicy-test.txt "curl -s -o /dev/null -m 15 -w 'allowed (through nginx): /health -> %{http_code}\n' http://localhost:$PORT/health"
run 07-networkpolicy-test.txt "kubectl run evidence-netpol-test -n default --image=busybox:1.36 --restart=Never --labels=app=evidence-test --overrides='{\"spec\":{\"containers\":[{\"name\":\"evidence-netpol-test\",\"image\":\"busybox:1.36\",\"command\":[\"sleep\",\"60\"],\"resources\":{\"requests\":{\"memory\":\"16Mi\"},\"limits\":{\"memory\":\"64Mi\"}}}]}}'"
run 07-networkpolicy-test.txt 'kubectl wait -n default --for=condition=Ready pod/evidence-netpol-test --timeout=60s'
run 07-networkpolicy-test.txt 'kubectl exec -n default evidence-netpol-test -- wget -qO- -T 5 http://flask.default.svc.cluster.local:5000/health'
echo "Expected: the wget from the unlisted test pod fails (blocked by default-deny-ingress)." >> "$OUT/07-networkpolicy-test.txt"
run 07-networkpolicy-test.txt 'kubectl delete pod -n default evidence-netpol-test --wait=false'

# 8. Service discovery
run 08-dns.txt 'kubectl get svc nginx flask db -n default'
run 08-dns.txt 'kubectl exec -n default deploy/nginx -- nslookup flask.default.svc.cluster.local'
run 08-dns.txt 'kubectl exec -n default deploy/nginx -- nslookup db.default.svc.cluster.local'

# 9. Secret scan of the repository (only if gitleaks is installed)
if command -v gitleaks >/dev/null 2>&1; then
  run 09-gitleaks.txt "gitleaks detect --source . --no-banner --redact --report-format json --report-path $OUT/gitleaks-report.json"
else
  echo "gitleaks is not installed on this machine; secret scan skipped." > "$OUT/09-gitleaks.txt"
fi

echo "Done. Files:"
ls -1 "$OUT"

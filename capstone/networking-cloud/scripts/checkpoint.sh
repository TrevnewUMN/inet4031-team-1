#!/usr/bin/env bash
# Environment Checkpoint, the commands from the Networking & Cloud track README
# (Shared VM block, team 1, so the app port is 8090 + 1 = 8091).
# Usage, from the repo root:  bash capstone/networking-cloud/scripts/checkpoint.sh
N=1
echo "## Environment Checkpoint - $(date)"
k3d cluster list
echo; kubectl get nodes -o wide
echo; kubectl get deploy,svc,pods -n default
echo; kubectl get networkpolicy -n default
echo; kubectl get pods -n monitoring
echo; echo "health: $(curl -s -o /dev/null -m 15 -w '%{http_code}' "http://localhost:$((8090 + N))/health")"
echo; kubectl top nodes
echo; docker ps --filter name=k3d-team1-

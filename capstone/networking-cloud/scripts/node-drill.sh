#!/usr/bin/env bash
# Node drill (criterion 2): stop k3d-team1-agent-0 for at least 3 minutes under k6 traffic.
# Usage (from the repo root): bash capstone/networking-cloud/scripts/node-drill.sh <run-number>
# Defaults: 60 s of traffic before the stop, node down 210 s, k6 runs 7 min (the graded drill).
# Short demo version: PRE=20 DOWN=150 DRILL_DURATION=3m30s bash capstone/networking-cloud/scripts/node-drill.sh demo
# Only ever stops OUR agent node, never server-0, the load balancer, or other teams.
set -u
RUN=${1:-x}
PRE=${PRE:-60}
DOWN=${DOWN:-210}
export DRILL_DURATION=${DRILL_DURATION:-7m}
NODE=k3d-team1-agent-0
DIR=capstone/networking-cloud
E=$DIR/evidence
T=$E/drill-$RUN-times.txt

if kubectl get pods -o wide | grep '^db-' | grep Running | grep -q "$NODE"; then
  echo "db is on $NODE - use the other agent. Aborting."; exit 1
fi

# The nginx retry only protects nginx -> Flask. An nginx pod on the stopped node is not covered
# (the k3d load balancer has no retry), so move it first. See RUNBOOK.md, "Before a drill".
if kubectl get pods -l app=nginx -o wide --no-headers | grep -q "$NODE"; then
  echo "An nginx pod is on $NODE - move it first (RUNBOOK.md, 'Before a drill'). Aborting."; exit 1
fi

kubectl get pods -A -o wide > $E/drill-$RUN-before.txt
echo "## Node drill $RUN $(date)" > $T
( while true; do echo "== $(date +%T)"; kubectl get nodes --no-headers; kubectl get pods -l 'app in (flask,nginx)' -o wide --no-headers; kubectl get pdb --no-headers; sleep 15; done ) > $E/drill-$RUN-watch.txt 2>&1 &
W=$!

k6 run --quiet $DIR/k6/drill.js > $E/drill-$RUN-k6.txt 2>&1 &
K=$!
echo "k6 started   $(date +%T)" | tee -a $T

sleep $PRE
echo "stopping     $(date +%T)" | tee -a $T
k3d node stop $NODE
echo "STOPPED      $(date +%T)" | tee -a $T

sleep $DOWN
echo "starting     $(date +%T)" | tee -a $T
k3d node start $NODE
echo "STARTED      $(date +%T)" | tee -a $T

echo "waiting for k6 to finish..."
wait $K
kill $W
echo "k6 finished  $(date +%T)" | tee -a $T
echo; cat $T
echo; sed -n '/THRESHOLDS/,/TOTAL RESULTS/p' $E/drill-$RUN-k6.txt
echo; kubectl get nodes; kubectl get pods -l 'app in (flask,nginx)' -o wide

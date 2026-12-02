#!/usr/bin/env bash
# Node drill (criterion 2): stop k3d-team1-agent-0 for at least 3 minutes under k6 traffic.
# Usage (from the repo root): bash capstone/networking-cloud/scripts/node-drill.sh <run-number>
# Only ever stops OUR agent node, never server-0, the load balancer, or other teams.
set -u
RUN=${1:-x}
NODE=k3d-team1-agent-0
DIR=capstone/networking-cloud
E=$DIR/evidence
T=$E/drill-$RUN-times.txt

if kubectl get pods -o wide | grep '^db-' | grep Running | grep -q "$NODE"; then
  echo "db is on $NODE - use the other agent. Aborting."; exit 1
fi

kubectl get pods -A -o wide > $E/drill-$RUN-before.txt
echo "## Node drill $RUN $(date)" > $T
( while true; do echo "== $(date +%T)"; kubectl get nodes --no-headers; kubectl get pods -l 'app in (flask,nginx)' -o wide --no-headers; kubectl get pdb --no-headers; sleep 15; done ) > $E/drill-$RUN-watch.txt 2>&1 &
W=$!

k6 run --quiet $DIR/k6/drill.js > $E/drill-$RUN-k6.txt 2>&1 &
K=$!
echo "k6 started   $(date +%T)" | tee -a $T

sleep 60
echo "stopping     $(date +%T)" | tee -a $T
k3d node stop $NODE
echo "STOPPED      $(date +%T)" | tee -a $T

sleep 210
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

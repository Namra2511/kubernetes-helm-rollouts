#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
ns="hpa-check-${RANDOM}-${RANDOM}"
kubectl create namespace "$ns"
trap 'kubectl delete namespace "$ns" --wait=false' EXIT
k() { kubectl --namespace "$ns" "$@"; }

helm install web chart -n "$ns" --set autoscaling.enabled=true --wait --timeout 3m
k wait --for=jsonpath='{.status.readyReplicas}'=2 deployment/web --timeout=2m
k wait --for=condition=ScalingActive hpa/web --timeout=3m
echo "Before load"
k get hpa/web
k get deployment/web

# Busy loops end after 150 seconds even if the client disconnects.
pod=$(k get pod -l app.kubernetes.io/instance=web -o jsonpath='{.items[0].metadata.name}')
k exec "$pod" -- timeout 150 sh -c 'while :; do :; done' >/dev/null 2>&1 &
load_pid=$!
for ((i=0; i<30; i++)); do
  ready=$(k get deployment/web -o jsonpath='{.status.readyReplicas}')
  if (( ${ready:-0} > 2 )); then
    echo "Under load"
    k get hpa/web
    k get deployment/web
    echo "Scale-out verified with $ready ready replicas."
    exit 0
  fi
  if ! kill -0 "$load_pid" 2>/dev/null; then break; fi
  sleep 5
done
k describe hpa/web
echo "Scale-out was not observed" >&2
exit 1

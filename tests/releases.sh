#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
ns="rollout-check-${RANDOM}-${RANDOM}"
kubectl create namespace "$ns"
trap 'kubectl delete namespace "$ns" --wait=false' EXIT

k() { kubectl --namespace "$ns" "$@"; }
h() { helm --namespace "$ns" "$@"; }
expect_route() {
  local service=$1 expected=$2 actual
  for ((i=0; i<30; i++)); do
    actual=$(k exec probe -- wget -qO- -T 2 "http://$service" 2>/dev/null) || actual=""
    if [[ "$actual" == "$expected" ]]; then
      echo "$service served $actual"
      return
    fi
    sleep 2
  done
  echo "Expected $expected from $service, last response: $actual" >&2
  return 1
}

h install blue chart --wait --timeout 3m
k run probe --image=busybox:1.36.1 --restart=Never --command -- sleep 1800
k wait --for=condition=Ready pod/probe --timeout=90s
k apply -f examples/traffic-service.yaml
expect_route frontend blue

# A successful rolling upgrade changes the content of newly started pods.
h upgrade blue chart --set releaseLabel=blue-v2 --wait --timeout 2m
expect_route frontend blue-v2

# A bad readiness path stalls revision 3 while healthy revision 2 serves.
h upgrade blue chart --set readinessPath=/missing --set releaseLabel=broken
if k rollout status deployment/blue --timeout=15s; then
  echo "Expected the deliberately broken rollout to stall" >&2
  exit 1
fi
k get pods -l app.kubernetes.io/instance=blue
expect_route frontend blue-v2
h rollback blue 2 --wait --timeout 2m
k rollout status deployment/blue --timeout=90s
expect_route frontend blue-v2
h history blue

# Validate green independently, then move the stable Service in both directions.
h install green chart --set releaseLabel=green --wait --timeout 2m
expect_route green green
k patch service frontend -p '{"spec":{"selector":{"app.kubernetes.io/instance":"green"}}}'
expect_route frontend green
k patch service frontend -p '{"spec":{"selector":{"app.kubernetes.io/instance":"blue"}}}'
expect_route frontend blue-v2

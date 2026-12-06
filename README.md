# Kubernetes rollouts with Helm

This lab uses a small HTTP service to answer three questions: what happens to traffic when a release fails its readiness check, how can you switch between two releases, and does adding CPU load actually increase the number of ready replicas?

[Verification runs](https://github.com/Namra2511/kubernetes-helm-rollouts/actions/workflows/verify.yaml) · [Helm chart](chart) · [Release checks](tests/releases.sh) · [Autoscaling check](tests/autoscaling.sh)

## Run it locally

Use Docker, kind, kubectl and Helm 3. These commands create a disposable local cluster. No AWS account is required.

```bash
kind create cluster --name helm-lab --wait 2m
kubectl config use-context kind-helm-lab
helm lint --strict chart
bash tests/releases.sh
```

The script creates a temporary namespace, makes real HTTP requests through a ClusterIP Service, and removes the namespace when it exits. This is what its output checks:

| Exercise | Evidence |
| --- | --- |
| Rolling update | The stable Service returns `blue`, then `blue-v2` after a Helm upgrade. |
| Failed readiness probe | A deliberately incorrect probe path stalls the next rollout. The old replicas still answer a request. |
| Helm rollback | Helm restores revision 2. The deployment completes and the Service returns `blue-v2`. |
| Blue-green release | Both releases have separate selectors. A preview request reaches green, then the stable Service serves green after cutover and blue again after switching back. |

The chart starts two non-root BusyBox HTTP pods. Each pod writes its release label and probe responses to an emptyDir at startup. A rolling update allows one extra pod and keeps the desired number available. The three HTTP probes check startup, readiness and liveness separately. The release test samples responses at each stage. Continuous availability under load would need a separate measurement.

## CPU autoscaling

Install Metrics Server for your cluster and verify that `kubectl top nodes` returns CPU metrics. The [verification workflow](.github/workflows/verify.yaml) includes setup for its disposable kind cluster. Its kubelet TLS exception is specific to the local test environment.

```bash
bash tests/autoscaling.sh
```

The chart omits the Deployment replica count when HPA is enabled. The test waits for two ready replicas and an active autoscaler, then applies bounded CPU load to one pod. It passes only after more than two replicas are ready. The workflow log shows the HPA and Deployment before and during load. This checks pod scale-out. Node provisioning and scale-down timing are outside this test.

## Optional scheduling exercise

On a disposable **multi-node** cluster, choose a worker and set `NODE` to its name. The values file combines a toleration with a node selector so pods can run on the tainted worker and must match its label.

```bash
kubectl get nodes
kubectl label node "$NODE" workload=rollout-lab
kubectl taint node "$NODE" dedicated=rollout-lab:NoSchedule
helm install scheduled chart --namespace scheduling --create-namespace \
  -f examples/dedicated-node.yaml --wait
kubectl get pods -n scheduling -o wide
```

## Cleanup

```bash
kind delete cluster --name helm-lab
```

If the optional exercise used a different cluster, uninstall the `scheduled` release and remove the label and taint you added to its worker.

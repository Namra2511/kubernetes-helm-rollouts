# Kubernetes rollouts with Helm

The web service returns one line: the version that answered the request. That makes a rollout easy to inspect. Send a request to `frontend` and you can see whether it reached `blue`, `blue-v2`, or `green`.

## What happens when a release fails

The most useful check in [releases.sh](tests/releases.sh) is the upgrade from revision 2 to revision 3. Revision 2 serves `blue-v2`. Revision 3 points its readiness probe at `/missing`. Its container starts, but the pod never becomes ready.

The Deployment allows one extra pod during an update (`maxSurge: 1`) and requires both existing replicas to stay available (`maxUnavailable: 0`). In the [recorded run](https://github.com/Namra2511/kubernetes-helm-rollouts/actions/runs/47646406577/job/146072254934), the rollout timed out after 15 seconds. A request to `frontend` still returned `blue-v2`. The script then ran `helm rollback blue 2` and waited for the Deployment to finish.

The blue-green check uses the same endpoint. It starts a second Helm release, requests `green` directly, then changes the [frontend Service selector](examples/traffic-service.yaml). The next check gets `green` through `frontend`. Switching the selector back returns traffic to blue without reinstalling either release.

## Run the checks

You'll need Docker, kind, kubectl and Helm 3.

```bash
kind create cluster --name rollouts --wait 2m
kubectl config use-context kind-rollouts
helm lint --strict chart
bash tests/releases.sh
```

For the [autoscaling check](tests/autoscaling.sh), install Metrics Server first. The [workflow](.github/workflows/verify.yaml) includes the setup for kind. Once `kubectl top nodes` returns CPU metrics, run:

```bash
bash tests/autoscaling.sh
```

The script puts CPU load on one pod and counts **ready** replicas. In the recorded run that count went from **2 to 4**. With autoscaling enabled, the [Deployment template](chart/templates/deployment.yaml) leaves out `spec.replicas` so a Helm upgrade doesn't reset the replica count.

Both scripts remove their temporary namespaces. When you're done with the cluster:

```bash
kind delete cluster --name rollouts
```

For a multi-node cluster, [dedicated-node.yaml](examples/dedicated-node.yaml) shows how to place the pods on a tainted worker.

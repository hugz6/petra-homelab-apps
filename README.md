# Petra Homelab

Welcome to the heart of my homelab infrastructure! This repository serves as the central hub for **ArgoCD Infrastructure as Code (IaC)** and houses my **custom Helm Charts**.

## Repository Structure

The repository is organized into two main sections:

### 1. `argocd/`
Contains the declarative definitions for ArgoCD applications and projects.

- **`apps/`**: Application definitions for services.
- **`bootstrap/`**: Initial bootstrap manifests to kickstart the cluster.
- **`infra/`**: Application definitions for infrastructure components.

### 2. `helm-charts/`
Custom Helm charts developed specifically for this environment.

- **`frp/`**: Chart for the Fast Reverse Proxy.
- **`garlicdoor/`**: Custom application chart.

## Usage

To bootstrap a fresh cluster:

```bash
# 1. Proton Pass personal access token for External Secrets (viewer on the k8s vault).
#    The token goes straight from pass-cli to the Secret, it is never printed.
kubectl create namespace protonpass
pass-cli personal-access-token create --name k8s --expiration 1y --output json \
  | jq -j '.. | strings | select(startswith("pst_"))' \
  | kubectl -n protonpass create secret generic protonpass-pat --from-file=pat=/dev/stdin
pass-cli personal-access-token access grant --personal-access-token-name k8s --vault-name k8s --role viewer

# 2. ArgoCD itself (it then manages itself through argocd/infra/argocd).
helm install argocd argo-cd --repo https://argoproj.github.io/argo-helm --version <targetRevision of argocd/infra/argocd> \
  -n argocd --create-namespace -f argocd/infra/argocd/values.yaml \
  --set controller.metrics.serviceMonitor.enabled=false \
  --set repoServer.metrics.serviceMonitor.enabled=false \
  --set server.metrics.serviceMonitor.enabled=false

# 3. CRDs that cert-manager and kube-prometheus-stack need from each other (see the script).
./argocd/bootstrap/install-crds.sh

# 4. Projects and app-of-apps.
kubectl apply -f argocd/infra/argocd/resources/
kubectl apply -f argocd/bootstrap/bootstrap-infra.yaml
kubectl apply -f argocd/bootstrap/bootstrap-apps.yaml
```

The ServiceMonitors are off in step 2 because their CRD only exists after step 3;
ArgoCD turns them back on when it syncs itself.
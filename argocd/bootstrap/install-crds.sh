#!/usr/bin/env bash
# Installs the cert-manager and prometheus-operator CRDs before the app-of-apps.
#
# On a fresh cluster the two apps wait on each other: kube-prometheus-stack ships
# cert-manager Certificates, and cert-manager (like most charts here) ships
# ServiceMonitors. ArgoCD fails the whole sync when an API group is missing, so
# neither ever installs. With the CRDs in place first, both sync normally and take
# the CRDs over (same field manager as ArgoCD, so no apply conflict).
#
# Versions are read from the Applications so they always match.
set -euo pipefail
infra="$(cd "$(dirname "$0")/../infra" && pwd)"

version() { grep -m1 'targetRevision:' "$infra/$1/application.yaml" | awk '{print $2}'; }
apply() { kubectl apply --server-side --force-conflicts --field-manager=argocd-controller -f -; }

cm=$(version cert-manager)
echo "cert-manager $cm CRDs"
helm template cert-manager cert-manager --repo https://charts.jetstack.io --version "$cm" \
  --set crds.enabled=true $(printf -- '--show-only templates/crd-%s.yaml ' \
    acme.cert-manager.io_challenges acme.cert-manager.io_orders \
    cert-manager.io_certificaterequests cert-manager.io_certificates \
    cert-manager.io_clusterissuers cert-manager.io_issuers) | apply

kps=$(version kube-prometheus-stack)
echo "kube-prometheus-stack $kps CRDs"
helm show crds kube-prometheus-stack --repo https://prometheus-community.github.io/helm-charts \
  --version "$kps" | apply

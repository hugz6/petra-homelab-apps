# gitlab-runner secrets

`externalsecret-cache.yaml` (MinIO credentials for the distributed cache, from the
Proton Pass item `gitlab-minio`) is already here; the `gitlab-runner-cache` bucket
is created by the MinIO bucket job in the `gitlab` application.

What is missing is the runner authentication token, which only exists once a
runner has been created in a running GitLab (registration tokens are gone since
GitLab 18). Until then the runner pod waits for its secret.

1. In GitLab: Admin area > CI/CD > Runners > New instance runner. Tick
   "Run untagged jobs", create it, copy the `glrt-...` token.

2. Store it in Proton Pass, vault `k8s`, as a custom item `gitlab-runner` with a
   hidden field `runner-token`. The value goes through stdin, never the command line:

```bash
read -rs TOKEN   # paste the glrt-... token
jq -n --arg t "$TOKEN" '{title: "gitlab-runner", note: "Managed for Kubernetes (External Secrets)",
  sections: [{section_name: "kubernetes", fields: [{field_name: "runner-token", field_type: "hidden", value: $t}]}]}' \
| pass-cli item create custom --vault-name k8s --from-template -
unset TOKEN
```

3. Add `externalsecret-runner-token.yaml` next to this file. `remoteRef.key` is
   `VAULT/ITEM_TITLE`: share IDs differ between your account and the access token,
   names do not. Both keys are
   required: the chart projects `runner-token` **and** `runner-registration-token`
   from this secret, and a missing key fails the volume mount. The registration one
   stays empty.

```yaml
apiVersion: external-secrets.io/v1
kind: ExternalSecret
metadata:
  name: gitlab-runner-token
  namespace: gitlab-runner
spec:
  refreshInterval: 1h
  secretStoreRef:
    kind: ClusterSecretStore
    name: protonpass
  target:
    name: gitlab-runner-token
    template:
      engineVersion: v2
      data:
        runner-token: "{{ .runnerToken }}"
        runner-registration-token: ""
  data:
    - secretKey: runnerToken
      remoteRef:
        key: k8s/gitlab-runner
        property: runner-token
```

4. Commit and push. ArgoCD syncs the ExternalSecret, ESO creates the secret, the
   pod mounts it and the runner registers itself:

```bash
kubectl --context kubernetes-admin@cluster.local -n gitlab-runner logs deploy/gitlab-runner --tail=20
```

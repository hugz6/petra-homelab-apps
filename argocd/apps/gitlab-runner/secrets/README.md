# gitlab-runner secrets

`externalsecret-cache.yaml` (Garage S3 key for the distributed cache, from the
Proton Pass item `garage-gitlab-runner`) is already here; the key and the
`gitlab-runner-cache` bucket are created by the bootstrap job of the `garage` application.

`externalsecret-runner-token.yaml` holds the runner authentication token, from the
Proton Pass item `gitlab-runner`. That token only exists once a runner has been
created in a running GitLab (registration tokens are gone since GitLab 18), so on a
fresh GitLab the item must be recreated; until then the runner pod waits for its
secret. Steps 1-2 below, step 3 is already done.

1. Create an instance runner. In GitLab: Admin area > CI/CD > Runners > New
   instance runner, tick "Run untagged jobs", copy the `glrt-...` token. Or, without
   the UI, from the toolbox (step 2 then takes the token from this command's output):

```bash
kubectl -n gitlab exec deploy/gitlab-toolbox -c toolbox -- gitlab-rails runner '
r = Ci::Runners::CreateRunnerService.new(user: User.find_by_username("root"),
  params: { runner_type: "instance_type", description: "homelab-k8s", run_untagged: true }).execute
puts r.payload[:runner].token'
```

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

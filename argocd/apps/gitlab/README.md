# GitLab

Cloud-native GitLab (chart `gitlab` 10.6.3 / GitLab 19.6.2) on `gitlab.beutra.fr`,
container registry on `registry.beutra.fr`.

Chart 10 removed the bundled PostgreSQL, Redis and MinIO, so this app ships its
own datastores, and uses the cluster-wide Garage S3:

| Component | Where | Notes |
|---|---|---|
| PostgreSQL | `postgres/cnpg-cluster.yaml` | CNPG, 3 instances, **PG 17 pinned** (GitLab 19 supports 17 only) |
| Redis | `datastores/valkey.yaml` | Valkey 8, single node, 8Gi on 2 Longhorn replicas |
| Object storage | Garage (`argocd/infra/garage`) | shared S3; buckets and the `gitlab` key are created by its bootstrap job, key in Proton Pass `garage-gitlab` |

## First boot

1. Push; ArgoCD syncs datastores (wave -2), secrets (wave -3), then the chart.
   The `migrations` job waits for Postgres, so the first sync takes a while.
2. Get the generated root password:

```bash
kubectl get secret gitlab-gitlab-initial-root-password -n gitlab \
  -o jsonpath='{.data.password}' | base64 -d; echo
```

## SSO

Authentik OIDC ("Sign in with Authentik"), provider defined in
`argocd/infra/authentik/blueprints/applications.yaml`. Local root login stays
available. After changing blueprints, restart `deploy/authentik-worker` and
`deploy/authentik-server` so they are re-applied.

## Known limits

- **No git over SSH**: the frp tunnel only forwards 80/443, so `gitlab-shell` is
  disabled. Clone over HTTPS.
- **No outgoing email**: SMTP is not configured (`global.smtp`), so password
  resets and notifications do not leave the cluster.
- **Backups**: the official backup runs every night at 02:30
  (`gitlab-toolbox-backup` CronJob, last 7 kept) into the `gitlab-backups` bucket on
  Garage, repositories streamed by Gitaly (server-side); `garage-offsite` copies it
  to Backblaze B2 at 04:00. The backup leaves out the rails secrets, which live in
  Proton Pass `gitlab-rails-secret` (`secrets/externalsecret-rails.yaml`): a restore
  needs both. Manual run:
  `kubectl -n gitlab create job --from=cronjob/gitlab-toolbox-backup backup-manual`.
- KAS (agent server), Pages and Zoekt are disabled.

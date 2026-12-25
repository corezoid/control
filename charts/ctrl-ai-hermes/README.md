# ctrl-ai-hermes

Simulator AI (AI Console) agent runtime: [Hermes](https://github.com/NousResearch/hermes-agent) with sim-api's
`ai-hermes-local` (model gateway, MCP relay, tool hook) and the simulator-ai and corezoid MCP connectors.
ctrl-sim-api is its only client: it runs AI Console turns there (`config.ai`, `runtime: hermes`). Design, limits
and the meaning of every `HERMES_*` variable: sim-api `docs/simulator-ai-architecture.md`, "Розгортання на EKS".

All values are under `global.control.ctrl_ai_hermes` (root `values.yaml`); it is off by default.

## Image and deploy

`{global.imageRegistry}/{repotype | global.repotype}/ctrl-ai-hermes:{tag | appVersion}`. sim-api CI builds it from
`cmd/ai-hermes-local` and sets `.global.control.ctrl_ai_hermes.tag` through `pong/control-deploy`, as for
`ctrl_sim_api`: `develop` → dev (`ctrl/ctrl-ai-hermes:<sha8>`), `main` → pre, release tag → prod
(`public/` and `simulator/ctrl-ai-hermes:<tag>`). On `develop`/`main` it builds and deploys only when the image's sources change (`cmd/ai-hermes-local`, `go.mod`, `go.sum`); otherwise the build is a manual job.

## A stand needs

| Value | |
|---|---|
| `enabled: true` | |
| `env.HERMES_MODEL_UPSTREAM_URL`, `env.HERMES_MODEL` (required), `env.HERMES_JEV_UPSTREAM_URL`, `env.HERMES_ROUTER_MODEL` | the company LiteLLM, models as it names them |
| `env.HERMES_COREZOID_API_URL`, `env.HERMES_COREZOID_ACCOUNT_URL` | the Corezoid the corezoid connector calls |
| `env.HERMES_MODEL_PUBLIC_URL` (`long.env` too) | the public address of the same LiteLLM, as Single Account names it next to a person's key; needed when the upstream is the in-cluster address, else the gateway refuses the keys |
| `persistence.storageClassName` (required) | **block storage** (EBS, e.g. `ebs-gp3`) — never EFS/NFS: the gateway refuses its lock and exits (`Cannot reserve gateway profiles: unsafe gateway lock owner or type`). Immutable. |
| `secret.name` / `secret.externalSecret.{enabled,remoteKey}` | `LITELLM_API_KEY`, `HERMES_API_KEY`, `HERMES_CREDENTIAL_KEY`; sim-api's IRSA role reads the last two from the same secret |
| `affinity` / `nodeSelector` / `tolerations` | any one set: all three are Hermes' own; none: those of `global.control` |
| `networkPolicy.litellmNamespace` | when LiteLLM runs in the cluster; otherwise it is reached on 443 |
| `replicas` (default 1) | more than one pod only when `ctrl_sim_api.config.ai.hermes.shards` in the same values lists at least as many pods (`sim-ai-hermes-<N>.sim-ai-hermes-headless.<namespace>.svc.cluster.local`), or, when sim-api's `config.ai` is kept elsewhere, with `shardsConfiguredInSimApi: true`; otherwise the chart refuses to render, since the ClusterIP Service would spread a dialog's turns over pods without its history |

The container runs with `allowPrivilegeEscalation: false`, all capabilities dropped and the `RuntimeDefault`
seccomp profile (`securityContext`, `podSecurityContext`). It stays root: the gateway accepts its profile lock only
when the process uid owns it, and the volume's files are root's; running as another uid needs them re-owned first.

and sim-api's `ctrl_sim_api.config.ai` pointing at it: `hermes.origin http://sim-ai-hermes.<namespace>.svc.cluster.local:8642`,
`spendUrl`/`runCredentialUrl` on `:8643`, `allowClusterHttp: true`.

Every call a person causes goes to LiteLLM with that person's own key: sim-api takes it from Single Account and hands it
to the gateway through `runCredentialUrl`, so `HERMES_CREDENTIAL_KEY` is required. `LITELLM_API_KEY`, the stand's key,
pays only for the platform's own calls; its `max_budget` in LiteLLM is their limit. The gateway has no budget of its own.

## Taking over a running `sim-ai-hermes`

The StatefulSet, Services, NetworkPolicy, ServiceMonitor and ExternalSecret keep the names of the raw manifests
the stands ran before (`sim-ai-hermes`, `sim-ai-hermes-headless`, `sim-ai-hermes-env`), and the StatefulSet keeps its
immutable fields (selector `app: sim-ai-hermes`, `serviceName`, `volumeClaimTemplates` `state`). Values that match
the old manifest (same storage class and size) let the chart adopt the objects in place: the PVC
`state-sim-ai-hermes-0` — dialogs' history and the spend ledger — stays, the pod restarts once for its new labels.
Before the chart's Argo application syncs them, the old application must stop owning them: drop its
`resources-finalizer.argocd.argoproj.io` and automated sync first, then delete it (it then leaves the objects).

## AI long tasks: `long`

`global.control.ctrl_ai_hermes.long` (off by default; renders only with `ctrl_ai_hermes.enabled`) runs the Hermes
pods of sim-api's AI long tasks (CE-16314, `ai.long`; protocol: sim-api `docs/ai-long-tasks-protocol.md`) in the
same release. Same image (`long.tag` / `long.repotype`, default the console's `tag` / `repotype`), `pullPolicy`,
`simApiPort` and security contexts as the console; placement is long's own `nodeSelector` / `affinity` /
`tolerations` when any is set, otherwise the console's. With `long.enabled: false` nothing below renders and the
console's objects are byte-identical.

Every entry of `long.instances` (a map keyed by name, ≤ 52 characters; `null` or `enabled: false` drops one) renders:

| Object | |
|---|---|
| StatefulSet `<name>` | 1 pod, PVC `state-<name>-0` (`long.persistence`, block storage as the console's), `karpenter.sh/do-not-disrupt`, `terminationGracePeriodSeconds` 60, annotation `ctrl-ai-hermes/profiles-tag` (a new tag rolls the pod) |
| Services `<name>`, `<name>-headless` | `api` 8642, `model` 8643, `dashboard` `long.dashboard.port` (9119) when the instance's dashboard is on. sim-api `ai.long.shards`: `http://<name>.<namespace>.svc.cluster.local:8642` |
| NetworkPolicy `<name>` (`long.networkPolicy.enabled`) | in: 8642/8643 from ctrl-sim-api pods; 9119 from `long.dashboard.ingressFrom` (namespace `ingresses`, pods `app.kubernetes.io/instance: private-nginx`; empty namespace = any). out: DNS, LiteLLM (`long.networkPolicy.litellmNamespace` / `litellmPort`, default the console's), sim-api, the internet minus private ranges and 169.254.0.0/16 on 80+443 (`internet: true`) or 443 |
| Ingress `<name>-dashboard` | when `dashboard.enabled` and `dashboard.host`: `long.dashboard.ingressClassName` (`private-nginx`), `annotations`, optional `tlsSecretName`; DNS by external-dns from the `ingress.class` annotation |

The pod: init container `profiles` (the image `{global.imageRegistry}/{long.repotype | repotype | global.repotype}/long-hermes-profiles:{long.profiles.tag}`,
or `{long.profiles.image.registry}/{repository}:{tag}`, holding `/profiles/<profile>/…`) fills an emptyDir that the
gateway mounts read-only. What it copies depends on the instance, which sets exactly one of `profile` / `profiles`:

| Instance | Init container | Gateway env | sim-api `ai.long.shards[]` for it |
|---|---|---|---|
| `profile: <dir>` (one profile; the chart's default instances: `extraction`, `extraction-estimation`) | `/profiles/<dir>/` → `/opt/long-profile` | `HERMES_PROFILE=<dir>`, `HERMES_PROFILE_DIR=/opt/long-profile` | `profile: <dir>`; each kind is an `ai.long.kinds[]` entry |
| `profiles: kinds` / `estimates` / `all` (every profile, CE-16514) | the whole `/profiles/` → `/opt/long-profiles` | `HERMES_PROFILES_DIR=/opt/long-profiles`, `HERMES_PROFILES_SELECT=<profiles>` | no `profile` (the estimates pod: `estimates: true`); `ai.long.kindDefaults` discovers the kinds |

With `profiles` one gateway serves each profile at `/p/<profile>` (Hermes' profile multiplexing) and lists them,
with their `kind.yaml`, at `GET :8643/v1/profiles`. `kinds` serves every profile except `<kind>-estimation` (the
iterations pod), `estimates` serves only those (the estimates pod), `all` serves both. sim-api reads that listing every 5 min, so a
kind merged into long-hermes-profiles reaches `ai/long_task/kinds` with the next profiles tag, with no values
change (long-hermes-profiles `docs/adding-a-kind.md`). The run limit (`HERMES_MAX_CONCURRENT_RUNS`) is
per pod, shared by its kinds. Needs the `ctrl-ai-hermes` image from sim-api `develop` e66a7f58 or later.

To switch a stand from the defaults, override the instance with `profile: ""` and `profiles: kinds` (or
`estimates`). Use `""`, not `null`: a null under `global` does not remove the chart's default `profile`. Setting both
keys, neither, or another `profiles` value fails the render. Roll out the chart first, then the values: with values
written for `profiles`, an older chart fails the render on the empty `profile`, so ArgoCD applies nothing. sim-api's
`ai.long` must change in the same values commit (shards without `profile`, `kindDefaults`).

Besides the profiles, the gateway gets `HERMES_DASHBOARD=on` and
`HERMES_DASHBOARD_PORT` when the dashboard is on, `HERMES_SIM_API_UPSTREAM` as the console's, then `long.env` with the
instance's `env` over it key by key (`""` in an instance removes a key for it; `null` in `long.env` removes a default
for all). Instance `resources` override `long.resources`.

| Value | |
|---|---|
| `long.enabled: true` | |
| `long.profiles.tag` (required) | the profiles image tag (commit SHA, quoted); the profiles repo CI sets it through `pong/control-deploy` (`APP_NAME=ctrl_ai_hermes.long.profiles`) |
| `long.env.HERMES_MODEL_UPSTREAM_URL`, `long.env.HERMES_MODEL` (required, per instance too) | the company LiteLLM, the model as it names it |
| `long.persistence.storageClassName` (required) | block storage (EBS), immutable |
| `long.secret.name` (`sim-ai-hermes-long-env`) | `LITELLM_API_KEY`, `HERMES_API_KEY` (= sim-api's token for `ai.long`), `HERMES_CREDENTIAL_KEY`; optional `TAVILY_API_KEY`, `EXA_API_KEY`, `FIRECRAWL_API_KEY`, `HERMES_DASHBOARD_BASIC_AUTH_USERNAME` / `_PASSWORD` / `_SECRET` (envFrom: an absent key is simply not set) |
| `long.secret.externalSecret` | `enabled`; `keys` from the one `remoteKey`, and/or `data: [{secretKey, remoteKey, property}]` — each key from its own remote secret (`remoteKey` defaults to the one above, `property` to `secretKey`). List only keys present in the store: a missing property fails the whole sync |
| `long.instances.<name>.profile` or `.profiles` | one profile (`extraction`), or every profile of the image (`kinds`, `estimates`, `all`), table above |
| `long.instances.<name>.dashboard.host` | the dashboard's host on the private ingress |

The console's `secret.externalSecret` takes the same `data` form; with `keys` alone it renders as before.

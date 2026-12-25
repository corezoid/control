{{/*
Hermes is addressed by name from sim-api's config.ai (hermes.origin, hermes.shards:
<name>-<N>.<name>-headless.<namespace>.svc.cluster.local), and its StatefulSet's PVC is named after it
(state-<name>-0): the name stays sim-ai-hermes, the one the stands ran before the chart had Hermes.
*/}}
{{- define "ctrl-ai-hermes.name" -}}
{{- .Values.global.control.ctrl_ai_hermes.name | default "sim-ai-hermes" }}
{{- end }}

{{/*
Selector: the StatefulSet's is immutable, so it is only `app` — what the stands' StatefulSet already has.
*/}}
{{- define "ctrl-ai-hermes.selectorLabels" -}}
app: {{ include "ctrl-ai-hermes.name" . | quote }}
{{- end }}

{{- define "ctrl-ai-hermes.labels" -}}
{{ include "ctrl-ai-hermes.selectorLabels" . }}
tier: "ctrl-ai-hermes"
release: {{ .Release.Name | quote }}
chart: {{ include "control.fullname" . | quote }}
{{- end }}

{{- define "ctrl-ai-hermes.imageUrl" -}}
{{- include "ctrl-ai-hermes.imageUrlFor" (dict "root" . "tag" "" "repotype" "") }}
{{- end }}

{{/*
The image of a Hermes pod. dict: root (the chart context), tag and repotype — overrides of ctrl_ai_hermes.tag /
.repotype ("" = the console's), what the long instances use (long.tag, long.repotype).
*/}}
{{- define "ctrl-ai-hermes.imageUrlFor" -}}
{{- $root := .root -}}
{{- $h := $root.Values.global.control.ctrl_ai_hermes -}}
{{- $img := $h.image | default dict -}}
{{- /* explicit image (registry + full repository + tag), e.g. AWS Marketplace / release registries */ -}}
{{- if $img.registry -}}
{{ $img.registry }}/{{ $img.repository }}:{{ .tag | default $img.tag | default $h.tag | default $root.Chart.AppVersion }}
{{- else -}}
{{ $root.Values.global.imageRegistry }}/{{ .repotype | default $h.repotype | default $root.Values.global.repotype | default "public" }}/{{ $img.repository | default "ctrl-ai-hermes" }}:{{ .tag | default $h.tag | default $root.Chart.AppVersion }}
{{- end }}
{{- end }}

{{/* "true" when global.control.ctrl_ai_hermes.enabled; nested ifs, so it renders without the key too */}}
{{- define "ctrl-ai-hermes.enabled" -}}
{{- if hasKey .Values.global.control "ctrl_ai_hermes" }}{{ if .Values.global.control.ctrl_ai_hermes.enabled }}true{{ end }}{{ end }}
{{- end }}

{{/*
The container's env items from a map, at column 0 (callers trim and nindent): empty values are left out, null
removes a default, whole numbers render as integers (values parse them as float64: 1000000, not 1e+06).
dict: env (the map), skip (names the chart sets itself).
*/}}
{{- define "ctrl-ai-hermes.envItems" -}}
{{- $skip := .skip | default list }}
{{- range $k, $v := .env }}
{{- $s := toString $v }}
{{- if kindIs "float64" $v }}{{ if eq $v (floor $v) }}{{ $s = printf "%d" (int64 $v) }}{{ end }}{{ end }}
{{- if and (not (has $k $skip)) (ne $s "") (ne $s "<nil>") }}
- name: {{ $k }}
  value: {{ $s | quote }}
{{- end }}
{{- end }}
{{- end }}

{{/*
A Hermes pod's pull secrets and placement, at the pod spec's indentation (6). dict: pullSecrets
(global.imagePullSecrets), placement (the values holding nodeSelector / affinity / tolerations).
*/}}
{{- define "ctrl-ai-hermes.podScheduling" }}
      {{- if .pullSecrets }}
      imagePullSecrets:
      {{- range $pullSecret := .pullSecrets }}
        - name: {{ $pullSecret }}
      {{- end }}
      {{- end }}
      {{- with .placement.nodeSelector }}
      nodeSelector:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      {{- with .placement.affinity }}
      affinity:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      {{- with .placement.tolerations }}
      tolerations:
        {{- toYaml . | nindent 8 }}
      {{- end }}
{{- end }}

{{/*
A Hermes NetworkPolicy's egress rules, at the policy's indentation (4): DNS, the company LiteLLM in the cluster,
sim-api (the simulator-ai MCP's calls), the internet minus the VPC / cluster ranges and the node's metadata, extra.
dict: np (litellmNamespace, litellmPort, extraEgress), simApiPort, internetPorts, internetComment.
*/}}
{{- define "ctrl-ai-hermes.egress" }}
    - to:
        - namespaceSelector:
            matchLabels: { kubernetes.io/metadata.name: kube-system }
          podSelector:
            matchLabels: { k8s-app: kube-dns }
      ports:
        - { port: 53, protocol: UDP }
        - { port: 53, protocol: TCP }
    {{- with .np.litellmNamespace }}
    # the model and Jev: the company LiteLLM in this cluster
    - to:
        - namespaceSelector:
            matchLabels: { kubernetes.io/metadata.name: {{ . }} }
      ports:
        - { port: {{ $.np.litellmPort | default 4000 }}, protocol: TCP }
    {{- end }}
    # the MCP's public API calls, under the run's token (forwarded from 127.0.0.1:9100)
    - to:
        - podSelector:
            matchLabels: { tier: ctrl-sim-api }
      ports:
        - { port: {{ int64 .simApiPort }}, protocol: TCP }
    # {{ .internetComment }}
    - to:
        - ipBlock:
            cidr: 0.0.0.0/0
            except: [10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, 169.254.0.0/16, 100.64.0.0/10]
      ports:
        {{- range .internetPorts }}
        - { port: {{ . }}, protocol: TCP }
        {{- end }}
    {{- with .np.extraEgress }}
    {{- toYaml . | nindent 4 }}
    {{- end }}
{{- end }}

{{/*
An ExternalSecret of a Hermes Secret, from the secret store (AWS Secrets Manager). dict: secret (name +
externalSecret), path (the values path, for the messages), example (the remoteKey's example), labels (rendered).
Two forms, together or alone: keys — each a property of the one remoteKey; data — each key from its own place,
{secretKey, remoteKey (default the one remoteKey), property (default secretKey)}. A key with no remote is left
out of both: a missing property fails the whole ExternalSecret's sync.
*/}}
{{- define "ctrl-ai-hermes.externalSecret" -}}
{{- $es := .secret.externalSecret | default dict }}
{{- $data := $es.data | default list }}
{{- $keys := $es.keys }}
{{- if $data }}{{ $keys = $es.keys | default list }}{{ else }}{{ $keys = required (printf "%s.secret.externalSecret.keys: the Secret's keys" .path) $es.keys }}{{ end }}
{{- $remoteKey := $es.remoteKey }}
{{- if $keys }}{{ $remoteKey = required (printf "%s.secret.externalSecret.remoteKey: the secret's name in the store, e.g. /<cluster>/%s-<env>" .path .example) $es.remoteKey }}{{ end -}}
apiVersion: external-secrets.io/v1
kind: ExternalSecret
metadata:
  name: {{ .secret.name }}
  labels:
    {{- .labels | nindent 4 }}
spec:
  refreshInterval: {{ $es.refreshInterval | default "5m" }}
  secretStoreRef:
    name: {{ $es.secretStoreRef.name }}
    kind: {{ $es.secretStoreRef.kind }}
  target: { name: {{ .secret.name }} }
  data:
    {{- range $key := $keys }}
    - { secretKey: {{ $key }}, remoteRef: { key: {{ $remoteKey }}, property: {{ $key }} } }
    {{- end }}
    {{- range $d := $data }}
    {{- $sk := required (printf "%s.secret.externalSecret.data[].secretKey: the key in the Secret" $.path) $d.secretKey }}
    {{- $rk := required (printf "%s.secret.externalSecret.data[] %s: remoteKey (or the externalSecret's remoteKey)" $.path $sk) ($d.remoteKey | default $es.remoteKey) }}
    - { secretKey: {{ $sk }}, remoteRef: { key: {{ $rk }}, property: {{ $d.property | default $sk }} } }
    {{- end }}
{{- end }}

{{/* ===== AI long tasks (CE-16314): global.control.ctrl_ai_hermes.long ===== */}}

{{/* "true" when the long instances render: the console's ctrl_ai_hermes.enabled (the sub-chart's condition) and long.enabled */}}
{{- define "ctrl-ai-hermes.long.enabled" -}}
{{- if include "ctrl-ai-hermes.enabled" . }}{{ with .Values.global.control.ctrl_ai_hermes.long }}{{ if .enabled }}true{{ end }}{{ end }}{{ end }}
{{- end }}

{{/* "true" when the long instance (dict: i — its values, null when removed) renders: instances.<name>.enabled, default true */}}
{{- define "ctrl-ai-hermes.long.instanceEnabled" -}}
{{- with .i }}{{ if (hasKey . "enabled" | ternary .enabled true) }}true{{ end }}{{ end }}
{{- end }}

{{/* Selector of a long instance (dict: name): the StatefulSet's is immutable, so it is only `app` */}}
{{- define "ctrl-ai-hermes.long.selectorLabels" -}}
app: {{ .name | quote }}
{{- end }}

{{/* dict: root */}}
{{- define "ctrl-ai-hermes.long.commonLabels" -}}
tier: "ctrl-ai-hermes-long"
release: {{ .root.Release.Name | quote }}
chart: {{ include "control.fullname" .root | quote }}
{{- end }}

{{/* dict: root, name */}}
{{- define "ctrl-ai-hermes.long.labels" -}}
{{ include "ctrl-ai-hermes.long.selectorLabels" . }}
{{ include "ctrl-ai-hermes.long.commonLabels" . }}
{{- end }}

{{/* long.profiles.tag (required), whole numbers as integers: an all-digit tag parses as a number */}}
{{- define "ctrl-ai-hermes.long.profilesTag" -}}
{{- $t := required "global.control.ctrl_ai_hermes.long.profiles.tag: the long-hermes-profiles image tag (a commit SHA; the profiles repo CI sets it through pong/control-deploy)" .Values.global.control.ctrl_ai_hermes.long.profiles.tag -}}
{{- if kindIs "float64" $t }}{{ if eq $t (floor $t) }}{{ printf "%d" (int64 $t) }}{{ else }}{{ $t }}{{ end }}{{ else }}{{ $t }}{{ end }}
{{- end }}

{{/*
The profiles image (long-hermes-profiles: /profiles/<profile>/…): the console image's registry and repotype
resolution — {global.imageRegistry}/{long.repotype | repotype | global.repotype}/{repository}:{long.profiles.tag},
or {registry}/{repository}:{tag} when long.profiles.image.registry is set.
*/}}
{{- define "ctrl-ai-hermes.long.profilesImage" -}}
{{- $h := .Values.global.control.ctrl_ai_hermes -}}
{{- $img := $h.long.profiles.image | default dict -}}
{{- $tag := include "ctrl-ai-hermes.long.profilesTag" . -}}
{{- if $img.registry -}}
{{ $img.registry }}/{{ $img.repository | default "long-hermes-profiles" }}:{{ $tag }}
{{- else -}}
{{ .Values.global.imageRegistry }}/{{ $h.long.repotype | default $h.repotype | default .Values.global.repotype | default "public" }}/{{ $img.repository | default "long-hermes-profiles" }}:{{ $tag }}
{{- end }}
{{- end }}

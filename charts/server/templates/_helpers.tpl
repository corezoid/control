{{/*
Common labels
*/}}
{{- define "server.labels" -}}
{{ include "control.appLabels" . }}
tier: {{ .Values.appName | quote }}
release: {{ .Release.Name | quote }}
api: "true"
chart: {{ include "control.fullname" . | quote }}
{{- end }}

{{- define "server.port" -}}
{{- default .Values.global.control.serverPort .Values.serverPort }}
{{- end }}

{{/*
Image url
*/}}
{{- define "server.imageUrl" -}}
{{- /* AWS Marketplace: image.registry + image.repository + image.tag win when image.registry is set */ -}}
{{ if (.Values.image).registry }}{{ .Values.image.registry }}{{ else }}{{ .Values.global.imageRegistry }}/{{ .Values.global.repotype | default "public" }}{{ end }}/{{ .Values.image.repository }}:{{ (.Values.image).tag | default (.Values.global.control.server.tag | default .Chart.AppVersion) }}
{{- end }}

{{- define "control.server.annotations" -}}
{{- with .Values.global.control.server.annotations }}
{{ toYaml . | trim | indent 4 }}
{{- end }}
{{- end }}

{{/*
Readiness
*/}}
{{- define "server.readiness" -}}
readinessProbe:
  httpGet:
{{- if .Values.global.control.http2 }}
    scheme: HTTPS
{{- else }}
    scheme: HTTP
{{- end }}
    path: /api/sa/1.0/check/readiness
    port: {{ include "server.port" . }}
  initialDelaySeconds: 20
  periodSeconds: 5
  timeoutSeconds: 5
  successThreshold: 1
  failureThreshold: 3
{{- end }}

{{/*
Liveness
*/}}
{{- define "server.liveness" -}}
livenessProbe:
  tcpSocket:
    port: {{ include "server.port" . }}
  initialDelaySeconds: 25
  periodSeconds: 10
  timeoutSeconds: 5
  successThreshold: 1
  failureThreshold: 3
{{- end }}


{{- define "control.server.db.pool" -}}
{{- if .Values.global.control.server.config -}}
{{- if .Values.global.control.server.config.db -}}
{{- if .Values.global.control.server.config.db.pool -}}
{{- with .Values.global.control.server.config.db.pool -}}
pool: {{- toYaml . | nindent 2 }}
{{- end }}
{{- end -}}
{{- end -}}
{{- else }}
{{- with .Values.server.config.db.pool -}}
pool: {{- toYaml . | nindent 2 }}
{{- end }}
{{- end -}}
{{- end -}}

{{- define "control.server.redis.pool" -}}
{{- if .Values.global.control.server.config -}}
{{- if .Values.global.control.server.config.redis -}}
{{- if .Values.global.control.server.config.redis.pool -}}
{{- with .Values.global.control.server.config.redis.pool -}}
pool:
  min: {{ .min | default 5 }}
  max: {{ .max | default 200 }}
  idle: {{ .idle | default 30000 }}
{{- end }}
{{- else }}
pool:
  min: 5
  max: 200
  idle: 30000
{{- end -}}
{{- end -}}
{{- else }}
pool:
  min: 5
  max: 200
  idle: 30000
{{- end -}}
{{- end -}}

{{- define "control.server.redisPubSub.pool" -}}
{{- if .Values.global.control.server.config -}}
{{- if .Values.global.control.server.config.redis -}}
{{- if .Values.global.control.server.config.redis.pool -}}
{{- with .Values.global.control.server.config.redis.pool -}}
pool:
  min: {{ .min | default 5 }}
  max: {{ .max | default 200 }}
  idle: {{ .idle | default 30000 }}
{{- end }}
{{- else }}
pool:
  min: 5
  max: 200
  idle: 30000
{{- end -}}
{{- end -}}
{{- else }}
pool:
  min: 5
  max: 200
  idle: 30000
{{- end -}}
{{- end -}}

{{/*
CE-16543: pong reads the large cache keys (actor_, form_, accessRulesAll_, accountLinkedActors_,
actorAttachments_) from a Redis replica. The address is the switch:
global.control.server.config.redisReplica.host (standalone redis: the replica or the ElastiCache
reader endpoint) or .nodes (global.redis.cluster: seed nodes of a client that reads from each
slot's replica). Without one nothing is rendered and pong reads the primary, as before.
*/}}
{{- define "control.server.redisReplica.on" -}}
{{- with ((.Values.global.control.server).config).redisReplica -}}
{{- if or .host .nodes -}}true{{- end -}}
{{- end -}}
{{- end -}}

{{/*
CE-16543: canaryReplicas > 0 keeps the main server Deployment on the primary and renders a second
Deployment of that many pods (same labels plus track: redis-replica-canary, so the Service sends it
its share of requests) whose config reads from the replica. Prints the number, or nothing.
*/}}
{{- define "control.server.redisReplica.canary" -}}
{{- if include "control.server.redisReplica.on" . -}}
{{- $n := int (.Values.global.control.server.config.redisReplica.canaryReplicas | default 0) -}}
{{- if gt $n 0 -}}{{ $n }}{{- end -}}
{{- end -}}
{{- end -}}

{{/* CE-16543: the redisReplica section of control.yml, unindented. */}}
{{- define "control.server.redisReplica.block" -}}
{{- $r := .Values.global.control.server.config.redisReplica -}}
redisReplica: # CE-16543: large cache keys are read from the replica; password and db are those of redis
{{- if $r.host }}
  host: {{ $r.host | quote }}
  port: {{ $r.port | default 6379 }}
{{- end }}
{{- with $r.nodes }}
  nodes:
  {{- range . }}
    - host: {{ .host | quote }}
      port: {{ .port | default 6379 }}
  {{- end }}
{{- end }}
{{- end -}}

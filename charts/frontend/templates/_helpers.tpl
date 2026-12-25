{{/*
Common labels
*/}}
{{- define "control.frontend.labels" -}}
{{ include "control.appLabels" . }}
tier: {{ .Values.appName }}
release: {{ .Release.Name }}
chart: {{ include "control.fullname" . }}
{{- end }}

{{/*
Image url
*/}}
{{- define "control.frontend.imageUrl" -}}
{{- /* AWS Marketplace: image.registry + image.repository + image.tag win when image.registry is set */ -}}
{{ if (.Values.image).registry }}{{ .Values.image.registry }}{{ else }}{{ .Values.global.imageRegistry }}/{{ .Values.global.repotype | default "public" }}{{ end }}/{{ .Values.image.repository }}:{{ (.Values.image).tag | default (.Values.global.control.frontend.tag | default .Chart.AppVersion) }}
{{- end }}


{{- define "control.frontend.nginx.client_max_body_size" -}}
{{ printf "%dm" (div .Values.global.control.webConfig.maxFileSize 1048576) }}
{{- end }}

{{- define "control.frontend.annotations" -}}
{{- with .Values.global.control.frontend.annotations }}
{{ toYaml . | trim | indent 4 }}
{{- end }}
{{- end }}

{{/*
CE-16560: existing Simulator production values use "*" for session exclusions.
Apple treats a missing query item as empty, so "*" blocks every Universal Link.
Only migrate the two exact exclusions for the Simulator app. Pass through
updated values and other sites verbatim.
*/}}
{{- define "control.frontend.appleAssociation" -}}
{{- $raw := .Values.global.control.frontend.well_known.apple_app_site_association -}}
{{- if has (include "control.Domain" .) (list "mw.simulator.company" "sim.simulator.company") -}}
  {{- $doc := fromJson $raw -}}
  {{- $changed := false -}}
  {{- $details := dig "applinks" "details" (list) $doc -}}
  {{- if kindIs "slice" $details -}}
    {{- range $details -}}
      {{- if deepEqual .appIDs (list "BC524G3MPS.company.simulator.app") -}}
        {{- range $rule := .components -}}
          {{- range $key := list "tmpsid" "jwt" -}}
            {{- if deepEqual $rule (dict "?" (dict $key "*") "exclude" true) -}}
              {{- $_ := set $rule "?" (dict $key "?*") -}}
              {{- $changed = true -}}
            {{- end -}}
          {{- end -}}
        {{- end -}}
      {{- end -}}
    {{- end -}}
  {{- end -}}
  {{- if $changed -}}
    {{- $raw = toPrettyJson $doc -}}
  {{- end -}}
{{- end -}}
{{- $raw -}}
{{- end -}}

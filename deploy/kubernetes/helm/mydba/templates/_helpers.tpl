{{/* The name every object of this release carries. */}}
{{- define "mydba.fullname" -}}
{{- if contains "mydba" .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-mydba" .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{- define "mydba.selectorLabels" -}}
app.kubernetes.io/name: mydba
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{- define "mydba.labels" -}}
{{ include "mydba.selectorLabels" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version }}
{{- end -}}

{{/*
Refuses values that would run more than one MyDBA container on one stats database.
values.schema.json already refuses them; this also covers --skip-schema-validation.
*/}}
{{- define "mydba.validate" -}}
{{- range $refusedKey := list "replicaCount" "replicas" "autoscaling" -}}
{{- if hasKey $.Values $refusedKey -}}
{{- fail (printf "%s is not supported: MyDBA runs exactly one container per stats database. Every start sets new passwords for the logins its programs use inside the stats database, so a second container breaks the first. Remove %s." $refusedKey $refusedKey) -}}
{{- end -}}
{{- end -}}
{{- if not .Values.image.reference -}}
{{- fail "image.reference is required: the full MyDBA image reference including its version." -}}
{{- end -}}
{{- if and (not .Values.statsDatabase.existingSecret) (not .Values.statsDatabase.password) -}}
{{- fail "set statsDatabase.existingSecret (a Secret with the key STATS_DB_PASSWORD) or statsDatabase.password." -}}
{{- end -}}
{{- if and .Values.tls.enabled (not .Values.tls.existingSecret) -}}
{{- fail "tls.enabled needs tls.existingSecret: a Secret of type kubernetes.io/tls with the certificate and key." -}}
{{- end -}}
{{- if and .Values.ingress.enabled (not .Values.ingress.tls.secretName) -}}
{{- fail "ingress.enabled needs ingress.tls.secretName: MyDBA is never served over plain HTTP outside the cluster." -}}
{{- end -}}
{{- end -}}

{{/* True when the chart must create its own Secret for inline passwords. */}}
{{- define "mydba.hasInlineSecret" -}}
{{- if or (and .Values.statsDatabase.password (not .Values.statsDatabase.existingSecret)) (and .Values.admin.password (not .Values.admin.existingSecret)) -}}true{{- end -}}
{{- end -}}

{{- define "mydba.probeScheme" -}}
{{- if .Values.tls.enabled -}}HTTPS{{- else -}}HTTP{{- end -}}
{{- end -}}

{{- define "web-rollout.selector" -}}
app.kubernetes.io/name: rollout-lab
app.kubernetes.io/instance: {{ .Release.Name | quote }}
{{- end -}}

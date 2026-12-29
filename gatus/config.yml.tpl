storage:
  type: postgres
  path: "postgres://${POSTGRES_USER}:${POSTGRES_PASSWORD}@{{ env "attr.unique.network.ip-address" }}:15432/gatus?sslmode=disable"
  caching: true

ui:
  default-sort-by: group

alerting:
  custom:
    url: "https://ntfy.${DOMAIN}"
    method: "POST"
    headers:
      Authorization: "Bearer ${PUSH_TOKEN}"
    body: |
      {
        "topic": "cluster",
        "title": "[ENDPOINT_NAME]",
        "message": "[ALERT_TRIGGERED_OR_RESOLVED]",
        "priority": 3
      }
    placeholders:
      ALERT_TRIGGERED_OR_RESOLVED:
        TRIGGERED: "🔴 DOWN"
        RESOLVED: "🟢 UP"

service-endpoint: &services
  interval: 5m
  conditions:
    - "[CONNECTED] == true"
  client:
    timeout: 10s
  ui:
    hide-hostname: true
    hide-url: true
  alerts:
    - type: custom
      enabled: true
      send-on-resolved: true
      failure-threshold: 2
      success-threshold: 2

endpoints:
{{- define "endpoints" -}}
01. Nomad nodes|apex|node|10.10.10.10
01. Nomad nodes|ambi|node|10.10.10.11
01. Nomad nodes|horreum|node|10.10.10.12
02. Databases|etcd|svc
02. Databases|postgres-ambi|svc
02. Databases|postgres-apex|svc
02. Databases|postgres-horreum|svc
02. Databases|valkey|svc
03. Network|caddy-ambi|svc
03. Network|caddy-apex|svc
03. Network|caddy-horreum|svc
03. Network|caddy-redis|svc
03. Network|coredns-ambi|svc
03. Network|coredns-apex|svc
03. Network|coredns-horreum|svc
03. Network|haproxy-ambi|svc
03. Network|haproxy-apex|svc
03. Network|haproxy-horreum|svc
04. Storage|s3-ambi|svc
04. Storage|s3-apex|svc
04. Storage|s3-horreum|svc
05. Security|auth|svc
05. Security|fmd|svc
05. Security|honeypot|svc
05. Security|vaultwarden|svc
06. Monitoring|beszel|svc
06. Monitoring|cloudflare-ddns|job
06. Monitoring|ghrm|svc
06. Monitoring|sysmonitor|job
07. Proxying|ai|svc
07. Proxying|change|svc
07. Proxying|kutt|svc
07. Proxying|libreddit|svc
07. Proxying|search|svc
08. Communication|imaps|svc
08. Communication|matrix|svc
08. Communication|mirotalk|job
08. Communication|ntfy|svc
08. Communication|signal-api|svc
08. Communication|signal-bridge|svc
08. Communication|sigurd|job
08. Communication|smtp|svc
08. Communication|smtps|svc
08. Communication|stalwart|svc
08. Communication|turn|tcp|${TURN_IP}:3478
08. Communication|whatsapp-bridge|svc
09. Personal|dbh|svc
09. Personal|diogenes|svc
09. Personal|fitness|svc
09. Personal|grocy|svc
09. Personal|hass|svc
09. Personal|immich|svc
09. Personal|mood|svc
09. Personal|pin|svc
09. Personal|resume|svc
09. Personal|resume-backend|svc
09. Personal|rss|svc
09. Personal|timelimit|svc
10. Collaboration|collabora|svc
10. Collaboration|dav|svc
10. Collaboration|firefox-sync|svc
10. Collaboration|gickup|job
10. Collaboration|gist|svc
10. Collaboration|git|svc
10. Collaboration|ihatemoney|svc
10. Collaboration|opencloud|svc
10. Collaboration|polls|svc
10. Collaboration|transfer|svc
11. Entertainment|audiobooks|svc
11. Entertainment|books|svc
11. Entertainment|games|svc
11. Entertainment|jellyfin|svc
11. Entertainment|koito|svc
11. Entertainment|multi-scrobbler|svc
11. Entertainment|navidrome|svc
11. Entertainment|pods|svc
11. Entertainment|pods-ai|svc
11. Entertainment|roms|svc
11. Entertainment|tm|svc
12. Curation|bazarr|svc
12. Curation|beets|svc
12. Curation|explo|svc
12. Curation|jellyseerr|svc
12. Curation|prowlarr|svc
12. Curation|radarr|svc
12. Curation|sabnzbd|svc
12. Curation|shelfmark|svc
12. Curation|sonarr|svc
12. Curation|soulseek|svc
12. Curation|torrent|svc
12. Curation|unmanic|svc
12. Curation|wizarr|svc
{{- end -}}

{{ range executeTemplate "endpoints" | split "\n" -}}
{{- $p := split "|" . -}}
{{- if ge (len $p) 3 -}}
{{- $group := index $p 0 -}}
{{- $name := index $p 1 -}}
{{- $kind := index $p 2 -}}
{{- $arg := "" -}}
{{- if eq (len $p) 4 }}{{ $arg = index $p 3 }}{{ end }}
  - name: {{ $name }}
    !!merge <<: *services
    group: {{ $group }}
{{- if eq $kind "svc" }}
{{- $url := "tcp://localhost:1111" }}
{{- range nomadService 1 (env "NOMAD_ALLOC_ID") $name }}
{{- $url = printf "tcp://%s:%d" .Address .Port }}
{{- end }}
    url: {{ $url }}
{{- else if eq $kind "job" }}
    url: http://{{ env "attr.unique.network.ip-address" }}:4646/v1/job/{{ $name }}/summary
    conditions:
      - "[STATUS] == 200"
      - "[BODY].Summary.{{ $name }}.Running >= 1"
      - "[BODY].Summary.{{ $name }}.Lost == 0"
{{- else if eq $kind "node" }}
    url: http://{{ $arg }}:4646/v1/agent/health
    conditions:
      - "[STATUS] == 200"
{{- else if eq $kind "tcp" }}
    url: tcp://{{ $arg }}
{{- end }}
{{ end -}}
{{- end }}

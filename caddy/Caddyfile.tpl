{
    skip_install_trust

    cert_issuer acme {
        email {$EMAIL}
        dns cloudflare {$CLOUDFLARE_TOKEN}
        resolvers 1.1.1.1
        propagation_delay 10s
        propagation_timeout -1
    }

    log {
        # level debug
        format console {
            time_format wall
        }
    }

    storage redis {
        {{ range nomadService "caddy-redis" -}}
        address "{{ .Address }}:{{ .Port }}" {{ end }}
        db 1
    }

    filesystem s3-fs s3 {
        bucket cld
        region us-east-1
        endpoint http://{{ env "attr.unique.network.ip-address" }}:13900
        use_path_style
    }

    servers {
        trusted_proxies static private_ranges
        keepalive_idle 5m
    }

    # Ensure old connections are closed e.g. on Nomad redeploys
    grace_period 10s

    admin {{ env "attr.unique.network.ip-address" }}:2019
    metrics

    layer4 {
        {{- range parseJSON `[{"p":"22","s":"honeypot-ssh"},{"p":"25","s":"smtp"},{"p":"465","s":"smtps","tls":true},{"p":"993","s":"imaps","tls":true}]` }}
        :{{ .p }} {
            {{- if .tls }}
            @secure tls sni mail.{$DOMAIN}
            {{- end }}
            route {{ if .tls }}@secure {{ end }}{
                proxy {
                    proxy_protocol v2
                    {{- range nomadService .s }}
                    upstream {{ .Address }}:{{ .Port }}
                    {{- else }}
                    upstream localhost:1111
                    {{- end }}
                }
            }
        }
        {{- end }}
    }
}

(common) {
    encode zstd gzip

    log {
        output file /var/log/access.log {
            roll_keep 1
            roll_keep_for 7d
        }
    }

    @ai-crawlers {
        header_regexp User-Agent "(?i)(Bytespider|CCBot|Diffbot|FacebookBot|Google-Extended|GPTBot|omgili|anthropic-ai|Claude-Web|ClaudeBot|cohere-ai|Amazonbot|Applebot-Extended|PerplexityBot|meta-externalagent|ImagesiftBot|Timpibot|YouBot)"
    }
    handle @ai-crawlers {
        abort
    }

    @local-only {
        expression `{access} == "local"`
        not remote_ip {$IP_SELF}
    }
    #NOTE: `handle`, not `respond`: handle blocks run before respond, so the
    # handle-based quirks below would otherwise bypass these checks!
    handle @local-only {
        respond "Not found" 404 {
            close
        }
    }

    @unknown expression `{upstream} == "unknown"`
    handle @unknown {
        respond "Not found" 404 {
            close
        }
    }

    header {
        # defaults (?): the app's own value wins
        ?X-Frame-Options "SAMEORIGIN"
        ?Referrer-Policy "no-referrer-when-downgrade"
        ?X-Content-Type-Options "nosniff"
        ?Permissions-Policy interest-cohort=()
        ?X-Permitted-Cross-Domain-Policies "none"
        # forced (>): always ours
        >Strict-Transport-Security "max-age=31536000;"
        >X-Robots-Tag "none"
    }
}

(dynamic_srv) {
    reverse_proxy {
        dynamic srv {args[0]} {
            refresh 15s     # CoreDNS TTL / 2
            resolvers {{ env "attr.unique.network.ip-address" }}:1053
        }

        transport http {
            resolvers {{ env "attr.unique.network.ip-address" }}:1053
        }

        lb_policy client_ip_hash
        lb_try_duration 10s
        fail_duration 10s
    }
}

(libreddit-quirks) {
    @libreddit expression `{labels.2} == "libreddit" || {labels.2} == "r"`
    route @libreddit {
        rewrite /bc {$LIBREDDIT_BC}
        rewrite /it {$LIBREDDIT_IT}

        @block path / /r/all/*
        respond @block "Forbidden" 403 {
            close
        }
    }
}

(matrix-quirks) {
    @matrix expression `{labels.2} == "matrix"`
    route @matrix {
        @well-known-server path /.well-known/matrix/server
        respond @well-known-server `{"m.server":"matrix.{$DOMAIN}:443"}`

        @well-known-client path /.well-known/matrix/client
        respond @well-known-client `{"m.homeserver": {"base_url":"https://matrix.{$DOMAIN}"}}`
    }
}

(nomad-quirks) {
    @nomad expression `{labels.2} == "nomad"`
    handle @nomad {
        reverse_proxy 192.168.1.200:4646
    }
}

(s3-quirks) {
    @s3 expression `{labels.2} == "s3"`
    handle @s3 {
        reverse_proxy {{ env "attr.unique.network.ip-address" }}:13900
    }
}

(pizza-quirks) {
    @pizza expression `{labels.2} == "pizza"`
    handle @pizza {
        file_server {
            fs s3-fs
            root pizza
        }
    }
}

(stfn-quirks) {
    @stfn expression `{labels.2} == "stfn"`
    handle @stfn {
        handle /rom* {
            file_server {
                fs s3-fs
                root stfn
            }
        }
    }
}

:8080 {
    import dynamic_srv honeypot-http.default.service.nomad
}

:8443 {
    import dynamic_srv honeypot-https.default.service.nomad
}

*.{$DOMAIN} {
    map {labels.2} {upstream} {access} {needs_auth} {
        {{- range nomadServices }}
        {{- if not (contains "private" .Tags) }}
        {{ .Name }} {{ .Name }}.default.service.nomad {{ if contains "public" .Tags }}public{{ else }}local{{ end }} {{ if contains "auth" .Tags }}1{{ else }}0{{ end }}
        {{- end }}
        {{- end }}

        nomad quirk local 0
        s3 quirk local 0
        pizza quirk public 0
        stfn quirk public 0

        default unknown local 0
    }

    import common

    @auth {
        expression `{needs_auth} == "1"`
        not remote_ip {$IP_SELF}
    }
    route @auth {
        forward_auth {{ range nomadService "auth" }}{{ .Address }}:{{ .Port }} {{ else }}localhost:1111 {{ end }}{
            uri /api/auth/caddy
        }
    }

    import libreddit-quirks
    import matrix-quirks
    import nomad-quirks
    import s3-quirks
    import pizza-quirks
    import stfn-quirks

    import dynamic_srv {upstream}
}

*.{$ALT_DOMAIN} {
    map {labels.2} {upstream} {access} {
        f transfer.default.service.nomad public
        r libreddit.default.service.nomad public

        default unknown local
    }

    import common

    # transfer: Restrict landing page and uploads/deletes
    @transfer-write {
        expression `{labels.2} == "f" && ({path} == "/" || !({method} in ["GET", "HEAD"]))`
        not remote_ip {$IP_SELF}
    }
    handle @transfer-write {
        respond "Not found" 404 {
            close
        }
    }

    import libreddit-quirks

    import dynamic_srv {upstream}
}

{$DOMAIN}, {$ALT_DOMAIN} {
    # Enforce correct matching and access-control for www-requests
    @www host www.{$DOMAIN} www.{$ALT_DOMAIN}
    redir @www https://{host[1]}{uri} permanent

    map {path} {access} {
        / local

        default public
    }

    import common

    import dynamic_srv kutt.default.service.nomad
}

locals {
  image = "ghcr.io/stalwartlabs/stalwart:v1.3.2"
}

job "stalwart" {
  group "stalwart" {
    network {
      port "smtp" {
        to           = 25
        host_network = "private"
      }

      port "smtps" {
        to           = 465
        host_network = "private"
      }

      port "imaps" {
        to           = 993
        host_network = "private"
      }

      port "http" {
        to           = 8080
        host_network = "private"
      }
    }

    task "stalwart" {
      driver = "podman"
      user   = "1000:1000"

      resources {
        memory_max = 4096
      }

      service {
        name         = "smtp"
        port         = "smtp"
        provider     = "nomad"
        address_mode = "host"
        tags         = ["private"]
      }

      service {
        name         = "smtps"
        port         = "smtps"
        provider     = "nomad"
        address_mode = "host"
        tags         = ["private"]
      }

      service {
        name         = "imaps"
        port         = "imaps"
        provider     = "nomad"
        address_mode = "host"
        tags         = ["private"]
      }

      service {
        name         = "stalwart"
        port         = "http"
        provider     = "nomad"
        address_mode = "host"
        tags         = ["local"]
      }

      template {
        data        = file(".env")
        destination = "env"
        env         = true
      }

      template {
        data        = file("config.json.tpl")
        destination = "local/config.json"
      }

      config {
        image = "${local.image}"
        ports = ["smtp", "smtps", "imaps", "http"]

        userns = "keep-id"

        # HACK: https://support.stalw.art/t/outboundpolicy-for-notifications-is-hard-coded-to-outboundpolicy-publiconly/2151
        extra_hosts = ["ntfy.${DOMAIN}:${WAN_IP}"]

        sysctl = {
          "net.ipv4.ip_unprivileged_port_start" = "25"
        }
      }
    }
  }
}

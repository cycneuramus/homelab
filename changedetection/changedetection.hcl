locals {
  strg  = "/mnt/jfs/changedetection"
  image = "ghcr.io/dgtlmoon/changedetection.io:0.71.2"
}

job "changedetection" {
  group "changedetection" {
    network {
      port "http" {
        to           = 2426
        host_network = "private"
      }
    }

    task "changedetection" {
      driver = "podman"

      service {
        name         = "change"
        port         = "http"
        provider     = "nomad"
        address_mode = "host"
        tags         = ["local"]
      }

      env {
        PORT          = "2426"
        HIDE_REFERRER = "true"
      }

      config {
        image = "${local.image}"
        ports = ["http"]

        volumes = [
          "${local.strg}/data:/datastore"
        ]
      }
    }
  }
}

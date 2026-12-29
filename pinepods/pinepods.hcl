locals {
  strg  = "/mnt/nas/apps/pinepods"
  local = "/mnt/nas/apps/podcasts/ytdl-sub"

  image = {
    pinepods = "docker.io/madeofpendletonwool/pinepods:0.9.3"
    ai       = "ghcr.io/achetronic/parakeet:0.12.0-int8"
    valkey   = "docker.io/valkey/valkey:9.2-alpine"
  }
}

job "pinepods" {
  group "pinepods" {
    network {
      port "http" {
        to           = 8040
        host_network = "private"
      }

      port "redis" {
        to           = 6379
        host_network = "private"
      }

      port "ai" {
        to           = 5092
        host_network = "private"
      }
    }

    task "pinepods" {
      driver = "podman"
      user   = "0:0"

      service {
        name         = "pods"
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

      config {
        image = "${local.image.pinepods}"
        ports = ["http"]

        userns = "keep-id"

        volumes = [
          "${local.strg}/downloads:/opt/pinepods/downloads",
          "${local.strg}/backups:/opt/pinepods/backups",
          "${local.local}:/opt/pinepods/local-media:ro"
        ]
      }
    }

    task "redis" {
      driver = "podman"
      user   = "1000:1000"

      config {
        image = "${local.image.valkey}"
        ports = ["redis"]

        userns = "keep-id"
      }
    }

    task "ai" {
      driver = "podman"

      affinity {
        attribute = "${attr.unique.hostname}"
        value     = "apex"
        weight    = 100
      }

      affinity {
        attribute = "${attr.unique.hostname}"
        value     = "horreum"
        weight    = -100
      }

      resources {
        cpu        = 10000
        memory_max = 8192
      }

      service {
        name         = "pods-ai"
        port         = "ai"
        provider     = "nomad"
        address_mode = "host"
        tags         = ["local"]
      }

      config {
        image = "${local.image.ai}"
        ports = ["ai"]

        cpu_hard_limit = true
      }

      env {
        PARAKEET_WORKERS = "1" # default 4
      }
    }
  }
}

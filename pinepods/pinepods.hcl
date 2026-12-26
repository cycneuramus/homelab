locals {
  strg  = "/mnt/nas/apps/pinepods"
  local = "/mnt/nas/apps/podcasts/ytdl-sub"

  image = {
    pinepods = "docker.io/madeofpendletonwool/pinepods:0.9.3"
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
  }
}

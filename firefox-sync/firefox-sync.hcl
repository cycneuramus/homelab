locals {
  image = "ghcr.io/mozilla-services/syncstorage-rs/syncserver-postgres:0.26.0"
}

job "firefox-sync" {
  group "firefox-sync" {
    network {
      port "app" {
        to           = 8000
        host_network = "private"
      }
    }

    task "syncserver" {
      driver = "podman"
      user   = "1000:1000"

      service {
        name         = "firefox-sync"
        port         = "app"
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
        image = "${local.image}"
        ports = ["app"]

        userns = "keep-id"
      }
    }
  }
}


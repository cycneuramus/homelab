locals {
  image = "docker.io/austozi/timelimit-server:2026-08-04"
}

job "timelimit" {
  group "timelimit" {
    network {
      port "http" {
        to           = 8080
        host_network = "private"
      }
    }

    task "timelimit" {
      driver = "podman"
      user   = "1000:1000"

      service {
        name         = "timelimit"
        port         = "http"
        provider     = "nomad"
        address_mode = "host"
        tags         = ["public"]
      }

      template {
        data        = file(".env")
        destination = "env"
        env         = true
      }

      config {
        image = "${local.image}"
        ports = ["http"]

        userns = "keep-id"
      }
    }
  }
}

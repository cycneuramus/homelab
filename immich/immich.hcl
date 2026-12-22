locals {
  sock = "..${NOMAD_ALLOC_DIR}/tmp"
  nas  = "/mnt/nas/apps"
  # TODO: cache mount (see v4 migration)

  image = {
    immich           = "ghcr.io/immich-app/immich-server:v4.0.1"
    machine-learning = "ghcr.io/immich-app/immich-machine-learning:v4.0.1"
    valkey           = "docker.io/valkey/valkey:9.2-alpine"
  }
}

job "immich" {
  affinity {
    attribute = "${attr.unique.hostname}"
    value     = "apex"
    weight    = 100
  }

  affinity {
    attribute = "${attr.unique.hostname}"
    value     = "ambi"
    weight    = 50
  }

  affinity {
    attribute = "${attr.unique.hostname}"
    value     = "horreum"
    weight    = -100
  }

  group "immich" {
    network {
      port "server" {
        to           = 2283
        host_network = "private"
      }

      port "machinelearning" {
        to           = 3003
        host_network = "private"
      }
    }

    ephemeral_disk {
      sticky  = true
      migrate = true
      size    = 5000
    }

    task "server" {
      driver = "podman"

      resources {
        memory_max = 4096
      }

      service {
        name         = "immich"
        port         = "server"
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
        image = "${local.image.immich}"
        ports = ["server"]

        volumes = [
          "${local.sock}:/tmp/sock",
          "${local.nas}/immich/thumbs:/data/thumbs",
          "${local.nas}/immich/upload:/data/upload",
          "${local.nas}/immich/profile:/data/profile",
          "${local.nas}/immich/library:/data/library",
          "${local.nas}/immich/backups:/data/backups",
          "${local.nas}/immich/encoded-video:/data/encoded-video",
          "${local.nas}/opencloud/storage/users/users/8bdc36f1-6829-443a-bd0e-eb9cfef018a4/Bilder:/libraries/user-1:ro",
          "${local.nas}/gollery:/libraries/user-3:ro",
          "local:/cache"
        ]
      }
    }

    task "machine-learning" {
      driver = "podman"

      resources {
        memory_max = 8192
      }

      template {
        data        = file(".env")
        destination = "env"
        env         = true
      }

      config {
        image = "${local.image.machine-learning}"
        ports = ["machinelearning"]

        volumes = [
          "${local.sock}:/tmp/sock",
          "${local.nas}/immich/cache:/cache",
        ]
      }
    }

    task "redis" {
      driver = "podman"
      user   = "1000:1000"

      template {
        data        = <<-EOF
          port 0
          bind 127.0.0.1
          unixsocket /tmp/sock/redis.sock
          unixsocketperm 770
          save ""
        EOF
        destination = "/local/redis.conf"
      }

      config {
        image  = "${local.image.valkey}"
        userns = "keep-id"
        args = [
          "/local/redis.conf"
        ]

        volumes = [
          "${local.sock}:/tmp/sock"
        ]
      }
    }
  }
}

locals {
  strg  = "/mnt/jfs/ytdl-sub"
  media = "/mnt/nas/media/tv/yt"
  pods  = "/mnt/nas/apps/podcasts/ytdl-sub"
  dl    = pathexpand("~/dl/ytdl-sub")

  image = "ghcr.io/jmbannon/ytdl-sub:2026.12.10"
}

job "ytdl-sub" {
  type = "batch"

  periodic {
    crons            = ["0 1 * * *"]
    prohibit_overlap = true
  }

  group "ytdl-sub" {
    task "ytdl-sub" {
      driver = "podman"

      resources {
        memory_max = 2048
      }

      template {
        data        = file(".env")
        destination = "env"
        env         = true
      }

      template {
        data        = file("config.yaml")
        destination = "/local/config.yaml"
      }

      template {
        data        = file("subscriptions.yaml")
        destination = "/local/subscriptions.yaml"
      }

      template {
        data        = file("entrypoint.sh")
        destination = "/local/entrypoint.sh"
        perms       = 755
      }

      config {
        image = "${local.image}"

        entrypoint = [
          "/local/entrypoint.sh"
        ]

        volumes = [
          "${local.dl}:/dl",
          "${local.strg}:/logs",
          "${local.media}:/tv_shows",
          "${local.pods}:/podcasts",
        ]
      }
    }

    # TODO: after initial batch processing is done
    # task "normalize" {
    #   driver = "raw_exec"
    #
    #   lifecycle {
    #     hook = "poststop"
    #   }
    #
    #   template {
    #     data        = file(pathexpand("~/bin/podcast-normalize.sh"))
    #     destination = "local/podcast-normalize.sh"
    #     perms       = 755
    #   }
    #
    #   config {
    #     command = "${NOMAD_TASK_DIR}/podcast-normalize.sh"
    #     args = [
    #       "${local.pods}", "${local.strg}/normalize.log",
    #     ]
    #   }
    # }
  }
}

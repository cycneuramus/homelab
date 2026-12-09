#!/bin/bash

podman system prune -af --filter "until=168h" --volumes
su - antsva -c 'podman system prune -af --filter "until=168h" --volumes'

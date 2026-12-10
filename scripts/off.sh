#!/bin/bash
# Graceful power-off: stop containers, then shut down.
# Containers use `restart: always`, so they come back on the next boot even after
# this explicit `docker stop` (with `unless-stopped` they would stay down).
sync
if [ "$(docker ps -q)" ]; then docker stop $(docker ps -q); fi
(sleep 2 && sudo poweroff) & exit 0

#!/bin/bash

# It just works!
# - https://github.com/karekoho/valgrind-container
# - https://stackoverflow.com/questions/75292406/memchk-valgrind-reporting-inconsistent-results-in-different-docker-hosts

docker run --rm -ti \
    -v ./:/valgrind \
    os-lab2-valgrind:latest \
    "ulimit -n 1024; ./scripts/valgrind.bash"

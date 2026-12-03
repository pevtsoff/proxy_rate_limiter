#!/usr/bin/env bash
# Local debug mode: starts PostgreSQL, Redis and the stub target API in Docker. The proxy is not
# started here; run/debug it from IntelliJ IDEA (main class
# com.example.ratelimiter.ProxyRateLimiterApplication) with .env.local-debug loaded as its
# environment (e.g. EnvFile plugin).
#
# .env.local-debug is created from .env.example on first use (an existing file is never
# overwritten) and is used both by docker compose and by the IDE run configuration.
#
#   ./run-local.sh         start postgres, redis and target-api
#   ./run-local.sh logs    follow the container logs
#   ./run-local.sh down    stop everything (add -v to also drop the database volume)
set -euo pipefail
cd "$(dirname "$0")"

ENV_FILE=.env.local-debug

# .env.example targets the full Docker stack; the proxy on the host additionally needs to reach
# the containers through the ports they publish on localhost.
host_proxy_overrides() {
  local postgres_port redis_port target_api_port
  postgres_port=$(sed -nE 's/^POSTGRES_PORT=(.*)/\1/p' .env.example)
  redis_port=$(sed -nE 's/^REDIS_PORT=(.*)/\1/p' .env.example)
  target_api_port=$(sed -nE 's/^TARGET_API_PORT=(.*)/\1/p' .env.example)
  cat <<ENV

# Proxy running on the host (IntelliJ IDEA): reaches the containers through their published
# ports. Keep these in sync with POSTGRES_PORT, REDIS_PORT and TARGET_API_PORT above.
POSTGRES_HOST=localhost
POSTGRES_INTERNAL_PORT=${postgres_port}
REDIS_HOST=localhost
REDIS_INTERNAL_PORT=${redis_port}
TARGET_API_URL=http://localhost:${target_api_port}
ENV
}

create_env_file_if_missing() {
  [[ -f "${ENV_FILE}" ]] && return
  { cat .env.example; host_proxy_overrides; } > "${ENV_FILE}"
  chmod 600 "${ENV_FILE}"
  echo "Created ${ENV_FILE} from .env.example"
}

create_env_file_if_missing
set -a; source "${ENV_FILE}"; set +a
COMPOSE=(docker compose --env-file "${ENV_FILE}"
  -f src/main/docker/docker-compose.local-debug.yml)

start_dependencies() {
  "${COMPOSE[@]}" up -d --build --wait
  cat <<INFO

Local debug stack is up (start the proxy from IntelliJ IDEA with ${ENV_FILE}):
  PostgreSQL     localhost:${POSTGRES_PORT}  (db ${POSTGRES_DB}, user ${POSTGRES_USER})
  Redis          localhost:${REDIS_PORT}
  Target API     http://localhost:${TARGET_API_PORT}/swagger-ui.html
INFO
}

case "${1:-up}" in
  up) start_dependencies ;;
  logs) exec "${COMPOSE[@]}" logs -f ;;
  down) shift; exec "${COMPOSE[@]}" down "$@" ;;
  *) echo "usage: $0 [up|logs|down]"; exit 1 ;;
esac

FROM ghcr.io/opensafely-core/research-template:v0

COPY --from=caddy:2-alpine /usr/bin/caddy /usr/local/bin/caddy
COPY Caddyfile /etc/caddy/Caddyfile

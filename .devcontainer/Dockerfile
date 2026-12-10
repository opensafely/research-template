FROM mcr.microsoft.com/devcontainers/base:ubuntu-22.04

COPY --from=caddy:2-alpine /usr/bin/caddy /usr/local/bin/caddy
COPY Caddyfile /etc/caddy/Caddyfile

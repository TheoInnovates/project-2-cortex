# hadolint ignore=DL3007
FROM caddy:builder AS builder

RUN xcaddy build \
    --with github.com/caddy-dns/route53@v1.6.0

# hadolint ignore=DL3007
FROM caddy:latest

COPY --from=builder /usr/bin/caddy /usr/bin/caddy

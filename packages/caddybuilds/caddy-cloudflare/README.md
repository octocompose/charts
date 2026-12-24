# caddy-cloudflare

A Caddy build from `ghcr.io/caddybuilds/caddy-cloudflare` with the DNS
provider modules compiled in, so `tls { dns cloudflare }` works without a
custom build. Pinned reference:
`octocompose.dev/v1/packages/caddybuilds/caddy-cloudflare@v2.11.9/r1`.

## Tags

| tag | image | version dir |
| --- | --- | --- |
| `v2`, `v2.11`, `latest` | `ghcr.io/caddybuilds/caddy-cloudflare:2.11.9` | `v2.11.9/r1` |
| `v2-alpine`, `latest-alpine` | `ghcr.io/caddybuilds/caddy-cloudflare:2.11.9-alpine` | `v2.11.9/r1` (`alpine` variant) |
| `v2-slim`, `latest-slim` | `ghcr.io/caddybuilds/caddy-cloudflare:2.11.9-slim` | `v2.11.9/r1` (`slim` variant) |

This is a separate package from `packages/library/caddy` rather than a variant
of it: the images come from a different repository, and a variant codename has
to be a tag suffix within one repository.

## What `#Service` gives you

The same runtime contract as the official image — `restart: always`, `#Ports`
with `80` and `443` unpublished, a `caddy version` healthcheck (the binary
probe works on the slim base too) — plus the DNS modules. The image ships no
Caddyfile: mount one at `/config/Caddyfile` and seed it on first start.

## What your chart supplies

- `/config`, `/data`, and `/var/log/caddy` as volumes
- the Caddyfile with the DNS challenge, e.g.

  ```
  example.com {
      tls {
          dns cloudflare {env.CLOUDFLARE_API_TOKEN}
      }
      reverse_proxy app:8080
  }
  ```

- `CLOUDFLARE_API_TOKEN` as a secret or environment

## Notes

- Version dirs are immutable: an upstream patch lands as a new `<semver>/r1`
  (or `r<N+1>` for a variant) with the tags re-pointed.
- `python3 scripts/check.py packages packages/caddybuilds/caddy-cloudflare`
  renders every variant as a compose service and validates it.

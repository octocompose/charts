# caddy

Caddy from the official image, alpine-based. Pinned reference:
`octocompose.dev/v1/packages/library/caddy@v2.11.9/r1`.

## Tags

| tag | image | version dir |
| --- | --- | --- |
| `v2`, `v2.11`, `latest` | `docker.io/library/caddy:2.11.9-alpine` | `v2.11.9/r1` |

The suffix-free upstream tag is the Debian build; alpine is this version's
default because it is what the deployments run. A Debian base is reached by
overriding `image`, not through a variant, because a variant codename has to
be a tag suffix (see `packages/library/postgres` for the same pattern).

## What `#Service` gives you

`image`, `restart: always`, `#Ports` with `80` and `443` unpublished by
default, and a `caddy version` healthcheck — the binary probe works on every
base, while the admin API on `localhost:2019` is the deeper check a deployment
can add.

The image ships no Caddyfile: seed one on first start, as the deployments do:

```sh
sh -c 'if [ ! -f /config/Caddyfile ]; then
  printf "{\n\tadmin localhost:2019\n}\n:80 {\n\trespond \"Caddy initializing...\" 503\n}\n" > /config/Caddyfile
fi; exec caddy run --config /config/Caddyfile --adapter caddyfile'
```

## What your chart supplies

- `/config` (the Caddyfile), `/data` (certificates, ACME state), and
  `/var/log/caddy` (access logs) as volumes
- the Caddyfile content, or a templated config directory
- `ACME_EMAIL`, `CLOUDFLARE_API_TOKEN` and friends as environment or secrets,
  depending on the challenge you configure

## Notes

- Version dirs are immutable: an upstream patch lands as a new `<semver>/r1`
  with the tags re-pointed.
- `python3 scripts/check.py packages packages/library/caddy` renders the
  version as a compose service and validates it.
- For the ACME DNS challenge you need a build with the provider module
  compiled in: use `packages/caddybuilds/caddy-cloudflare` instead of layering
  it onto this one.

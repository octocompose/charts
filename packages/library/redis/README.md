# redis

Redis, one tag per upstream major. Pinned reference:
`octocompose.dev/v1/packages/library/redis@v8.12.2/r1`.

## Tags

| tag | image | version dir |
| --- | --- | --- |
| `v7` | `docker.io/library/redis:7.4.12` | `v7.4.12/r1` |
| `v8`, `latest` | `docker.io/library/redis:8.12.2` | `v8.12.2/r1` |

## What `#Service` gives you

`image`, `restart: always`, a `redis-cli ping` healthcheck, and `#Ports` with
`6379` unpublished by default - bind it into your chart's `values.ports` and
render it with `pt.#Publish` from `lib/ports` when the instance has to be
reachable from outside the project network.

## What your chart supplies

- a volume on `/data` when persistence matters (`appendonly yes`, or a
  snapshot mount)
- `REDIS_PASSWORD` (or `--requirepass` in `command`) when the instance is
  reachable by anything but its own project

## Notes

- Version dirs are immutable: an upstream patch lands as a new `<semver>/r1`
  with the tags re-pointed.
- `python3 scripts/check.py packages packages/library/redis` renders every
  version as a compose service and validates it.
- `packages/library/valkey` is the wire-compatible alternative if your
  licensing or support story prefers the Linux Foundation fork; both are
  maintained upstream, so this is a policy choice rather than a version one.

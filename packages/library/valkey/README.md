# valkey

Valkey, the Redis-compatible fork, one tag per upstream major. Pinned
reference: `octocompose.dev/v1/packages/library/valkey@v9.2.2/r1`.

## Tags

| tag | image | version dir |
| --- | --- | --- |
| `v8` | `docker.io/valkey/valkey:8.1.13` | `v8.1.13/r1` |
| `v9`, `latest` | `docker.io/valkey/valkey:9.2.2` | `v9.2.2/r1` |

## What `#Service` gives you

`image`, `restart: always`, a `valkey-cli ping` healthcheck, and `#Ports` with
`6379` unpublished by default - bind it into your chart's `values.ports` and
render it with `pt.#Publish` from `lib/ports` when the instance has to be
reachable from outside the project network.

## What your chart supplies

- a volume on `/data` when persistence matters
- `command` with `--requirepass` (or the equivalent `REDIS_ARGS` /
  `VALKEY_ARGS`) when the instance is reachable by anything but its own
  project

## Notes

- Version dirs are immutable: an upstream patch lands as a new `<semver>/r1`
  with the tags re-pointed.
- `python3 scripts/check.py packages packages/library/valkey` renders every
  version as a compose service and validates it.

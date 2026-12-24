# postgres

PostgreSQL, one tag per upstream major. Pinned reference:
`octocompose.dev/v1/packages/library/postgres@v18.7.0/r1`.

## Tags

| tag | image | version dir |
| --- | --- | --- |
| `v15` | `docker.io/library/postgres:15.20` | `v15.20.0/r1` |
| `v18`, `v18-alpine` | `docker.io/library/postgres:18.7-alpine3.24` | `v18.7.0/r1` |
| `v19`, `v19-bookworm` | `docker.io/library/postgres:19-bookworm` | `v19.0.0/r1` |
| `v19-alpine`, `latest`, `latest-alpine` | `docker.io/library/postgres:19-alpine` | `v19.0.0/r1` (`alpine` variant) |

`v18` has no suffix-free upstream track, so the alpine image is that version's
default and `v18-alpine` binds `#Service` rather than a variant.

## What `#Service` gives you

`image`, `restart: always`, `stop_signal: SIGINT`, a `pg_isready` healthcheck
that follows `POSTGRES_USER` / `POSTGRES_DB` from the environment, and
`#Ports` with `5432` unpublished by default - bind it into your chart's
`values.ports` and render it with `pt.#Publish` from `lib/ports` when the
database has to be reachable from outside the project network.

## What your chart supplies

- a volume on `/var/lib/postgresql/data`
- `POSTGRES_DB`, `POSTGRES_USER`, and `POSTGRES_PASSWORD_FILE` (or
  `POSTGRES_PASSWORD`) as environment or secrets

## Notes

- Version dirs are immutable: an upstream patch lands as a new `<semver>/r1`
  (or `r<N+1>` for a variant) with the tags re-pointed.
- `python3 scripts/check.py packages packages/library/postgres` renders every
  version and variant as a compose service and validates it.

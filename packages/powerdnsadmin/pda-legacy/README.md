# pda-legacy

`powerdnsadmin/pda-legacy`, the PowerDNS-Admin web UI for PowerDNS
authoritative servers. Upstream tags are calendar versioned, so the year
track is `v2026`. Pinned reference:
`octocompose.dev/v1/packages/powerdnsadmin/pda-legacy@v2026.11.3/r1`.

## Tags

| tag | image | version dir |
| --- | --- | --- |
| `v2026`, `latest` | `docker.io/powerdnsadmin/pda-legacy:2026.11.3` | `v2026.11.3/r1` |

## What `#Service` gives you

`image`, `restart: unless-stopped`, a `wget` healthcheck against the web
UI on :80, and `#Ports` with `80` unpublished by default.

## What your chart supplies

- `environment`: `SQLALCHEMY_DATABASE_URI` pointing at the chart's
  database (the package cannot know it) plus the gunicorn tuning
  (`GUNICORN_TIMEOUT`, `GUNICORN_WORKERS`, `GUNICORN_LOGLEVEL`,
  `OFFLINE_MODE`)
- the `db_password` secret that URI references
- `/app/upload` as a volume for the UI's uploads
- the port publishing: bind `#Ports` into your `values.ports` or render
  your own entry with `pt.#Publish`
- `depends_on` on the authoritative server, if the chart runs one

## Notes

- Version dirs are immutable: an upstream release lands as a new
  `<semver>/r1` with the tags re-pointed.
- `python3 scripts/check.py packages packages/powerdnsadmin/pda-legacy`
  renders the version as a compose service and validates it.

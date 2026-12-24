# mariadb

MariaDB, one tag per upstream major, with the UBI flavour on a tag suffix.
Pinned reference: `octocompose.dev/v1/packages/library/mariadb@v13.1.2/r1`.

## Tags

| tag | image | version dir |
| --- | --- | --- |
| `v12` | `docker.io/library/mariadb:12.3.4` | `v12.3.4/r1` |
| `v13`, `latest` | `docker.io/library/mariadb:13.1.2` | `v13.1.2/r1` |
| `v13-ubi`, `latest-ubi` | `docker.io/library/mariadb:13.1.2-ubi` | `v13.1.2/r1` (`ubi` variant) |

`channels.ubi` lists the codenames a flavour may bind (`ubi10`, `ubi9`,
`ubi`), so a chart can pick the exact base image instead of the family
default.

## What `#Service` gives you

`image`, `restart: always`, the image's own
`healthcheck.sh --connect --innodb_initialized` probe, and `#Ports` with
`3306` unpublished by default — bind it into your chart's `values.ports` and
render it with `pt.#Publish` from `lib/ports`.

## What your chart supplies

- a volume on `/var/lib/mysql`
- `MARIADB_DATABASE`, `MARIADB_USER`, and `MARIADB_PASSWORD_FILE` /
  `MARIADB_ROOT_PASSWORD_FILE` as environment or secrets
- any first-boot SQL as a `pre_start` hook writing into
  `/docker-entrypoint-initdb.d`

## Notes

- Version dirs are immutable: an upstream patch lands as a new `<semver>/r1`
  (or `r<N+1>` for a variant) with the tags re-pointed.
- `python3 scripts/check.py packages packages/library/mariadb` renders every
  version and variant as a compose service and validates it.

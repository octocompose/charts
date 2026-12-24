# charts

Reusable CUE charts for [OctoCompose](https://octocompose.dev/), consumed and
published by [`octoctl`](https://github.com/octocompose/octoctl).

This repository is a charts monorepo: one Git repo hosting deployable app
charts and reusable library packages, with trust anchored in SSH-signed
commits.

## Using a chart

Point `octoctl` at a chart reference to initialize a deployment:

```bash
octoctl octo init octocompose.dev/v1/apps/penpot ./penpot
```

Chart references are Go-style paths with an optional version suffix:

- `octocompose.dev/v1/apps/penpot@v2.19.5/r1` - exact version and
  packaging revision (`octocompose.dev` is the permanent vanity alias for
  `github.com/octocompose/charts`, and `v1` is the branch to pin)
- `...@v2.19.5` - auto-selects the latest `r<N>` revision under `v2.19.5/`
- Prereleases work too: `...@v2.19.5-beta.1/r1`

Well-known forges (GitHub, GitLab, Codeberg, ...) resolve
`<host>/<owner>/<repo>` plus subpath; self-hosted Git servers can use a `.git`
suffix (e.g. `git.example.com/org/charts.git/apps/penpot@v2.19.5/r1`).
Third-party single-chart repositories are supported the same way.

`octoctl` verifies every ref of the chart repo from genesis against the
repo's root `signing/` (the root commit defines the trusted keys and must be
signed by a maintainer among them; every later commit's signature must chain
back to those keys), pins the repo under `octocompose/sources/<repo>/`
(`url`, `branch`, `revision`, `signers-hash` - the tree hash of `signing/`
at the pinned revision) and the installed chart version under
`octocompose/targets/<name>@<operator>/versions/`, then renders your
`compose.yaml` on every run. `octoctl octo upgrade` steps through
`@<semver>/r<N>` versions with every step preflight-rendered before any
container is touched.

## Layout

```text
charts/
  cue.mod/
    module.cue              # module: "github.com/octocompose/charts"
  signing/                  # root trust dir: <role>/<key-id>/<version>/key.pub
  packages/                 # reusable service packages: <org>/<name>/<semver>/r<N>/version.cue
    library/                # docker.io's official-image namespace
      postgres/
        package.cue         # package pkg - tag bindings + channels (mutable)
        v15.20.0/r1/version.cue   # package ver - #Service (immutable)
      mariadb/
        package.cue
        v13.1.2/r1/version.cue   # package ver - #Service + variants ("ubi")
    caddybuilds/            # a third-party image namespace: ghcr.io/caddybuilds/...
      caddy-cloudflare/
        package.cue
        v2.11.9/r1/version.cue
  apps/                     # immutable deployable charts: <name>/<semver>/r<N>/
    penpot/v2.19.5/r1/
  lib/                      # immutable chart libraries: <name>/r<N>/lib.cue
    incus-storage/r1/
    network/r1/
  features/                 # immutable feature definitions: <name>/r<N>/feature.cue
    incus-templated/r1/
```

`apps/`, `packages/`, `lib/`, and `features/` are the fixed kind
segments; below them any depth is allowed (`apps/vendor/immich/v3.4.2/r1` is as
valid as `apps/immich/v3.4.2/r1`), and a release is the directory ending in
`<semver>/r<N>` - never a fixed segment position. The same applies under
`packages/`, where a package is any `<org>/<name>` holding a `package.cue` and
a version dir any `<semver>/r<N>` holding a `version.cue`; the org segment
mirrors the image namespace, so `library` holds docker.io's official images
(`packages/library/postgres` is `docker.io/library/postgres`) and a
third-party image gets its own org (`packages/caddybuilds/caddy-cloudflare` is
`ghcr.io/caddybuilds/caddy-cloudflare`). Packages sit under `packages/` so the
tree mirrors the module paths charts import:
`packages/library/postgres/v15.20.0/r1` is
`github.com/octocompose/charts/packages/library/postgres/v15.20.0/r1`. Under
`features/`, a revision is `<name>/r<N>/` holding a `feature.cue`, immutable
once pushed, like app releases.

A library package keeps its whole mutable surface in one file,
`packages/<org>/<name>/package.cue` (`package pkg`): `tags:` binds a tag
key (`v13`, `v13-ubi`, `latest`) to a version's `#Service` or one of its
`variants:`, and `channels:` lists the variant codenames a flavor may bind.
The version dirs (`<semver>/r<N>/version.cue`, `package ver`) hold `#Service`
and its concrete image variants and are immutable once published - adding a
variant to a released version is a new `r<N+1>` via
`octoctl octo chart version`, plus re-pointed tags in `package.cue`. A package
is a published contract, so each one carries a `README.md` stating the tag
table, what `#Service` provides (image, restart, healthcheck, `#Ports`) and
what the consuming chart must supply (mounts, environment, secrets). Apps
import the package (`.../packages/library/mariadb:pkg`) and pick a tag
(`db.tags."v13"`); a library package is importable cross-repo once the
consumer's deployment pins both repos under `octocompose/sources/`, and
octoctl resolves the import from the pinned, signature-verified checkout via
`cue.mod/pkg/` links - imports never trigger a fetch. Read a package's
bindings with `octoctl octo chart package packages/library/<name> [--json]`.

This repository is the monorepo form of an OctoCompose chart repo. Vendors can
instead host their chart inside their own repository under an `octo/`
directory (module root and trust anchor at `octo/cue.mod` + `octo/signing`,
versions at `octo/vX/rN`), referenced as `<host>/<owner>/<repo>/octo@vX/rN`
or via the bare `<host>/<owner>/<repo>@vX/rN`. The two forms can mirror each
other; the vendor's own repo is canonical for its chart.

The repo root is a standard CUE module, so `cue vet`, `cue fmt`, and CUE LSP
autocomplete work natively with no custom dependency solver. All version
directory names must be CUE import-path conformant (lowercase `[a-z0-9]`, `-`,
`.`, `_` only) - enforced by `octoctl octo chart init` and
`octoctl octo chart push`.

### Versioning

`apps/` uses two-level `<semver>/r<N>` versioning:

- The parent folder is pure SemVer 2.0 (`v2.19.5`, `v2.19.5-beta.1`), ordered
  with standard `golang.org/x/mod/semver.Compare`.
- The `r<N>` subfolder is the packaging revision, tie-breaking on the integer
  (`r1` < `r2` < `r10`). Bumping a released chart always means a new `r<N+1>`
  (or new SemVer) directory - released directories under `apps/` and library
  version dirs under `packages/library/` are strictly immutable, enforced by
  CI, `octoctl octo chart push`, and `octoctl octo chart merge`. The same
  immutability applies to `features/<name>/r<N>/`.

`packages/library/` holds reusable service packages: immutable
`<name>/<semver>/r<N>/version.cue` files (`package ver`) defining `#Service`
plus their image `variants:`, and one mutable `package.cue` per package
(`package pkg`) binding tags to a version or one of its variants. Patch
updates publish a new version dir and re-point the bindings - existing
deployments stay isolated by their pinned Git commit SHA, and apps pinned at
an older revision are untouched until a tag they consume moves. Apps import
the package and pick a tag (e.g.
`import db "github.com/octocompose/charts/packages/library/mariadb:pkg"` and
`db.tags."v13"`); an app may also import a version dir directly
(`.../mariadb/v13.1.2/r1:ver`) to stay deliberately stuck.

### Chart structure

Each app release directory contains:

```text
apps/penpot/v2.19.5/r1/
  chart.cue                 # metadata (name, appVersion, maintainers), upgrade hooks
  config.cue                # user-facing values schema (*defaults + required fields)
  services.cue              # compose services, native CUE imports from packages/library/*
  services.incus.cue        # optional engine-specific file (@if(incus))
  examples/
    default/
      values.yaml         # sample chart values (validated in CI)
      compose.yaml        # full sample deployment, only when values cannot express it
                          # (extensions, x-octocompose.octoctl, multi-chart)
```

End users never edit chart files: they override with plain `values:` under the
`charts:` entry of their own `compose.yaml` (see the
[octoctl README](https://github.com/octocompose/octoctl/blob/main/README.md)).

## Trust & distribution

- Charts are distributed as plain Git repositories - no OCI registry, no GPG.
- Every commit on every live branch (`main`, `v1`) is SSH-signed (`git commit -S` with
  `gpg.format=ssh`); publishing goes through `octoctl octo chart push` or
  `octoctl octo chart merge`, so a single signed commit verifies the whole repo
  snapshot.
- Trusted keys live in the root `signing/` directory as
  `signing/<role>/<key-id>/<version>/key.pub` (plus optional `comment`,
  `expiry` and `scopes` files). Roles: `maintainer` signs commits and may
  edit `signing/`; `signer` signs commits only. The root commit defines the
  keys and must be signed by a maintainer among them. One repo is one trust
  domain; separate trust domains use separate repos. Commits touching
  `signing/` require a maintainer signature and must leave at least one
  active maintainer. Keys are never removed or re-keyed: revoking means
  adding an `expiry` file (RFC 3339 UTC cutoff, optional reason on line 2),
  and verification rejects removals, fingerprint changes and reactivations.
- `octoctl` fetches full clones and verifies every ref from genesis, then
  pins the repo under `octocompose/sources/<repo>/` (`url`, `branch`,
  `revision`, `signers-hash`). Deployments trust the chart repo through that
  pin; no per-user key copies live under `octocompose/`.

## Authoring

| Command                                           | Purpose                                                                                          |
| ------------------------------------------------- | ------------------------------------------------------------------------------------------------ |
| `octoctl octo chart init --repo <dir>`            | Scaffold a charts monorepo root (`cue.mod/`, `signing/`, `packages/`, `apps/`)                     |
| `octoctl octo chart init <dir>`                   | Scaffold a new chart (`chart.cue`, `config.cue`, `services.cue`, `examples/default/values.yaml`) |
| `octoctl octo chart version <from-dir> <new-ver>` | Copy a version dir to a sibling revision/version, update metadata, validate                      |
| `octoctl octo chart package <dir> [--json]`       | Print a library package's tag bindings, versions (with variants), and channels                   |
| `octoctl octo chart push <version-dir>`           | Validate, enforce immutability, SSH-sign and push an `apps/` release                             |
| `octoctl octo chart merge <pr-id>`                | Fetch a PR, validate immutability, `packages/library/` and `apps/`, SSH-sign locally, and push   |

`octoctl octo chart push` validates the `<semver>/r<N>` path and CUE against the
Compose Spec, confirms every example under `examples/`
(`*/values.yaml`, `*/compose.yaml`) renders a valid deployment,
refuses to overwrite an already-published version directory, checks the
local signing key is listed and not revoked in root `signing/`, then creates
an SSH-signed commit with only
the new version directory and pushes. `--dry-run` runs all checks without
committing, usable in CI.

### Naming and prefix

Every app chart exposes `values.prefix`, defaulting to `"<app>-"` (apps whose
upstream compose names use underscores keep that separator, e.g. immich's
`"immich_"`). It is prepended to the name of every service, network, and volume, including the
references to them (`depends_on`, volume mounts, and hostnames embedded in
environment/config values). Resources named exactly like the app keep their
name, so the default renders the same names as before:

```cue
values: {
	// Prefix prepended to every service, network, and volume name.
	prefix: *"penpot-" | string
}
```

Override it in deployment values to run several instances of one app next to
each other, or set it to `""` to render unprefixed names:

```yaml
x-octocompose:
  charts:
    - chart: octocompose.dev/v1/apps/penpot/v2.19.5/r1
      values:
        prefix: prod- # prod-backend, prod-postgres, prod-assets, prod-dnscrypt, ...
        # prefix: ""    # backend, postgres, assets, ... (app's own service keeps the app name)
```

`octo init` prompts for `values.prefix` (`@init(prompt)`): a blank answer keeps
the chart default, and answering `""` or `''` clears it (empty prefix).

### Automation

The `update-library` workflow (weekly cron + manual dispatch) runs
`scripts/check.py library --fix` and opens a PR from the `bot/library-updates`
branch whenever upstream image tags moved: a moved upstream version publishes
a new `<semver>/r1` version dir and re-points every binding on the old
version, a moved variant image lands as `r<N+1>` (version dirs are immutable)
with the tags re-pointed, and a tag whose version already lists the new
codename is re-pointed in `package.cue` alone. After reviewing the PR, merge
it with one copy&paste command:

```sh
just merge-pr <pr-number>   # = octoctl octo chart merge <pr-id>
```

which validates immutability and CUE, SSH-signs the merge commit locally, and
pushes to `main`. Use `just merge-pr-dry <pr-number>` to preview the checks
without pushing.

The `update-apps` workflow (weekly cron + manual dispatch) does the same for
apps: `scripts/check.py upstream --fix` scaffolds a new
`apps/<name>/<semver>/r1` per app whose current major has a newer upstream
release (via `octoctl octo chart version`) and opens a PR from the
`bot/app-updates` branch. Newer upstream majors are only reported, never
bumped automatically - they may need `on: "upgrade"` hooks and are a human
decision. Locally: `just fix-apps`.

Both walkers list upstream tags through a pull-through cache when one is
configured: `DOCKER_PROXY` points the docker.io lookups at it and `GHCR_PROXY`
the ghcr.io ones, as a bare host or a full URL. `just` loads them from `.env`
(`cp .env.sample .env`, then `just fix`), so a machine on the cache's network
never talks to the upstream registries. The cache serves the same registry API
under its own host, so image paths are unchanged and no upstream token is
fetched; a cache that cannot answer `/v2/<name>/tags/list` (it is optional)
falls back to the upstream registry with one note on stderr, which is also what
happens when the cache is unreachable. The workflows leave both unset.

`python3 scripts/check.py packages` (no `--fix`) renders every package version
dir, and every variant it declares, as a one-service compose file and validates
it with `octoctl octo config validate`. That is what keeps the catalog honest:
an entry nothing imports is still exercised, so a broken image reference,
healthcheck or `#Ports` binding fails here instead of in someone else's
deployment. The bare `check.py` invocation runs it alongside `apps`, `library`
and `upstream`.

## License

[Apache License 2.0](LICENSE)

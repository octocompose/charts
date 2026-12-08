# charts

Reusable CUE charts for [OctoCompose](https://octocompose.dev/), consumed and
published by [`octoctl`](https://github.com/octocompose/octoctl).

This repository is a charts monorepo: one Git repo hosting deployable app
charts and mutable reusable library tracks, with trust anchored in SSH-signed
commits.

## Using a chart

Point `octoctl` at a chart reference to initialize a deployment:

```bash
octoctl octo init octocompose.dev/apps/penpot ./penpot
```

Chart references are Go-style paths with an optional version suffix:

- `octocompose.dev/apps/penpot@v2.19.5/r1` - exact version and
  packaging revision (`octocompose.dev` is the permanent vanity alias for
  `github.com/octocompose/charts`)
- `...@v2.19.5` - auto-selects the latest `r<N>` revision under `v2.19.5/`
- Prereleases work too: `...@v2.19.5-beta.1/r1`

Well-known forges (GitHub, GitLab, Codeberg, ...) resolve
`<host>/<owner>/<repo>` plus subpath; self-hosted Git servers can use a `.git`
suffix (e.g. `git.example.com/org/charts.git/apps/penpot@v2.19.5/r1`).
Third-party single-chart repositories are supported the same way.

`octoctl` verifies the chart repo's SSH-signed commit on `main` against the
repo's root `signers/`, pins the repo under `octocompose/sources/<repo>/`
(`url`, `branch`, `revision`) and the installed chart version under
`octocompose/targets/<name>@<operator>/versions/`, then renders your
`compose.yaml` on every run. `octoctl octo upgrade` steps through
`@<semver>/r<N>` versions with every step preflight-rendered before any
container is touched.

## Layout

```text
charts/
  cue.mod/
    module.cue              # module: "github.com/octocompose/charts"
  signers/                  # root trust dir, one .pub file per key
  library/                  # mutable major/flavor tracks: <name>/<track>/<name>.cue
    postgres/{v15,v18-alpine,latest}/
    mariadb/{v12,v13,latest}/
    redis/{v7,latest}/
    valkey/{v8,v9,latest}/
  apps/                     # immutable deployable charts: <name>/<semver>/r<N>/
    penpot/v2.19.5/r1/
    penpot/v2.19.5/r1/
```

`apps/` and `library/` are fixed kind segments; below them any depth is
allowed (`apps/vendor/immich/v3.4.2/r1` is as valid as `apps/immich/v3.4.2/r1`),
and a release is the directory ending in `<semver>/r<N>` - never a fixed
segment position. The same applies under `library/`, where a track is any
directory holding a `*.cue` file.

This repository is the monorepo form of an OctoCompose chart repo. Vendors can
instead host their chart inside their own repository under an `octo/`
directory (module root and trust anchor at `octo/cue.mod` + `octo/signers`,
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
  (or new SemVer) directory - released directories under `apps/` are strictly
  immutable, enforced by CI, `octoctl octo chart push`, and
  `octoctl octo chart merge`.

`library/` holds mutable major/flavor tracks (`v15`, `v18-alpine`, `latest`,
...) that define `#Service` directly with pinned image tags. Library packages
are importable cross-repo: a chart in another repository (e.g. a vendor's
`octo/` chart) may import `github.com/octocompose/charts/library/valkey/v9`
once the consumer's deployment pins both repos under `octocompose/sources/`;
octoctl resolves the import from the pinned, signature-verified checkout via
`cue.mod/pkg/` links — imports never trigger a fetch. Patch updates
within a track are edited in place (existing deployments stay isolated by their
pinned Git commit SHA); breaking major updates live in separate tracks. Apps
import directly from `library/` (e.g.
`github.com/octocompose/charts/library/postgres/v15:postgres`).

### Chart structure

Each app release directory contains:

```text
apps/penpot/v2.19.5/r1/
  chart.cue                 # metadata (name, appVersion, maintainers), upgrade hooks
  config.cue                # user-facing values schema (*defaults + required fields)
  services.cue              # compose services, native CUE imports from library/*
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
- Every commit on `main` is SSH-signed (`git commit -S` with
  `gpg.format=ssh`); publishing goes through `octoctl octo chart push` or
  `octoctl octo chart merge`, so a single signed commit verifies the whole repo
  snapshot.
- Authorized release signers are listed in the root `signers/` directory, one
  `.pub` file per key (e.g. `signers/<name>/<key>.pub`). One repo is one trust
  domain; separate trust domains use separate repos. Revoking a key is a
  single `rm`, and updates to `signers/` are only accepted in commits signed
  by an already-trusted key.
- `octoctl` fetches with blobless sparse clones, walking
  `<old-revision>..HEAD` to verify every `signers/` handoff commit while
  downloading only the needed blobs. Users pin trusted keys per repo under
  `octocompose/signers/<repo>/` (TOFU on first fetch, or
  `octoctl octo trust add github:<username>`).

## Authoring

| Command                                           | Purpose                                                                                          |
| ------------------------------------------------- | ------------------------------------------------------------------------------------------------ |
| `octoctl octo chart init --repo <dir>`            | Scaffold a charts monorepo root (`cue.mod/`, `signers/`, `library/`, `apps/`)                    |
| `octoctl octo chart init <dir>`                   | Scaffold a new chart (`chart.cue`, `config.cue`, `services.cue`, `examples/default/values.yaml`) |
| `octoctl octo chart version <from-dir> <new-ver>` | Copy a version dir to a sibling revision/version, update metadata, validate                      |
| `octoctl octo chart push <version-dir>`           | Validate, enforce immutability, SSH-sign and push an `apps/` release                             |
| `octoctl octo chart merge <pr-id>`                | Fetch a PR, validate immutability, `library/` and `apps/`, SSH-sign locally, and push            |

`octoctl octo chart push` validates the `<semver>/r<N>` path and CUE against the
Compose Spec, confirms every example under `examples/`
(`*/values.yaml`, `*/compose.yaml`) renders a valid deployment,
refuses to overwrite an already-published version directory, verifies the
signing key is in root `signers/`, then creates an SSH-signed commit with only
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
    - chart: octocompose.dev/apps/penpot
      values:
        prefix: prod- # prod-backend, prod-postgres, prod-assets, prod-dnscrypt, ...
        # prefix: ""    # backend, postgres, assets, ... (app's own service keeps the app name)
```

`octo init` prompts for `values.prefix` (`@init(prompt)`): a blank answer keeps
the chart default, and answering `""` or `''` clears it (empty prefix).

### Automation

The `update-library` workflow (weekly cron + manual dispatch) runs
`scripts/check.py library --fix` and opens a PR from the `bot/library-updates`
branch whenever upstream image tags moved. After reviewing the PR, merge it
with one copy&paste command:

```sh
just merge-pr <pr-number>   # = octoctl octo chart merge <pr-id>
```

which validates immutability and CUE, SSH-signs the merge commit locally, and
pushes to `main`. Use `just merge-pr-dry <pr-number>` to preview the checks
without pushing.

Signing setup is manual, once per machine: `octoctl octo trust generate
[identity]` creates an ed25519 signing keypair (under the octocompose config
dir, never overwritten) and prints the `git config` lines to enable SSH
commit signing with it.

The `update-apps` workflow (weekly cron + manual dispatch) does the same for
apps: `scripts/check.py upstream --fix` scaffolds a new
`apps/<name>/<semver>/r1` per app whose current major has a newer upstream
release (via `octoctl octo chart version`) and opens a PR from the
`bot/app-updates` branch. Newer upstream majors are only reported, never
bumped automatically - they may need `on: "upgrade"` hooks and are a human
decision. Locally: `just fix-apps`.

## License

[Apache License 2.0](LICENSE)

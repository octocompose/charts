# charts maintenance commands

set shell := ["bash", "-euo", "pipefail", "-c"]

set dotenv-load

[private]
default:
    @just --list

# Bump stale library package tags to the newest upstream registry tags.
fix:
    python3 scripts/check.py library --fix

# Bump every local app major to its newest same-major upstream tag and scaffold
# releases for upstream majors newer than the newest local dir, via
# `octoctl octo chart version`. New majors copy the previous config forward -
# review them for upgrade hooks.
fix-apps:
    python3 scripts/check.py upstream --fix

# Fix, validate apps, review what changed (git status/diff), recheck only the
# changed library tracks, then one whole-repo octo verify.
upgrade: fix
    #!/usr/bin/env bash
    set -euo pipefail
    python3 scripts/check.py apps
    echo "== changed by --fix =="
    git status --short -- packages/library apps
    git diff --stat -- packages/library
    echo "== recheck changed library packages =="
    lib_changed=$(git status --short -- packages/library | awk '{print $2}' | sort -u)
    if [[ -z "${lib_changed}" ]]; then
      echo "nothing changed"
    else
      python3 scripts/check.py library ${lib_changed}
      echo "== octo verify (whole repo) =="
      octoctl octo verify --repo "file://${PWD}"
    fi

# Half-automated merge of a reviewed chart PR (e.g. from the update-library bot).
# Copy&paste after reviewing the PR:  just merge-pr <pr-number>
merge-pr pr:
    octoctl octo chart merge {{ pr }}

# Preview the merge checks without pushing:  just merge-pr-dry <pr-number>
merge-pr-dry pr:
    octoctl octo chart merge {{ pr }} --dry-run

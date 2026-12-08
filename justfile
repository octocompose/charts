# charts maintenance commands

set shell := ["bash", "-euo", "pipefail", "-c"]

[private]
default:
    @just --list

# Bump stale library tracks to the newest upstream registry tags.
fix:
    python3 scripts/check.py library --fix

# Scaffold new apps/<name>/<semver>/r1 releases for newer upstream app versions
# (same major) via `octoctl octo chart version`.
fix-apps:
    python3 scripts/check.py upstream --fix

# Fix, validate apps, review what changed (git status/diff), recheck only the
# changed library tracks, then one whole-repo octo verify.
upgrade: fix
    #!/usr/bin/env bash
    set -euo pipefail
    python3 scripts/check.py apps
    echo "== changed by --fix =="
    git status --short -- library apps
    git diff --stat -- library
    echo "== recheck changed library tracks =="
    lib_changed=$(git status --short -- library | awk '{print $2}' | sort -u)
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

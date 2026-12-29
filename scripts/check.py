#!/usr/bin/env python3
"""Chart freshness and validity checks.

Subcommands:
  check.py library [--fix]   library package tags vs newest upstream registry
                             tags, read via `octoctl octo chart package --json`
                             (--fix publishes new version dirs and re-points
                             the bindings, dependabot-style)
  check.py apps              every apps/<name>/<ver>/rN compiles and its
                             examples (*/values.yaml, */compose.yaml)
                             pass `octoctl octo config validate`
  check.py packages          every package version dir, and every variant
                             it declares, renders to a compose service
                             that passes the same validator
  check.py upstream [--fix]  every local app major vs its newest same-major
                             upstream tag; --fix also scaffolds release dirs
                             for upstream majors newer than the newest local
                             one (via `octoctl octo chart copy`)

Tags are listed through the pull-through cache when one is configured:
`DOCKER_PROXY` for docker.io images and `GHCR_PROXY` for ghcr.io ones (bare
host or full URL). A cache that cannot list tags - `/v2/<name>/tags/list` is
optional - falls back to the upstream registry with one note on stderr, so the
same command works from inside and outside the network that hosts the cache.
Token requests carry basic auth when the registry's env vars are set -
`DOCKERHUB_USERNAME`/`DOCKERHUB_TOKEN` for docker.io (the names Docker's CI
docs use) and `GHCRIO_USER`/`GHCRIO_TOKEN` for ghcr.io - so tag listings
count against the account's rate limit instead of the anonymous one.
Each image is listed from its own registry host (docker.io, ghcr.io, quay.io,
codeberg.org, docker.gitea.com); a `direct-` host prefix names the upstream
registry directly, bypassing any cache.
Stdlib only; apps and library validation shell out to `octoctl` (must be in
PATH).
"""

import argparse
import base64
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
from pathlib import Path

VERSION_RE = re.compile(r"^(\d+)(?:\.(\d+))?(?:\.(\d+))?((?:-[a-z0-9.]+)*)$")
PRERELEASE_RE = re.compile(r"-(rc|beta|alpha|dev|nightly)", re.IGNORECASE)
SEMVER_DIR_RE = re.compile(r"^v\d+\.\d+\.\d+(?:-[0-9a-z.]+)?$")
REVISION_DIR_RE = re.compile(r"^r[1-9]\d*$")


def release_dirs_under(root):
    """Yield each apps/ release directory. The first <semver>/r<N> pair below
    apps/ ends the chart path, so apps/vendor/demo/v1.0.0/r1 is a release;
    anything deeper inside it is a file of that release, not a new chart."""
    apps = root / "apps"
    if not apps.is_dir():
        return
    stack = [apps]
    while stack:
        d = stack.pop()
        for child in sorted(p for p in d.iterdir() if p.is_dir()):
            if SEMVER_DIR_RE.match(child.name):
                revs = sorted(
                    p
                    for p in child.iterdir()
                    if p.is_dir() and REVISION_DIR_RE.match(p.name)
                )
                if revs:
                    yield from revs
                    continue
            stack.append(child)


def core_tuple(tag):
    m = VERSION_RE.match(tag)
    if not m:
        return None
    return (int(m.group(1)), int(m.group(2) or 0), int(m.group(3) or 0))


def variant(tag):
    m = VERSION_RE.match(tag)
    return m.group(4) if m else None


def fetch(url, headers=None):
    """GET url, retrying rate limits with backoff before giving up.

    A descriptive User-Agent: Cloudflare-fronted registries (docker.gitea.com)
    refuse the default Python-urllib one with 403.
    """
    headers = {"User-Agent": "octocompose-charts-check.py", **(headers or {})}
    for attempt in range(4):
        req = urllib.request.Request(url, headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=30) as r:
                return r.read(), dict(r.headers)
        except urllib.error.HTTPError as e:
            if e.code != 429 or attempt == 3:
                raise
            retry_after = e.headers.get("Retry-After") or ""
            wait = (
                min(int(retry_after), 60) if retry_after.isdigit() else 5 * 2**attempt
            )
            print(
                f"check.py: rate limited by {url}, retrying in {wait}s", file=sys.stderr
            )
            time.sleep(wait)


def registry_base(default):
    """The base URL of a registry API, honoring its pull-through cache.

    DOCKER_PROXY (docker.io) and GHCR_PROXY (ghcr.io) name a cache that
    serves the same registry API under its own host, so the image paths stay
    identical. A bare host means https.
    """
    var = {
        "https://registry-1.docker.io": "DOCKER_PROXY",
        "https://ghcr.io": "GHCR_PROXY",
    }.get(default)
    if var is None:
        return default
    proxy = os.environ.get(var, "").strip()
    if not proxy:
        return default
    if "://" not in proxy:
        proxy = "https://" + proxy
    return proxy.rstrip("/")


def list_tags(url, headers, base):
    """Every tag of a registry's tags/list, following its pagination."""
    tags = []
    while url:
        body, hdrs = fetch(url, headers)
        tags += json.loads(body).get("tags") or []
        url = None
        # Header casing and Link syntax differ per registry: docker.io sends
        # "link: <url>; rel=\"next\"", docker.gitea.com "Link: url; rel=next".
        link = next((v for k, v in hdrs.items() if k.lower() == "link"), "")
        m = re.search(r'<?([^;,<>\s]+)>?\s*;\s*rel="?next"?', link)
        if m:
            nxt = m.group(1)
            url = nxt if nxt.startswith("http") else base + nxt
    return tags


# A cache answers 404/405/501 when it does not route tags/list upstream.
NO_TAGS_CODES = (404, 405, 501)


def registry_tags(image, default, token_url, token_headers=None):
    """Every tag of image, resolved through its pull-through cache if any.

    A cache terminates the upstream authentication itself, so its requests
    carry no bearer token; that is why the token is only fetched on the
    upstream path, once the cache is out of the picture. token_headers
    authenticates that token request itself, when the registry accepts it.
    """
    # A large n collapses paging into one request where the registry honors
    # it (docker.io, codeberg, docker.gitea.com); ghcr.io caps at 1000 and
    # paginates the rest, which the Link header follows.
    path = f"/v2/{image}/tags/list?n=10000"
    base = registry_base(default)
    if base != default:
        try:
            return list_tags(base + path, {}, base)
        except urllib.error.HTTPError as e:
            if e.code not in NO_TAGS_CODES:
                raise
            print(
                f"check.py: {base} cannot list tags ({e.code}), using {default}",
                file=sys.stderr,
            )
        except urllib.error.URLError as e:
            print(
                f"check.py: {base} unreachable ({e.reason}), using {default}",
                file=sys.stderr,
            )
    token = json.loads(fetch(token_url.format(image=image), token_headers)[0])["token"]
    return list_tags(default + path, {"Authorization": f"Bearer {token}"}, default)


def basic_auth(user_var, token_var):
    """Basic auth header for a registry's token endpoint when both named env
    vars are set; None means anonymous. DOCKERHUB_USERNAME/DOCKERHUB_TOKEN
    for docker.io, GHCRIO_USER/GHCRIO_TOKEN for ghcr.io. Without them tag
    listings share the IP's anonymous rate limit."""
    user = os.environ.get(user_var, "").strip()
    token = os.environ.get(token_var, "").strip()
    if not user or not token:
        return None
    basic = base64.b64encode(f"{user}:{token}".encode()).decode()
    return {"Authorization": f"Basic {basic}"}


def docker_hub_tags(image):
    return registry_tags(
        image,
        "https://registry-1.docker.io",
        "https://auth.docker.io/token?service=registry.docker.io&scope=repository:{image}:pull",
        token_headers=basic_auth("DOCKERHUB_USERNAME", "DOCKERHUB_TOKEN"),
    )


def ghcr_tags(image):
    return registry_tags(
        image,
        "https://ghcr.io",
        "https://ghcr.io/token?service=ghcr.io&scope=repository:{image}:pull",
        token_headers=basic_auth("GHCRIO_USER", "GHCRIO_TOKEN"),
    )


def quay_tags(image):
    tags, page = [], 1
    while True:
        body, _ = fetch(
            f"https://quay.io/api/v1/repository/{image}/tag/?limit=1000&page={page}&onlyActiveTags=true"
        )
        data = json.loads(body)
        tags += [t["name"] for t in data.get("tags", [])]
        if len(data.get("tags", [])) < 1000:
            break
        page += 1
    return tags


def codeberg_tags(image):
    return registry_tags(
        image,
        "https://codeberg.org",
        "https://codeberg.org/v2/token?service=container_registry&scope=repository:{image}:pull",
    )


def gitea_tags(image):
    """docker.gitea.com lists its public tags without a token."""
    base = "https://docker.gitea.com"
    return list_tags(f"{base}/v2/{image}/tags/list?n=10000", {}, base)


def all_tags(image_ref):
    """Every upstream tag of image_ref, routed by its registry host.

    A first path component without a dot or port is a Docker Hub namespace,
    not a host. A direct- host prefix names the upstream registry itself,
    bypassing any pull-through cache (direct-quay.io is quay.io).
    """
    ref = image_ref.split(":", 1)[0]
    host, slash, name = ref.partition("/")
    if not slash or ("." not in host and ":" not in host and host != "localhost"):
        host, name = "docker.io", ref
    host = host.removeprefix("direct-")
    if host == "ghcr.io":
        return ghcr_tags(name)
    if host == "quay.io":
        return quay_tags(name)
    if host == "codeberg.org":
        return codeberg_tags(name)
    if host == "docker.gitea.com":
        return gitea_tags(name)
    if host == "docker.io":
        if "/" not in name:
            name = "library/" + name
        return docker_hub_tags(name)
    raise RuntimeError(f"no tag listing known for registry host {host!r} ({image_ref})")


def expected_tag(track, tags, aliases):
    """Newest stable tag a library track should point at."""
    m = re.match(r"^v(\d+)(?:-([a-z0-9.]+))?$", track)
    want_variant = m.group(2) if m else None
    want_major = int(m.group(1)) if m else None
    if track.startswith("latest"):
        want_major = None
        want_variant = track[len("latest") :].lstrip("-") or None
    best = None
    for t in tags:
        core = core_tuple(t)
        if core is None:
            continue
        v = variant(t) or ""
        if PRERELEASE_RE.search(v):
            continue
        if want_major is not None and core[0] != want_major:
            continue
        tv = v.lstrip("-")
        if want_variant is not None:
            fams = aliases.get(want_variant, {want_variant})
            if tv and not any(tv.startswith(a) for a in fams):
                continue
            if not tv and want_variant not in aliases:
                continue
        elif v:
            continue
        key = (core, v == "")
        if best is None or key > best[0]:
            best = (key, t)
    return best[1] if best else None


def pick_tag(track, tags, aliases):
    """Like expected_tag, but among the newest core prefer the most specific variant tag."""
    newest = expected_tag(track, tags, aliases)
    if newest is None:
        return None
    core = core_tuple(newest)
    m = re.match(r"^(?:latest|v\d+)(?:-([a-z0-9.]+))?$", track)
    want = m.group(1) if m else None
    cands = [
        t
        for t in tags
        if core_tuple(t) == core and not PRERELEASE_RE.search(variant(t) or "")
    ]
    if want:
        fams = aliases.get(want, {want})
        cands = [
            t
            for t in cands
            if not variant(t) or (variant(t) or "").lstrip("-").startswith(tuple(fams))
        ]
    else:
        cands = [t for t in cands if not variant(t)]
    return max(cands, key=lambda t: len(variant(t) or "")) if cands else newest


def fix(cue, image, new_tag):
    cur_tag = image.split(":", 1)[1]
    cue.write_text(cue.read_text().replace(f':{cur_tag}"', f':{new_tag}"'))


def normalize_package_path(p):
    """Reduce a package path (a package dir, a version dir, or a changed file
    path) to its repo-relative package dir: packages/<org>/<name>.

    The repo-relative form keeps its own org (packages/caddybuilds/x); a bare
    form (postgres/..., or library/postgres/...) stays relative to
    packages/library, which is where the official-image packages live.
    """
    parts = [x for x in Path(p).parts if x != "."]
    anchored = "packages" in parts
    if anchored:
        parts = parts[parts.index("packages") + 1 :]
        prefix = "packages/"
    else:
        if parts and parts[0] == "library":
            parts = parts[1:]
        prefix = "packages/library/"
    out = []
    for part in parts:
        if SEMVER_DIR_RE.match(part) or REVISION_DIR_RE.match(part):
            break
        out.append(part)
    if out and re.search(r"\.[a-z0-9]+$", out[-1]):
        out.pop()
    if not out:
        return None
    return prefix + "/".join(out)


def packages_root(root):
    return root / "packages"


def library_package_dirs(root):
    """Yield each package dir (any depth under packages/, holding a
    package.cue), sorted for stable output."""
    pkgs = packages_root(root)
    if not pkgs.is_dir():
        return
    yield from sorted(p.parent for p in pkgs.rglob("package.cue"))


def read_package(pkg_dir):
    """Read a library package (tags, versions, channels) through octoctl."""
    r = subprocess.run(
        ["octoctl", "octo", "chart", "package", str(pkg_dir), "--json"],
        capture_output=True,
        text=True,
    )
    if r.returncode != 0:
        raise RuntimeError(
            (r.stderr.strip() or r.stdout.strip() or "octoctl failed").splitlines()[-1]
        )
    return json.loads(r.stdout)


def find_binding(pkg, image):
    """The (semver, variant key or None) whose entry carries a tag's image."""
    for sem, ver in pkg["versions"].items():
        if ver["image"] == image:
            return sem, None
        for key, binding in ver["variants"].items():
            if binding["image"] == image:
                return sem, key
    return None, None


def carried_by(pkg, sem, target):
    """The variant key (None for the default) already carrying target, or False."""
    ver = pkg["versions"][sem]
    if ver["image"] == target:
        return None
    for key, binding in ver["variants"].items():
        if binding["image"] == target:
            return key
    return False


def import_alias(manifest, sem, rev):
    """The import alias package.cue uses for <semver>/r<rev>."""
    m = re.search(
        rf'(\w+)\s+"([^"]*/{re.escape(sem)}/r{rev}:ver)"', manifest.read_text()
    )
    return m.group(1) if m else None


def rebind_tags(manifest, rebinds):
    """Rewrite tag binding lines in package.cue, preserving alignment.

    rebinds: {tag: new value}, e.g. {"v13-ubi": 'v13.variants."ubi"'}.
    """
    text = manifest.read_text()
    lines = text.splitlines(keepends=True)
    for i, line in enumerate(lines):
        for tag, value in rebinds.items():
            m = re.match(rf'^(\s*"{re.escape(tag)}":\s*)(.+?)(\s*)$', line)
            if m:
                lines[i] = f"{m.group(1)}{value}{m.group(3)}"
                if not lines[i].endswith("\n"):
                    lines[i] += "\n"
    manifest.write_text("".join(lines))


def add_import(manifest, module, pkg_rel, sem, rev, alias):
    """Add an import line for <module>/packages/<pkg_rel>/<sem>/r<rev>:ver."""
    path = f"{module}/packages/{pkg_rel}/{sem}/r{rev}:ver"
    text = manifest.read_text()
    m = re.search(r"^import \(", text, re.M)
    if m:
        insert, at = f'\t{alias} "{path}"\n', m.end()
    else:
        m = re.search(r'^import .*"([^"]+)"\s*$', text, re.M)
        if not m:
            raise RuntimeError(f"no import found in {manifest}")
        insert, at = f'import {alias} "{path}"\n', m.start()
    manifest.write_text(text[:at] + insert + text[at:])


def add_variant(cue, key, image):
    """Add a variant entry to a version.cue's variants block."""
    text = cue.read_text()
    entry = f'\n\t"{key}": #Service & {{image: "{image}"}}'
    if "variants: {" in text:
        at = text.index("variants: {") + len("variants: {")
        cue.write_text(text[:at] + entry + text[at:])
    else:
        cue.write_text(text.rstrip("\n") + "\n\nvariants: {" + entry + "\n}\n")


def run_chart_version(root, ver_dir, new_ver):
    subprocess.run(
        ["octoctl", "octo", "chart", "copy", ver_dir, new_ver],
        cwd=root,
        check=True,
    )


def fix_library_package(root, pkg_dir, pkg, fixes):
    """Apply one package's stale-tag fixes.

    A moved upstream version publishes a new version dir via `octoctl octo
    chart copy` and re-points every binding on the old version; a moved
    image within the same version lands as r<N+1> (version dirs are
    immutable), updating or adding the variant entry and re-pointing the
    tags; when the version already carries the target image, only the
    binding line in package.cue is re-pointed.
    """
    manifest = pkg_dir / "package.cue"
    rel_pkg = pkg_dir.relative_to(root).as_posix()
    # The same package relative to packages/, which is what import paths and
    # `octoctl octo chart copy` take.
    pkg_rel = pkg_dir.relative_to(packages_root(root)).as_posix()
    by_version = {}
    for f in fixes:
        sem, key = find_binding(pkg, f["image"])
        if sem is None:
            raise RuntimeError(
                f"{f['tag']}: no version of {rel_pkg} carries image {f['image']}"
            )
        f["sem"], f["key"] = sem, key
        by_version.setdefault(sem, []).append(f)

    for sem, group in sorted(by_version.items()):
        rev = pkg["versions"][sem]["r"]
        vcore = core_tuple(sem.removeprefix("v"))
        bump = [f for f in group if core_tuple(f["new"]) > vcore]
        same = [f for f in group if core_tuple(f["new"]) == vcore]
        for f in [f for f in group if core_tuple(f["new"]) < vcore]:
            print(
                f"SKIP               {rel_pkg}:{f['tag']:16} newest {f['new']} is older than {sem}"
            )

        if bump:
            new_core = max(core_tuple(f["new"]) for f in group)
            new_sem = "v" + ".".join(map(str, new_core))
            if (pkg_dir / new_sem).exists():
                print(
                    f"SKIP               {rel_pkg}: {new_sem} already exists; re-point by hand"
                )
                continue
            run_chart_version(root, f"{rel_pkg}/{sem}/r{rev}", new_sem)
            new_cue = pkg_dir / new_sem / "r1" / "version.cue"
            for f in bump + same:
                fix(new_cue, f["image"], f["new"])
            if new_core[0] == vcore[0]:
                text = manifest.read_text()
                manifest.write_text(
                    text.replace(f"{sem}/r{rev}:ver", f"{new_sem}/r1:ver")
                )
            else:
                # A major move (only a majorless tag such as `latest` gets
                # one) must not drag the same-major tags with it: give it
                # its own import and re-point only its binding.
                alias = import_alias(manifest, new_sem, 1)
                if alias is None:
                    alias = f"v{new_core[0]}"
                    module = re.search(r"\"(.+)/packages/", manifest.read_text()).group(
                        1
                    )
                    add_import(manifest, module, pkg_rel, new_sem, 1, alias)
                rebinds = {
                    f["tag"]: f"{alias}.#Service"
                    if f["key"] is None
                    else f'{alias}.variants."{f["key"]}"'
                    for f in bump
                }
                rebind_tags(manifest, rebinds)
            continue

        for f in same:
            repo = f["image"].rsplit(":", 1)[0]
            target = f"{repo}:{f['new']}"
            key2 = carried_by(pkg, sem, target)
            if key2 is not False:
                alias = import_alias(manifest, sem, rev)
                value = (
                    f"{alias}.#Service"
                    if key2 is None
                    else f'{alias}.variants."{key2}"'
                )
                rebind_tags(manifest, {f["tag"]: value})
                continue
            new_rev = rev + 1
            if (pkg_dir / sem / f"r{new_rev}").exists():
                print(
                    f"SKIP               {rel_pkg}: {sem}/r{new_rev} already exists; edit it by hand"
                )
                continue
            run_chart_version(root, f"{rel_pkg}/{sem}/r{rev}", f"r{new_rev}")
            new_cue = pkg_dir / sem / f"r{new_rev}" / "version.cue"
            tv = (variant(f["new"]) or "").lstrip("-")
            if f["key"] is None or tv.startswith(f["key"]):
                fix(new_cue, f["image"], f["new"])
            else:
                add_variant(new_cue, tv, target)
                alias = import_alias(manifest, sem, rev)
                rebind_tags(manifest, {f["tag"]: f'{alias}.variants."{tv}"'})
            text = manifest.read_text()
            manifest.write_text(
                text.replace(f"{sem}/r{rev}:ver", f"{sem}/r{new_rev}:ver")
            )


def check_library(root, do_fix, only=None):
    stale = 0
    pkgs = packages_root(root)
    if not pkgs.is_dir():
        return 0
    if not shutil.which("octoctl"):
        print("octoctl not in PATH", file=sys.stderr)
        return 1
    for pkg_dir in library_package_dirs(root):
        label = pkg_dir.relative_to(root).as_posix()
        if only is not None and not any(
            label == p or label.startswith(p + "/") for p in only
        ):
            continue
        try:
            pkg = read_package(pkg_dir)
        except (RuntimeError, json.JSONDecodeError) as e:
            stale += 1
            print(f"FAIL               {label:28} {e}")
            continue
        channels = pkg.get("channels", {})
        tags_cache = {}
        fixes = []
        for tag, binding in sorted(pkg["tags"].items()):
            image = binding["image"]
            cur = image.split(":", 1)[1] if ":" in image else None
            if image not in tags_cache:
                tags_cache[image] = all_tags(image)
            newest = expected_tag(tag, tags_cache[image], channels)
            if cur and newest:
                m = re.match(r"^(?:latest|v\d+)(?:-([a-z0-9.]+))?$", tag)
                want = m.group(1) if m else None
                tv = (variant(cur) or "").lstrip("-")
                fams = channels.get(want, {want}) if want else set()
                ok = core_tuple(cur) == core_tuple(newest) and (
                    want is None or not tv or any(tv.startswith(a) for a in fams)
                )
            else:
                ok = cur == newest
            tag_label = f"{label}:{tag}"
            if ok:
                print(
                    f"OK                 {tag_label:44} image={image} newest={newest}"
                )
                continue
            stale += 1
            if do_fix:
                fixes.append(
                    {
                        "tag": tag,
                        "image": image,
                        "cur": cur,
                        "new": pick_tag(tag, tags_cache[image], channels),
                    }
                )
            else:
                print(
                    f"STALE              {tag_label:44} image={image} newest={newest}"
                )
        if fixes:
            fix_library_package(root, pkg_dir, pkg, fixes)
            try:
                read_package(pkg_dir)
            except (RuntimeError, json.JSONDecodeError) as e:
                stale += 1
                print(
                    f"FAIL               {label:28} fix left the package unreadable: {e}"
                )
            for f in fixes:
                print(
                    f"FIXED->{f['new']:10} {label}:{f['tag']:16} image={f['image']} newest={f['new']}"
                )
    return 1 if stale and not do_fix else 0


def chart_examples(chart_dir):
    """Yield (name, kind, path) for the accepted example layouts, mirroring
    octoctl's render.ChartExamples: examples/<name>/values.yaml and
    examples/<name>/compose.yaml. One level of nesting only; raises ValueError
    on a directory holding both or neither file."""
    ex_dir = chart_dir / "examples"
    if not ex_dir.is_dir():
        return
    for entry in sorted(ex_dir.iterdir()):
        if entry.name.startswith(".") or not entry.is_dir():
            continue
        values, compose = entry / "values.yaml", entry / "compose.yaml"
        if values.is_file() and compose.is_file():
            raise ValueError(f"{entry}: holds both values.yaml and compose.yaml")
        if values.is_file():
            yield entry.name, "values", values
        elif compose.is_file():
            yield entry.name, "deployment", compose
        else:
            raise ValueError(f"{entry}: holds neither values.yaml nor compose.yaml")


def check_apps(root):
    """Every apps/ release dir (apps/.../<semver>/r<N>, any depth): examples
    validate via octoctl against the local chart dir."""
    octoctl = shutil.which("octoctl")
    if not octoctl:
        print("octoctl not in PATH", file=sys.stderr)
        return 1
    failed = 0
    for chart_dir in sorted(release_dirs_under(root)):
        rel = chart_dir.relative_to(root)
        ex_dir = chart_dir / "examples"
        try:
            examples = list(chart_examples(chart_dir)) if ex_dir.is_dir() else []
        except ValueError as e:
            failed += 1
            print(f"FAIL               {rel} ({e})")
            continue
        if not examples:
            if ex_dir.is_dir():
                failed += 1
                print(
                    f"FAIL (no examples found)  {rel} (expected */values.yaml or */compose.yaml)"
                )
            else:
                print(f"SKIP (no examples)  {rel}")
            continue
        app_name = chart_dir.parent.parent.relative_to(root / "apps").as_posix()
        for ex_name, kind, path in examples:
            ex_rel = path.relative_to(root)
            with tempfile.TemporaryDirectory() as td:
                compose = Path(td) / "compose.yaml"
                if kind == "values":
                    values_text = path.read_text()
                    indented = "".join(
                        ("        " + line) if line.strip() else line
                        for line in values_text.splitlines(keepends=True)
                    )
                    compose.write_text(
                        f"name: {ex_name}-example\n\nx-octocompose:\n  charts:\n"
                        f"    - chart: {chart_dir.resolve()}\n      values:\n{indented}"
                    )
                else:
                    text = path.read_text()
                    text = re.sub(
                        rf"github\.com/octocompose/charts/apps/{re.escape(app_name)}(@[\w./-]+)?",
                        str(chart_dir.resolve()),
                        text,
                    )
                    compose.write_text(text)
                r = subprocess.run(
                    [octoctl, "octo", "config", "validate"],
                    cwd=td,
                    capture_output=True,
                    text=True,
                )
            ok = r.returncode == 0
            if not ok:
                failed += 1
            print(f"{'OK' if ok else 'FAIL':5}              {rel} ({ex_rel})")
            if not ok:
                print(
                    r.stderr.strip().splitlines()[-1]
                    if r.stderr.strip()
                    else "validate failed"
                )
    return 1 if failed else 0


def module_path(root):
    """The CUE module path, the prefix every package import path uses."""
    text = (root / "cue.mod" / "module.cue").read_text()
    m = re.search(r'^module:\s*"([^"]+)"', text, re.M)
    return m.group(1) if m else None


# A package renders into a compose service through a throwaway CUE package
# inside the module, so the import path resolves exactly as a consumer's
# would. __EXPR__ is #Service or variants."<key>".
RENDER_SERVICE = """package render

import ver "__IMPORT__:ver"

services: "svc": ver.__EXPR__
"""

RENDER_PORTS = r"""package render

import (
	"strings"

	pt "__MODULE__/lib/ports/r1:ports"
	ver "__IMPORT__:ver"
)

// Each publishable port is bound to its own container port, so the version's
// #Ports schema renders through pt.#Publish and a broken entry fails here.
_bound: {for k, v in ver.__EXPR__.#Ports {
	"\(k)": v & {host: strings.SplitN(k, "/", 2)[0]}
}}

services: "svc": ver.__EXPR__ & (pt.#Publish & {s: _bound}).out
"""


def render_service(root, import_path, expr, with_ports, module):
    """Render one package service (or one of its variants) to compose YAML."""
    tpl = RENDER_PORTS if with_ports else RENDER_SERVICE
    src = (
        tpl.replace("__MODULE__", module)
        .replace("__IMPORT__", import_path)
        .replace("__EXPR__", expr)
    )
    work = Path(tempfile.mkdtemp(dir=root, prefix=".pkg-check-"))
    try:
        (work / "render.cue").write_text(src)
        r = subprocess.run(
            ["cue", "export", "--out", "yaml", str(work)],
            capture_output=True,
            text=True,
        )
        if r.returncode != 0:
            detail = r.stderr.strip().splitlines() or ["cue export failed"]
            raise RuntimeError(detail[-1])
        return r.stdout
    finally:
        shutil.rmtree(work, ignore_errors=True)


def validate_compose(octoctl, body):
    """Validate a rendered service through octoctl's compose validator."""
    with tempfile.TemporaryDirectory() as td:
        (Path(td) / "compose.yaml").write_text("name: pkg-check\n" + body)
        return subprocess.run(
            [octoctl, "octo", "config", "validate"],
            cwd=td,
            capture_output=True,
            text=True,
        )


def check_packages(root, only=None):
    """Every package version dir, and every variant it declares, renders to a
    compose service that passes `octoctl octo config validate`.

    This is the catalog's exercise: a package nothing imports still gets its
    #Service evaluated and spec-checked, so a broken image, healthcheck or
    port entry cannot sit unnoticed until someone consumes it.
    """
    for tool in ("octoctl", "cue"):
        if not shutil.which(tool):
            print(f"{tool} not in PATH", file=sys.stderr)
            return 1
    module = module_path(root)
    if not module:
        print("no module path in cue.mod/module.cue", file=sys.stderr)
        return 1
    octoctl = shutil.which("octoctl")
    failed = 0
    for pkg_dir in library_package_dirs(root):
        label = pkg_dir.relative_to(root).as_posix()
        if only is not None and not any(
            label == p or label.startswith(p + "/") for p in only
        ):
            continue
        pkg_rel = pkg_dir.relative_to(packages_root(root)).as_posix()
        try:
            pkg = read_package(pkg_dir)
        except (RuntimeError, json.JSONDecodeError) as e:
            failed += 1
            print(f"FAIL               {label:48} {e}")
            continue
        for sem, meta in sorted(pkg.get("versions", {}).items()):
            rev = meta.get("r", 1)
            version_cue = pkg_dir / sem / f"r{rev}" / "version.cue"
            with_ports = "#Ports:" in version_cue.read_text()
            targets = [(None, "#Service")]
            targets += [
                (k, f'variants."{k}"') for k in sorted(meta.get("variants") or {})
            ]
            for key, expr in targets:
                name = f"{label}:{sem}/r{rev}" + (f"/{key}" if key else "")
                import_path = f"{module}/packages/{pkg_rel}/{sem}/r{rev}"
                try:
                    body = render_service(root, import_path, expr, with_ports, module)
                    r = validate_compose(octoctl, body)
                except RuntimeError as e:
                    failed += 1
                    print(f"FAIL               {name:48} {e}")
                    continue
                ok = r.returncode == 0
                if not ok:
                    failed += 1
                print(f"{'OK' if ok else 'FAIL':5}              {name}")
                if not ok:
                    print(
                        r.stderr.strip().splitlines()[-1]
                        if r.stderr.strip()
                        else "validate failed"
                    )
    return 1 if failed else 0


def release_dirs(app_dir):
    rels = []
    for sem_dir in sorted(p for p in app_dir.iterdir() if p.is_dir()):
        for r_dir in sorted(p for p in sem_dir.iterdir() if p.is_dir()):
            if re.fullmatch(r"r\d+", r_dir.name):
                rels.append((sem_dir.name, int(r_dir.name[1:]), r_dir))
    return rels


def image_ref(chart_dir):
    """Image repository (tag stripped) from services.cue, falling back to the
    `values.image` default in config.cue for charts using `image: values.image`."""
    for name in ("services.cue", "config.cue"):
        f = chart_dir / name
        if not f.exists():
            continue
        m = re.search(r'\bimage:\s*\*?"([^"]+)"', f.read_text())
        if m:
            raw = m.group(1)
            colon, slash = raw.rfind(":"), raw.rfind("/")
            return raw[:colon] if colon > slash else raw
    return None


def scaffold_release(root, src_dir, src_cur, new_tag):
    """Scaffold new_tag as a release dir copied from src_dir via octoctl.

    octoctl requires a full major.minor.patch semver, so short upstream tags
    like "2.20" pad to "2.20.0"; the padded string keeps the copied cue files
    consistent with what octoctl writes into chart.cue/services.cue. Returns
    (new_sem, new_dir, padded_version).
    """
    parts = new_tag.split(".")
    padded = ".".join(parts + ["0"] * (3 - len(parts)))
    new_sem = "v" + padded
    run_chart_version(root, str(src_dir.relative_to(root)), new_sem)
    new_dir = src_dir.parent.parent / new_sem / "r1"
    for cue in sorted(new_dir.glob("*.cue")):
        txt = cue.read_text()
        if src_cur in txt:
            cue.write_text(txt.replace(src_cur, padded))
    return new_sem, new_dir, padded


def check_upstream(root, do_fix):
    """apps/<...name>: every local major against its newest same-major stable
    upstream tag, plus release dirs for upstream majors above the newest local
    one. The app directory is any depth below apps/ (apps/vendor/demo counts as
    one app).

    Each local major is checked through its newest release dir; older dirs of
    the same major are history. Upstream majors are read from the newest local
    dir's image repo; only majors above the newest local one are added, older
    upstream majors are ignored. --fix bumps stale majors and scaffolds the
    missing ones with `octoctl octo chart copy` (copied from the current
    newest dir, chaining across several new majors), then rewrites the old
    version string in the remaining CUE files (e.g. config.cue defaults).
    New majors copy the previous major's config forward - review them for
    upgrade hooks.
    """
    stale = 0
    app_dirs = sorted({r.parent.parent for r in release_dirs_under(root)})
    for app_dir in app_dirs:
        rels = release_dirs(app_dir)
        if not rels:
            continue
        label = f"apps/{app_dir.relative_to(root / 'apps').as_posix()}"

        # Newest release dir per local major.
        by_major = {}
        for sem, rev, r_dir in rels:
            core = core_tuple(sem.removeprefix("v"))
            if core is None:
                continue
            prev = by_major.get(core[0])
            if prev is None or (core, rev) > (prev[0], prev[1]):
                by_major[core[0]] = (core, rev, sem, r_dir)
        if not by_major:
            continue
        top_major = max(by_major)
        tags_cache = {}

        def pure_tags(r_dir):
            """(image ref, stable variant-less upstream tags) of a release dir."""
            ref = image_ref(r_dir)
            if not ref:
                return None, None
            if ref not in tags_cache:
                tags_cache[ref] = [
                    t.removeprefix("v")
                    for t in all_tags(ref)
                    if core_tuple(t.removeprefix("v"))
                    and not variant(t.removeprefix("v"))
                ]
            return ref, tags_cache[ref]

        def app_version(r_dir):
            m = re.search(r'appVersion:\s*"([^"]+)"', (r_dir / "chart.cue").read_text())
            return m.group(1).lstrip("v") if m else None

        head = None  # (sem, dir, cur) of the newest local major, updated on bumps
        for major in sorted(by_major):
            core, rev, sem, r_dir = by_major[major]
            cur = app_version(r_dir)
            if major == top_major and cur is not None:
                head = (sem, r_dir, cur)
            ref, pure = pure_tags(r_dir)
            if cur is None or pure is None:
                print(f"SKIP               {label:28} no appVersion/image in {sem}")
                continue
            same = [t for t in pure if core_tuple(t)[0] == major]
            newest = max(same, key=core_tuple) if same else None
            if newest and core_tuple(newest) > core_tuple(cur):
                stale += 1
                if do_fix:
                    new_sem, new_dir, padded = scaffold_release(
                        root, r_dir, cur, newest
                    )
                    print(f"FIXED->{new_sem:10} {label:28} {sem} -> {new_sem}")
                    if major == top_major:
                        head = (new_sem, new_dir, padded)
                else:
                    print(f"STALE              {label:28} {sem} -> v{newest}")
            else:
                print(
                    f"OK                 {label:28} {sem} is newest v{major} upstream"
                )

        # Upstream majors above the newest local one get their own release dir,
        # chained from the current head.
        if head is None:
            continue
        head_sem, head_dir, head_cur = head
        _, pure = pure_tags(head_dir)
        if not pure:
            continue
        for major in sorted({core_tuple(t)[0] for t in pure}):
            if major <= top_major:
                continue
            newest = max((t for t in pure if core_tuple(t)[0] == major), key=core_tuple)
            stale += 1
            if do_fix:
                new_sem, new_dir, padded = scaffold_release(
                    root, head_dir, head_cur, newest
                )
                print(
                    f"FIXED->{new_sem:10} {label:28} {head_sem} -> {new_sem} (new major)"
                )
                head_sem, head_dir, head_cur = new_sem, new_dir, padded
            else:
                print(
                    f"NEW-MAJOR          {label:28} upstream v{newest} has no local dir"
                )
    return 1 if stale and not do_fix else 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument(
        "--charts-root", default=str(Path(__file__).resolve().parent.parent)
    )
    sub = ap.add_subparsers(dest="cmd")
    lib = sub.add_parser(
        "library", help="check library package tags against upstream tags"
    )
    lib.add_argument(
        "--fix",
        action="store_true",
        help="publish new version dirs and re-point the stale bindings",
    )
    lib.add_argument(
        "paths",
        nargs="*",
        help="only check these packages (e.g. packages/library/postgres or a changed file path)",
    )
    sub.add_parser("apps", help="validate every app chart and its examples")
    pkgs = sub.add_parser(
        "packages",
        help="render every package version and variant as a compose service and validate it",
    )
    pkgs.add_argument(
        "paths",
        nargs="*",
        help="only check these packages (e.g. packages/library/redis or a changed file path)",
    )
    up = sub.add_parser(
        "upstream",
        help="check every local app major against its newest same-major upstream tag; report newer upstream majors",
    )
    up.add_argument(
        "--fix",
        action="store_true",
        help="bump stale majors and scaffold newer upstream majors via `octoctl octo chart copy`",
    )
    args = ap.parse_args()
    root = Path(args.charts_root)
    cmds = [args.cmd] if args.cmd else ["apps", "packages", "library", "upstream"]
    rc = 0
    for cmd in cmds:
        if cmd == "apps":
            rc |= check_apps(root)
        elif cmd == "upstream":
            rc |= check_upstream(root, getattr(args, "fix", False))
        elif cmd == "packages":
            rc |= check_packages(
                root,
                {
                    p
                    for p in (
                        normalize_package_path(x) for x in getattr(args, "paths", [])
                    )
                    if p
                }
                or None,
            )
        else:
            only = {
                p
                for p in (normalize_package_path(x) for x in getattr(args, "paths", []))
                if p
            }
            rc |= check_library(root, getattr(args, "fix", False), only or None)
    return rc


if __name__ == "__main__":
    sys.exit(main())

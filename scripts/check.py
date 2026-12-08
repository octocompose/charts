#!/usr/bin/env python3
"""Chart freshness and validity checks.

Subcommands:
  check.py library [--fix]   library tracks vs newest upstream registry tags
                             (--fix bumps them, dependabot-style)
  check.py apps              every apps/<name>/<ver>/rN compiles and its
                             examples (*/values.yaml, */compose.yaml)
                             pass `octoctl octo config validate`
  check.py upstream [--fix]  apps vs newest same-major upstream release tags
                             (--fix scaffolds new releases via
                             `octoctl octo chart version`)

The local pull-through cache does not implement GET /v2/<name>/tags/list, so
tags are listed from the upstream registries directly via their HTTP APIs.
Stdlib only; apps validation shells out to `octoctl` (must be in PATH).
"""

import argparse
import json
import re
import shutil
import subprocess
import sys
import tempfile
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
                revs = sorted(p for p in child.iterdir() if p.is_dir() and REVISION_DIR_RE.match(p.name))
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
    req = urllib.request.Request(url, headers=headers or {})
    with urllib.request.urlopen(req, timeout=30) as r:
        return r.read(), dict(r.headers)


def docker_hub_tags(image):
    token = json.loads(
        fetch(f"https://auth.docker.io/token?service=registry.docker.io&scope=repository:{image}:pull")[0]
    )["token"]
    tags, url = [], f"https://registry-1.docker.io/v2/{image}/tags/list"
    headers = {"Authorization": f"Bearer {token}"}
    while url:
        body, hdrs = fetch(url, headers)
        tags += json.loads(body)["tags"]
        url = None
        m = re.search(r'<([^>]+)>;\s*rel="next"', hdrs.get("Link", ""))
        if m:
            url = "https://registry-1.docker.io" + m.group(1)
    return tags


def ghcr_tags(image):
    token = json.loads(
        fetch(f"https://ghcr.io/token?service=ghcr.io&scope=repository:{image}:pull")[0]
    )["token"]
    tags, url = [], f"https://ghcr.io/v2/{image}/tags/list"
    headers = {"Authorization": f"Bearer {token}"}
    while url:
        body, hdrs = fetch(url, headers)
        tags += json.loads(body)["tags"]
        url = None
        m = re.search(r'<([^>]+)>;\s*rel="next"', hdrs.get("Link", ""))
        if m:
            url = "https://ghcr.io" + m.group(1)
    return tags


def quay_tags(image):
    tags, page = [], 1
    while True:
        body, _ = fetch(
            f"https://quay.io/api/v1/repository/{image}/tag/?limit=100&page={page}&onlyActiveTags=true"
        )
        data = json.loads(body)
        tags += [t["name"] for t in data.get("tags", [])]
        if len(data.get("tags", [])) < 100:
            break
        page += 1
    return tags


def all_tags(image_ref):
    ref = image_ref.split(":", 1)[0]
    if ref.startswith("ghcr.io/"):
        return ghcr_tags(ref[len("ghcr.io/"):])
    if ref.startswith("quay.io/"):
        return quay_tags(ref[len("quay.io/"):])
    ref = ref.removeprefix("docker.io/")
    if "/" not in ref:
        ref = "library/" + ref
    return docker_hub_tags(ref)


def expected_tag(track, tags, aliases):
    """Newest stable tag a library track should point at."""
    m = re.match(r"^v(\d+)(?:-([a-z0-9.]+))?$", track)
    want_variant = m.group(2) if m else None
    want_major = int(m.group(1)) if m else None
    if track.startswith("latest"):
        want_major = None
        want_variant = track[len("latest"):].lstrip("-") or None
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
    cands = [t for t in tags if core_tuple(t) == core and not PRERELEASE_RE.search(variant(t) or "")]
    if want:
        fams = aliases.get(want, {want})
        cands = [t for t in cands if not variant(t) or (variant(t) or "").lstrip("-").startswith(tuple(fams))]
    else:
        cands = [t for t in cands if not variant(t)]
    return max(cands, key=lambda t: len(variant(t) or "")) if cands else newest


def current_image(pkg_file):
    m = re.search(r'image:\s*\*"([^"]+)"', pkg_file.read_text())
    return m.group(1) if m else None


def fix(cue, image, new_tag):
    cur_tag = image.split(":", 1)[1]
    cue.write_text(cue.read_text().replace(f":{cur_tag}\"", f":{new_tag}\""))


def normalize_track_path(p):
    """Accept library/<pkg>/.../<track>[/<file>] or <pkg>/.../<track>[/<file>]."""
    parts = [x for x in Path(p).parts if x not in ("library", ".")]
    if parts:
        return "library/" + "/".join(parts)
    return None


def check_library(root, do_fix, only=None):
    stale = 0
    lib = root / "library"
    if not lib.is_dir():
        return 0
    # A track is any directory under library/ holding a *.cue file; the package
    # (and its config.json) is the directory next to the tracks.
    track_dirs = sorted(d for d in lib.rglob("*") if d.is_dir() and any(d.glob("*.cue")))
    for track_dir in track_dirs:
        track = track_dir.name
        label = f"library/{track_dir.relative_to(lib)}"
        if only is not None and not any(label == p or label.startswith(p + "/") for p in only):
            continue
        pkg_dir = track_dir.parent
        cfg_file = pkg_dir / "config.json"
        aliases = json.loads(cfg_file.read_text()).get("aliases", {}) if cfg_file.exists() else {}
        tags_cache = {}
        cue = next(iter(sorted(track_dir.glob("*.cue"))))
        image = current_image(cue)
        tag = image.split(":", 1)[1] if image and ":" in image else None
        if image not in tags_cache:
            tags_cache[image] = all_tags(image)
        newest = expected_tag(track, tags_cache[image], aliases)
        if tag and newest:
            m = re.match(r"^(?:latest|v\d+)(?:-([a-z0-9.]+))?$", track)
            want = m.group(1) if m else None
            tv = (variant(tag) or "").lstrip("-")
            fams = aliases.get(want, {want}) if want else set()
            ok = core_tuple(tag) == core_tuple(newest) and (
                want is None or not tv or any(tv.startswith(a) for a in fams)
            )
        else:
            ok = tag == newest
        if ok:
            print(f"OK                 {label:28} image={image} newest={newest}")
            continue
        stale += 1
        if do_fix:
            new_tag = pick_tag(track, tags_cache[image], aliases)
            fix(cue, image, new_tag)
            print(f"FIXED->{new_tag:10} {label:28} image={image} newest={newest}")
        else:
            print(f"STALE              {label:28} image={image} newest={newest}")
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
                print(f"FAIL (no examples found)  {rel} (expected */values.yaml or */compose.yaml)")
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
                    cwd=td, capture_output=True, text=True,
                )
            ok = r.returncode == 0
            if not ok:
                failed += 1
            print(f"{'OK' if ok else 'FAIL':5}              {rel} ({ex_rel})")
            if not ok:
                print(r.stderr.strip().splitlines()[-1] if r.stderr.strip() else "validate failed")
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


def check_upstream(root, do_fix):
    """apps/<...name>: newest local release vs newest same-major stable upstream tag.
    The app directory is any depth below apps/ (apps/vendor/demo counts as one app).

    --fix scaffolds the new release with `octoctl octo chart version` (which
    rewrites the old version string in chart.cue/services.cue) and then rewrites
    the old version string in the remaining CUE files (e.g. config.cue defaults).
    Newer upstream majors are only reported, not bumped: they may need upgrade
    hooks and are a human decision.
    """
    stale = 0
    app_dirs = sorted({r.parent.parent for r in release_dirs_under(root)})
    for app_dir in app_dirs:
        rels = release_dirs(app_dir)
        if not rels:
            continue
        label = f"apps/{app_dir.relative_to(root / 'apps').as_posix()}"
        cur_sem, _, cur_dir = max(rels, key=lambda r: (core_tuple(r[0].removeprefix("v")) or (0, 0, 0), r[1]))
        m = re.search(r'appVersion:\s*"([^"]+)"', (cur_dir / "chart.cue").read_text())
        ref = image_ref(cur_dir)
        cur_core = core_tuple(m.group(1).lstrip("v")) if m else None
        if not ref or cur_core is None:
            print(f"SKIP               {label:28} no appVersion/image in {cur_sem}")
            continue
        cur = m.group(1).lstrip("v")
        tags = all_tags(ref)
        pure = [t.removeprefix("v") for t in tags if core_tuple(t.removeprefix("v")) and not variant(t.removeprefix("v"))]
        same = [t for t in pure if core_tuple(t)[0] == cur_core[0]]
        newer_major = [t for t in pure if core_tuple(t)[0] > cur_core[0]]
        newest = max(same, key=core_tuple) if same else None
        note = f"  (newer major upstream: v{max(newer_major, key=core_tuple)})" if newer_major else ""
        if newest and core_tuple(newest) > cur_core:
            stale += 1
            if do_fix:
                new_sem = "v" + newest
                subprocess.run(
                    ["octoctl", "octo", "chart", "version", str(cur_dir.relative_to(root)), new_sem],
                    cwd=root, check=True,
                )
                new_dir = cur_dir.parent.parent / new_sem / "r1"
                for cue in sorted(new_dir.glob("*.cue")):
                    txt = cue.read_text()
                    if cur in txt:
                        cue.write_text(txt.replace(cur, newest))
                print(f"FIXED->{new_sem:10} {label:28} {cur_sem} -> {new_sem}{note}")
            else:
                print(f"STALE              {label:28} {cur_sem} -> v{newest}{note}")
        else:
            print(f"OK                 {label:28} {cur_sem} is newest v{cur_core[0]} upstream{note}")
    return 1 if stale and not do_fix else 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--charts-root", default=str(Path(__file__).resolve().parent.parent))
    sub = ap.add_subparsers(dest="cmd")
    lib = sub.add_parser("library", help="check library tracks against upstream tags")
    lib.add_argument("--fix", action="store_true", help="bump stale tracks to the newest tag")
    lib.add_argument("paths", nargs="*",
                     help="only check these tracks (e.g. library/postgres/v18-alpine or a changed file path)")
    sub.add_parser("apps", help="validate every app chart and its examples")
    up = sub.add_parser("upstream", help="check apps against newest same-major upstream release tags")
    up.add_argument("--fix", action="store_true", help="scaffold new releases via `octoctl octo chart version`")
    args = ap.parse_args()
    root = Path(args.charts_root)
    cmds = [args.cmd] if args.cmd else ["apps", "library", "upstream"]
    rc = 0
    for cmd in cmds:
        if cmd == "apps":
            rc |= check_apps(root)
        elif cmd == "upstream":
            rc |= check_upstream(root, getattr(args, "fix", False))
        else:
            only = {p for p in (normalize_track_path(x) for x in getattr(args, "paths", [])) if p}
            rc |= check_library(root, getattr(args, "fix", False), only or None)
    return rc


if __name__ == "__main__":
    sys.exit(main())

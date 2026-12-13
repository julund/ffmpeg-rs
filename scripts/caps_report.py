#!/usr/bin/env python3
"""Render what each platform's build has into one self-contained HTML page.

Reads the caps.json that every free build writes with `ffmpeg-rs --caps`,
one per platform, and reports what they hold and where they differ. The
answer comes from ffmpeg's own registry in each build, so the page can't
claim what a build wasn't built with.

    caps_report.py ARTIFACTS_DIR [--version VERSION] > index.html

ARTIFACTS_DIR holds one directory per platform, named free-<os>-<arch>, each
with a caps.json in it, as `gh run download` leaves them.
"""

import argparse
import html
import json
import pathlib
import sys

KINDS = ("decoders", "encoders", "demuxers", "muxers", "system")

CSS = """
:root {
  color-scheme: light dark;
  --bg: #fcfcfd; --fg: #16181d; --muted: #5c6370;
  --line: #e3e5ea; --card: #ffffff; --accent: #2f6f4f; --absent: #b23c3c;
}
@media (prefers-color-scheme: dark) {
  :root {
    --bg: #15171b; --fg: #e8eaee; --muted: #9aa1ad;
    --line: #2a2d34; --card: #1c1f24; --accent: #6fbf95; --absent: #e08585;
  }
}
* { box-sizing: border-box; }
body {
  margin: 0; padding: 2.5rem 1.5rem 4rem; background: var(--bg); color: var(--fg);
  font: 15px/1.6 ui-sans-serif, system-ui, -apple-system, "Segoe UI", sans-serif;
}
main { max-width: 68rem; margin: 0 auto; }
h1 { font-size: 1.6rem; margin: 0 0 .25rem; letter-spacing: -.01em; }
h2 { font-size: 1.1rem; margin: 2.5rem 0 .75rem; letter-spacing: -.01em; }
.sub { color: var(--muted); margin: 0 0 2rem; }
table { border-collapse: collapse; width: 100%; font-size: .9rem; }
caption { text-align: left; color: var(--muted); padding-bottom: .5rem; font-size: .85rem; }
th, td { text-align: left; padding: .4rem .6rem; border-bottom: 1px solid var(--line); }
th { font-weight: 600; white-space: nowrap; }
tbody tr:hover { background: color-mix(in srgb, var(--fg) 4%, transparent); }
td.n { text-align: right; font-variant-numeric: tabular-nums; }
.name { font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace; }
.yes { color: var(--accent); font-weight: 600; }
.no { color: var(--absent); }
.card {
  background: var(--card); border: 1px solid var(--line);
  border-radius: 10px; padding: 1rem 1.25rem; margin-bottom: 1rem;
}
.note { color: var(--muted); font-size: .9rem; }
details { margin: .5rem 0; }
summary { cursor: pointer; font-weight: 600; padding: .3rem 0; }
.cols { columns: 16rem auto; column-gap: 1.5rem; }
.cols span { display: block; break-inside: avoid; font-size: .85rem; }
"""


def load(root: pathlib.Path) -> dict[str, dict]:
    """caps.json per platform, keyed by <os>-<arch>."""
    builds: dict[str, dict] = {}
    for path in sorted(root.glob("free-*/caps.json")):
        platform = path.parent.name.removeprefix("free-")
        try:
            builds[platform] = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as error:
            print(f"{path}: {error}", file=sys.stderr)
            raise SystemExit(1)
    return builds


def esc(text: object) -> str:
    return html.escape(str(text))


def summary_table(builds: dict[str, dict]) -> str:
    head = "".join(f"<th class=n>{k}</th>" for k in KINDS)
    rows = []
    for platform, caps in builds.items():
        cells = "".join(f"<td class=n>{len(caps.get(k) or [])}</td>" for k in KINDS)
        rows.append(f"<tr><th class=name>{esc(platform)}</th>{cells}</tr>")
    return (
        "<table><caption>How many of each, per platform</caption>"
        f"<thead><tr><th>platform</th>{head}</tr></thead>"
        f"<tbody>{''.join(rows)}</tbody></table>"
    )


def differences(builds: dict[str, dict]) -> str:
    """Only what isn't the same everywhere — the interesting part."""
    platforms = list(builds)
    out = []
    for kind in KINDS:
        sets = {p: set(builds[p].get(kind) or []) for p in platforms}
        everywhere = set.intersection(*sets.values()) if sets else set()
        anywhere = set.union(*sets.values()) if sets else set()
        odd = sorted(anywhere - everywhere)
        if not odd:
            out.append(
                f"<div class=card><strong>{kind}</strong>"
                f"<p class=note>The same {len(everywhere)} on every platform.</p></div>"
            )
            continue
        head = "".join(f"<th>{esc(p)}</th>" for p in platforms)
        rows = []
        for name in odd:
            cells = "".join(
                f"<td class={'yes' if name in sets[p] else 'no'}>"
                f"{'yes' if name in sets[p] else 'no'}</td>"
                for p in platforms
            )
            rows.append(f"<tr><td class=name>{esc(name)}</td>{cells}</tr>")
        out.append(
            f"<div class=card><strong>{kind}</strong>"
            f"<p class=note>{len(everywhere)} on every platform; "
            f"{len(odd)} not everywhere:</p>"
            f"<table><thead><tr><th>name</th>{head}</tr></thead>"
            f"<tbody>{''.join(rows)}</tbody></table></div>"
        )
    return "".join(out)


def full_lists(builds: dict[str, dict]) -> str:
    out = []
    for platform, caps in builds.items():
        inner = []
        for kind in KINDS:
            names = caps.get(kind) or []
            spans = "".join(f"<span class=name>{esc(n)}</span>" for n in names)
            inner.append(
                f"<p class=note>{kind} ({len(names)})</p><div class=cols>{spans}</div>"
            )
        out.append(
            f"<details><summary>{esc(platform)}</summary>{''.join(inner)}</details>"
        )
    return "".join(out)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("artifacts", type=pathlib.Path)
    parser.add_argument("--version", default="")
    args = parser.parse_args()

    builds = load(args.artifacts)
    if not builds:
        print(f"no free-*/caps.json under {args.artifacts}", file=sys.stderr)
        return 1

    title = "ffmpeg-rs capabilities"
    if args.version:
        title += f" {args.version}"
    print(
        "<!DOCTYPE html>\n"
        '<html lang="en"><head><meta charset="utf-8">'
        '<meta name="viewport" content="width=device-width, initial-scale=1">'
        f"<title>{esc(title)}</title><style>{CSS}</style></head><body><main>"
        f"<h1>{esc(title)}</h1>"
        "<p class=sub>What the released (free) build of each platform has, read "
        "from ffmpeg's own registry in the build itself. No codec still under "
        "patent is in a release, so none is listed here.</p>"
        f"{summary_table(builds)}"
        "<h2>Where the platforms differ</h2>"
        f"{differences(builds)}"
        "<h2>Everything, per platform</h2>"
        f"{full_lists(builds)}"
        "</main></body></html>"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

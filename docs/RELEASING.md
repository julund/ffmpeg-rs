# Releasing

The version, the branch, the tag, and what a release gives out. What's
changed about the build itself, and how to move it to a new ffmpeg, is
[UPGRADING.md](UPGRADING.md).

## The version

```text
FFMPEG_MAJOR.FFMPEG_MINOR.PORT_REVISION
```

The first two parts are the ffmpeg `build.sh` pins (`FFMPEG_VERSION`); the
third counts this program's own releases on it. So with ffmpeg 9.0.x pinned:

- `9.0.0` is the first release on that ffmpeg;
- `9.0.1` is the next release of this program on it, whatever changed — the
  program, a library, ffmpeg's own patch release, or the packaging;
- `9.1.0` is the first release after the pin moves to ffmpeg 9.1.

ffmpeg's patch (the `.2` of 9.0.2) isn't in the version: a move from 9.0.2 to
9.0.3 is another revision on the same 9.0, and `--version` says which ffmpeg
a build actually has.

The version is in `Cargo.toml`, and `Cargo.lock` with it (`cargo update -w`).
CI refuses a tag whose version doesn't begin with the ffmpeg `build.sh` pins.

Versions before 9.0.0 were 0.x, from before the version followed ffmpeg's.

## The branch

`dev` is the integration branch: work is committed there, and every push to
it is built and tested by CI, with the free group and with every group.

`main` is release-ready. It is fast-forwarded from a green `dev` and triggers
nothing of its own; it marks the commit a tag may release.

A tag builds nothing itself — it releases `dev`'s run of the same commit, so
a release is the program that passed and a commit is built once. `dev` is
pushed first, and a commit whose run failed is never released.

One consequence worth stating: **a commit that only ever existed on `main`
has no `dev` run and cannot be released.** A release-only correction goes
through `dev` like anything else, and is then fast-forwarded into `main`.

## Cutting it

1. Choose the version by the scheme above.
2. Set it in `Cargo.toml` and `Cargo.lock`.
3. Turn `CHANGELOG.md`'s `## [Unreleased]` into `## [<version>] - <date>`,
   and leave a fresh empty `## [Unreleased]` above it.
4. `./build.sh --test`, and `./build.sh --with=h264,hevc,vc1,aac-encoder
   --test` where anything of the build changed.
5. Commit on `dev` and push it. Wait for its run to pass: that run is what
   the release is made from.
6. `git switch main && git merge --ff-only dev`, so the commit is the one
   `dev` built.
7. `git tag -a v<version> -m "ffmpeg-rs <version>"` on that commit, and push
   `main` and the tag.

A release that went wrong isn't re-tagged: fix it on `dev` and release the
next revision.

## What a release publishes

The free build alone — no codec still under patent is given out — one archive
per platform, named

```text
ffmpeg-rs-<version>-<os>-<arch>.<ext>
```

with `ext` `zip` on Windows and `tar.gz` elsewhere, for these platforms:

```text
linux-x86_64  linux-aarch64  macos-aarch64  windows-x86_64  windows-aarch64
```

Each archive holds three files at its root: the program (`ffmpeg-rs`, `.exe`
on Windows), `NOTICES.txt` with the licences of everything built into it, and
`LICENSE`.

There is no `macos-x86_64`: Apple sold its last Intel Mac in 2023 and macOS
27 dropped the architecture, Homebrew no longer builds bottles for it, and
GitHub retires its Intel macOS runners in 2027. `build.sh` still builds on
an Intel Mac — it builds for the machine it runs on — but no such machine is
built on or released from here.

A Linux build runs on the glibc it was linked against and later ones only,
so Linux is built on the oldest Ubuntu GitHub runs, and CI fails a build that
asks for a glibc past `GLIBC_FLOOR` in `ci.yml`, 2.35 (Ubuntu 22.04, Debian
12). When GitHub retires that runner, the floor moves with the next one and
is said in the changelog.

Beside the archives is `ffmpeg-rs-<version>-SHA256SUMS.txt`, the sha256 of
each, so a download can be checked before it's unpacked.

The release description contains only a `Full Changelog` comparison link from
the previous published tag to this one.

Releases are immutable, so a program that runs ffmpeg-rs pins the version
alone; every asset name follows from it.

A tag with a suffix, as `v9.0.0-rc.1`, is published as a pre-release.

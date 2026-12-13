---
name: upgrade
description: Move ffmpeg-rs to a new ffmpeg, libvpx or Opus — change the pins and their sums, build both groups, check what the build says it has, and record it. Use when asked to upgrade, update or bump ffmpeg or a library the build links.
---

# Upgrading what the build links

[docs/UPGRADING.md](../../../docs/UPGRADING.md) is the procedure; this is its
order. Read it, and `build.sh`'s own comments, before the first command.

## 1. Change the pins

In `build.sh`, the version and the sha256 of the source together, checked
against the publisher's own sum. One library at a time, so a failure says
which.

## 2. Build both groups

```sh
./build.sh --test
./build.sh --with=h264,hevc,vc1,aac-encoder --test
```

Neither may rot while the other is the one used. A `configure` failure
naming an unknown option means `codecs.conf` holds a component the new
release renamed or dropped: find what it became, and move the line.

## 3. Read what the build says it has

```sh
./ffmpeg-rs --version      # the ffmpeg built in, and its configure line
./ffmpeg-rs caps           # what it decodes, encodes, reads and writes
```

Compare `caps` with the build before it. A component that quietly left is a
regression, not an upgrade.

Check `NOTICES.txt`, beside the program `build.sh` printed, names every
source at its new version.

## 4. Record it

- A `CHANGELOG.md` entry under `## [Unreleased]`: which source moved to
  which version, and anything a caller would notice.
- Where ffmpeg's major or minor moved, this program's version moves with it;
  [docs/RELEASING.md](../../../docs/RELEASING.md) says how, and the release
  itself is the `release` skill's.

Commit on `main`, with how it was checked in the body.

---
name: release
description: Cut a release of ffmpeg-rs — choose the version from the ffmpeg the build pins, close the changelog, push dev, fast-forward main, and tag it so CI publishes the archives. Use when asked to release, cut, ship or tag a version.
---

# Releasing ffmpeg-rs

[docs/RELEASING.md](../../../docs/RELEASING.md) holds the rules: the version
scheme, the branches, and what a release publishes. This is the order.

Do the steps in order. Stop and say so where one fails; never leave a
half-made release commit or tag behind, and never move a published tag.

## 1. Choose the version

`FFMPEG_MAJOR.FFMPEG_MINOR.PORT_REVISION`, the first two parts from the
ffmpeg `build.sh` pins (`FFMPEG_VERSION`). The first release on that ffmpeg
is `.0`; a further one is the next revision; a new ffmpeg major or minor
resets the revision to `0`.

## 2. Prepare it on `dev`

- Set the version in `Cargo.toml`, then `cargo update -w` for `Cargo.lock`.
- Turn `CHANGELOG.md`'s `## [Unreleased]` into `## [<version>] - <date>`,
  and leave a fresh empty `## [Unreleased]` above it.
- `./build.sh --test`, and `./build.sh
  --with=h264,hevc,vc1,aac-encoder --test` where anything of the build
  changed.
- Commit and push `dev`. Wait for its run to pass — the tag releases that
  run's build and will fail without it.

## 3. Tag it

```sh
git switch main && git merge --ff-only dev
git status --short                    # clean
git tag -a v<version> -m "ffmpeg-rs <version>"
git push origin main v<version>
```

The tag's job takes `dev`'s build of the same commit, packs one archive per
platform with the notices and the licence in it, writes the sums, and
publishes them; it builds nothing itself. CI refuses a tag whose name and
crate version differ, whose version doesn't begin with the ffmpeg the build
pins, or which has no passing `dev` run to release.

## 4. After it

Check the release holds what `docs/RELEASING.md` describes: an archive per
platform, the sums beside them, and the free build alone — no codec under
patent is ever given out. Its description is only the `Full Changelog` link
from the previous published tag to this one.

Check the capabilities report too: the tag deploys what each platform's
build has to GitHub Pages.

A release that went wrong isn't re-tagged: fix it on `dev` and release the
next revision. Switch back to `dev` when you're done.

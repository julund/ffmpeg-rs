# Project guide for AI assistants

`ffmpeg-rs` is a small program over a trimmed, LGPL-only ffmpeg, built to be
started as a process of its own: what the build decodes and makes, a frame of
a video, and a video remuxed or transcoded for a webview to play or into a
file to keep. [README.md](README.md) says what it does and how it's built.

## Read first, for the work at hand

- What a build contains and what may go into it:
  [codecs.conf](codecs.conf)'s own comments, then `build.sh`.
- A new ffmpeg, libvpx or Opus: [docs/UPGRADING.md](docs/UPGRADING.md).
- The version, the branch, the tag, and the release's assets:
  [docs/RELEASING.md](docs/RELEASING.md).
- What `serve` takes and gives: [protocol.json](protocol.json), which
  `src/protocol.rs` holds and `ffmpeg-rs --protocol` prints.

## Skills

Each is a short procedure in `.claude/skills/<name>/SKILL.md`. An assistant
whose harness loads skills is given them as `/<name>`; one whose harness does
not reads the file and follows it.

- `upgrade` — move the build to a new ffmpeg, libvpx or Opus.
- `release` — cut a version.

## Rules

- **LGPL alone.** Nothing GPL or non-free goes into a build; `build.sh`
  refuses one whose `config.h` says otherwise, and that check isn't to be
  relaxed. A codec still under patent lives in a group of its own in
  `codecs.conf`, built only when it's asked for, and no release gives one
  out.
- **The pins are the build.** ffmpeg, libvpx and Opus come from the URLs and
  sha256 sums in `build.sh`, never from the machine. Change a version and
  its sum together.
- **One program, every platform.** The program is built for Windows and
  Linux on x86_64 and aarch64, and for macOS on aarch64; Apple dropped
  x86_64, so no Intel Mac is built on or released from here. Platform code
  is behind `cfg`, in `src/system.rs` alone, and a platform without it loses
  a feature rather than the build.
- **Say what the build has.** `caps` and `--version` are read from ffmpeg's
  own registry, so they can't claim what a build wasn't built with. Anything
  new a build may or may not have is said there too.
- **Tests.** `./build.sh --test` runs them against the build, on the clips in
  `tests/fixtures`. New behaviour comes with its test in `tests/cli.rs`.
- **The changelog.** Every notable change gets a `CHANGELOG.md` entry under
  `## [Unreleased]`, in
  [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) form, in the
  commit that makes the change.
- **The branch.** `dev` is the integration branch: commit work there, push
  it, and let its run pass. `main` is release-ready and is fast-forwarded
  from a green `dev`; it triggers nothing itself. A tag builds nothing
  either — it releases what `dev`'s run of the same commit built and tested,
  so a commit `dev` never ran can't be released.
- **Commits.** A subject that says what changed, as a sentence without a
  full stop; a body with how it was done and how it was checked.
- **It stands on its own.** The program is written for no particular
  application. Don't name one, or shape an interface around one, in the code,
  the documentation, the commits or the tags.
- **Scratch work** goes under `target/`, which is not checked in.

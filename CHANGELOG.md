# Changelog

All notable changes to `ffmpeg-rs` are documented here, in
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) form. Versions
follow the ffmpeg the build links: see [docs/RELEASING.md](docs/RELEASING.md).

## [Unreleased]

## [9.1.2] - 2026-12-18

### Fixed

- The Linux builds start on glibc 2.35 and later, as Ubuntu 22.04 and
  Debian 12 have, where 9.1.1's asked for the 2.43 of the runner it was built
  on. CI builds Linux on Ubuntu 22.04 and fails a build that asks for more.

## [9.1.1] - 2026-12-13

### Added

- Native Windows ARM64 builds and release archives, made with MSYS2's
  CLANGARM64 toolchain beside Windows x86_64.
- `ffmpeg-rs --caps`, the answer `serve` gives a caps request, for a caller
  that wants what the build has without speaking the protocol.
- A capabilities report: what each platform's released build has, read from
  ffmpeg's own registry in the build itself, rendered by
  `scripts/caps_report.py` and deployed to GitHub Pages on a release tag.

### Removed

- The `macos-x86_64` build and release archive. Apple sold its last Intel
  Mac in 2023 and macOS 27 dropped the architecture, Homebrew no longer
  builds bottles for it, and GitHub retires its Intel macOS runners in 2027.
  A program that derives asset names from the version will no longer find
  `ffmpeg-rs-<version>-macos-x86_64.tar.gz`. `build.sh` still builds on an
  Intel Mac, as it builds for the machine it runs on; nothing here does.
  macOS no longer installs nasm either, which was libvpx's x86 assembler.

### Fixed

- `build.sh` builds for aarch64 in MSYS2's CLANGARM64 shell. It read
  `uname -m`, but MSYS2's runtime is x86_64 only and so runs emulated on
  Windows on ARM, reporting `x86_64` in either shell; the Windows ARM64
  build came out as an x86_64 one, down to libvpx configuring x86 assembly
  and then failing for want of nasm. The shell says which architecture now.
- Opus is built without run-time CPU detection on Windows on ARM, which it
  has no way to do there: its own detection covers Linux, Android, Apple and
  MSVC and says to reconfigure without it anywhere else. Nothing is lost —
  NEON is part of ARMv8-A, so what the detection would have looked for is
  always there and Opus uses it unconditionally.
- Opus and libvpx are built for aarch64 on Windows on ARM, not x86_64. MSYS2
  is started with the machine's PATH inherited and the CLANGARM64 shell has
  no gcc, so Opus's autotools and libvpx's `arm64-win64-gcc` target both
  found the runner's own x86_64 MinGW gcc and built x86_64 libraries into
  the aarch64 prefix, which the linker rejected as "machine type x64
  conflicts with arm64" and ffmpeg reported as Opus missing. Both are given
  the shell's own toolchain now, each as its own build system means it:
  libvpx links its webm_io and libyuv parts through the C++ compiler and is
  given it, while Opus is autotools, where a compiler driver put in `ld`'s
  place is probed as one and libtool then makes no `libopus.a` at all. Each
  library's archive is checked for where it is built, so one that isn't made
  is reported there rather than as a library ffmpeg can't find.
- The zlib licence in the notices is read from the shell's own tree, and
  names the package that shell installs. It was found through `command -v
  gcc`, which on Windows on ARM is the runner's MinGW rather than MSYS2's,
  and the package was named as x86_64's whichever shell built it.
- The bindings are generated for aarch64 on Windows on ARM. bindgen gives
  clang the Rust target triple to parse and clang can't read `gnullvm` as an
  environment, so it fell back to a target that wasn't this machine's and
  then couldn't find its own `stdint.h`. It is given the triple its own
  clang reports instead.
- ffmpeg assembles its aarch64 sources with clang on Windows on ARM. It
  found its C compiler and its sources on its own, but assembled them with
  the x86 `as` that MSYS2 leaves on the PATH, so the build failed on
  aarch64 instructions it called unknown. It is told the architecture and
  the toolchain now, llvm's binutils with it.

### Changed

- Release descriptions contain only a `Full Changelog` comparison link from
  the previous published tag to the new one.
- `dev` is the integration branch and is what CI builds and tests; `main` is
  release-ready, fast-forwarded from a green `dev`, and triggers nothing of
  its own. A tag still builds nothing and now releases `dev`'s run of the
  same commit, so a commit that only ever existed on `main` cannot be
  released.

## [9.1.0] - 2026-12-13

### Added

- Builds for macOS and Linux, on x86_64 and aarch64, beside the Windows one.
  `build.sh` builds for the machine it runs on, and CI builds and tests every
  platform; a release has an archive for each.
- A Mac makes H.264 again by its own encoder, VideoToolbox, as Windows does
  by Media Foundation: realtime while a video is watched, and at the quality
  asked for one made to keep. Linux has no hardware encoder yet and makes VP9.

- `AGENTS.md`, the guide for AI assistants working in this repository, and
  two skills in `.claude/skills/`: `upgrade` moves the build to a new ffmpeg,
  libvpx or Opus, and `release` cuts a version. Both are plain Markdown, so
  an assistant whose harness does not load skills reads and follows them.
- `docs/RELEASING.md`: the version scheme, the branch, the tag, and what a
  release publishes.
- This changelog, with the releases up to 0.4.2 as their tags recorded them.

### Changed

- Updated the built-in FFmpeg from 9.0.2 to 9.1.
- `codecs.conf` has a group per platform, `free-windows`, `free-macos` and
  `free-linux`, built beside `free` for the platform being built for. The
  machine's own H.264 encoder lives there, so no build is enabled with
  another platform's.
- The notices say zlib is the system's own shared library on macOS and
  Linux, where ffmpeg links it rather than carrying it; on Windows it is
  still MSYS2's, built in.
- Versions now follow the ffmpeg the build links, as
  `FFMPEG_MAJOR.FFMPEG_MINOR.PORT_REVISION`: a release on the ffmpeg this
  build pins is `9.0.<revision>`, and moving to a new ffmpeg major or minor
  resets the revision to `0`. The version before this one was `0.4.2`.
- CI refuses a release tag whose version does not begin with the ffmpeg the
  build pins, or whose name and crate version differ.
- A release publishes one archive per platform,
  `ffmpeg-rs-<version>-<os>-<arch>.zip` on Windows and `.tar.gz` elsewhere,
  each holding the program, `NOTICES.txt` and `LICENSE`, with
  `ffmpeg-rs-<version>-SHA256SUMS.txt` beside them. The platform in a name is
  `<os>-<arch>` (`windows-x86_64`) rather than a Rust target triple, and the
  notices travel inside the archive instead of beside it.
- A tag with a suffix, as `v9.0.0-rc.1`, is published as a pre-release.

### Fixed

- CI uses each platform's literal shell when building the release matrix and
  accepts FFmpeg pins with or without a patch component, so GitHub can validate
  and start the release workflow.
- `build.sh` is executable after checkout on macOS and Linux.
- A free build with no `--with` groups, and notices for a crate with no licence
  file, work with macOS's Bash 3.2 under strict unset-variable checking.
- `build.sh` finds the crate registry for the notices from where `cargo`
  itself is, instead of from `USERPROFILE`, which a shell may not set: the
  notices step ended the build where it wasn't.

## [0.4.2] - 2026-11-24

### Changed

- The program is built in MSYS2's UCRT64 shell, against Windows' Universal C
  Runtime, instead of the deprecated MINGW64 and `msvcrt.dll`.

## [0.4.1] - 2026-11-23

### Fixed

- Each stream of a file is decoded by the decoder that has it: what this
  build decodes stays the build's even when another stream of the same file
  has to go to the system's decoder, so a camcorder's AC-3 sound beside its
  H.264 picture is no longer lost.

## [0.4.0] - 2026-11-19

### Added

- The system's own decoders, for what the build has none for — H.264, HEVC,
  VC-1 and AAC — through Media Foundation's source reader on Windows.
  `caps` says which of them the machine has, as `system`.

### Fixed

- A picture is turned upright by its display matrix, as a phone's video is.

## [0.3.0] - 2026-11-19

### Added

- `render`: a video into an MP4 file to keep, its index first, the picture
  fitted inside a largest size and made at a quality, and `{"at":<ms>}` on
  stdout as each second is made.

## [0.2.1] - 2026-11-19

### Fixed

- Sound made again keeps its own time, instead of drifting from the picture.

## [0.2.0] - 2026-11-19

### Changed

- `stream` puts a video on the file's own timeline, so seeking in a webview
  lands where it is asked to.

## [0.1.0] - 2026-11-19

### Added

- The program over a trimmed, LGPL-only ffmpeg: `caps` (what the build
  decodes, encodes, reads and writes), `frame` (a frame of a video as a PNG),
  `stream` (a video as a fragmented MP4 on stdout), `serve` (JSON lines in
  and out), `--protocol` and `--version`.
- `build.sh`, which builds ffmpeg, libvpx and Opus from pinned sources and
  the program against them, and refuses a build that is not LGPL alone.
- `codecs.conf`: what the build is enabled with, in groups, the `free` group
  always built and every patented codec only when it is asked for.
- CI: the free build and the build with every group, and a tag `v*` that
  releases the free build alone with its notices.

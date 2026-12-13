# Moving the build to new sources

`build.sh` pins ffmpeg, libvpx and Opus, each by its URL and the sha256 of
what's there. Nothing is taken from the machine but its toolchain and its
zlib, so what a build contains is settled by those pins and
[codecs.conf](../codecs.conf).

## The pins

Near the top of `build.sh`:

```sh
FFMPEG_VERSION= FFMPEG_URL= FFMPEG_SHA256=
VPX_VERSION=    VPX_URL=    VPX_SHA256=
OPUS_VERSION=   OPUS_URL=   OPUS_SHA256=
```

Change the version and the sha256 together, and check the sum against the
publisher's own, not against what a download happened to be:

```sh
curl -fsSL <url> | sha256sum
```

`build.sh` keeps what it builds under `target/ffmpeg/` by a key made of the
sums and the options, so a changed pin builds that library and what's built
on it again, and nothing else.

## What a new ffmpeg needs

1. Read the release's own notes for components renamed or dropped: every
   name in `codecs.conf` must still exist, or `configure` fails with
   "unknown option".
2. `./build.sh --test`, then `./build.sh --with=h264,hevc,vc1,aac-encoder
   --test`, so neither the free build nor the full one rots.
3. Where `ffmpeg-next`'s version no longer covers ffmpeg's API, move the
   crate in `Cargo.toml` with it; it's what binds the program to ffmpeg's
   headers.
4. A new ffmpeg major or minor moves this program's version with it
   ([RELEASING.md](RELEASING.md)).

A new libvpx or Opus is the same without the version move: the pins, both
builds, and the tests.

## What to check beyond the tests

- `ffmpeg-rs --version` names the ffmpeg built in and the line it was
  configured with.
- `ffmpeg-rs caps` lists what the build decodes, encodes, reads and writes,
  and what the system decodes beside it. A component that quietly left
  shows up here before a user meets it.
- `NOTICES.txt`, beside the program `build.sh` printed, names every source
  at its new version.
- `build.sh` refuses a build whose `config.h` admits anything GPL or
  non-free; that check runs on every build and needs no watching.

## Record it

A `CHANGELOG.md` entry under `## [Unreleased]`, in the same commit: which
source moved to which version, and anything a caller would notice.

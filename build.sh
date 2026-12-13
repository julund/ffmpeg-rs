#!/usr/bin/env bash
# Builds the program: first the ffmpeg it links, trimmed to codecs.conf and
# LGPL only, with the libraries it uses, from pinned sources; then the
# program against it, statically, as one executable.
#
#   ./build.sh                  the free group alone
#   ./build.sh --with=h264,vc1  and those groups of codecs.conf
#   ./build.sh --test           and then its tests, against that build
#
# It builds for the machine it runs on — Windows, macOS or Linux, on x86_64
# or aarch64 — and never for another. On Windows it runs in MSYS2's UCRT64
# shell on x86_64 or CLANGARM64 shell on aarch64, with the packages README.md
# names; the shell is what says which, as MSYS2 itself only runs as x86_64.
# Both link the program against Windows' Universal C Runtime.
#
# What it builds of ffmpeg is kept under target/ffmpeg/, by what went into it
# and for which platform, and made again only when that changes. It prints
# the path of the program it made last, beside which NOTICES.txt has the
# licences of what's built into it.

set -euo pipefail
cd "$(dirname "$0")"
ROOT=$PWD

# The sources, each a URL and the sha256 of what's there.
FFMPEG_VERSION=9.1
FFMPEG_URL=https://ffmpeg.org/releases/ffmpeg-$FFMPEG_VERSION.tar.xz
FFMPEG_SHA256=1a4d394ae63d190a526cd052eb4415c156b5c5e2df37efab41a7de0b8fde2433
VPX_VERSION=1.17.0
VPX_URL=https://github.com/webmproject/libvpx/archive/refs/tags/v$VPX_VERSION.tar.gz
VPX_SHA256=1020f184046187baa2985dbde38e0691f49c44088bca7a1842b0236c6081dc0a
OPUS_VERSION=1.5.2
OPUS_URL=https://downloads.xiph.org/releases/opus/opus-$OPUS_VERSION.tar.gz
OPUS_SHA256=65c1d2f78b9f2fb20082c38cbe47c951ad5839345876e46941612ee87f9a7ce1

WITH=""
TEST=""
for argument in "$@"; do
	case $argument in
	--with=*) WITH=${argument#--with=} ;;
	--test) TEST=1 ;;
	*)
		echo "Usage: ./build.sh [--with=group,group] [--test]" >&2
		exit 2
		;;
	esac
done

# The platform: windows under MSYS2's UCRT64 or CLANGARM64, else what the
# kernel says. It's always the machine's own, as what one toolchain and C
# runtime built can't be linked by another's; nothing here cross-builds.
#
# On Windows the shell says which architecture, not `uname -m`: MSYS2's
# runtime is built for x86_64 alone, so on Windows on ARM it runs emulated
# and `uname -m` says x86_64 in the CLANGARM64 shell as much as in UCRT64.
# The shell is the toolchain — CLANGARM64 builds aarch64 — and the machine
# under the emulated shell is the aarch64 one the program is for, so this
# stays the machine's own build. Reading `uname -m` here instead had
# CLANGARM64 build for x86_64, down to libvpx configuring x86 assembly.
case "${MSYSTEM:-}" in
UCRT64)
	OS=windows ARCH=x86_64
	;;
CLANGARM64)
	OS=windows ARCH=aarch64
	;;
"")
	case "$(uname -s)" in
	Darwin) OS=macos ;;
	Linux) OS=linux ;;
	*)
		echo "No build for $(uname -s)." >&2
		exit 2
		;;
	esac
	case "$(uname -m)" in
	x86_64 | amd64) ARCH=x86_64 ;;
	arm64 | aarch64) ARCH=aarch64 ;;
	*)
		echo "No build for $(uname -m)." >&2
		exit 2
		;;
	esac
	;;
*)
	echo "On Windows, run it in MSYS2's UCRT64 or CLANGARM64 shell." >&2
	exit 2
	;;
esac
# The Rust target, and on Windows the MSYS2 package the zlib built into the
# program comes from, which the notices name.
case $OS-$ARCH in
windows-x86_64)
	TARGET=x86_64-pc-windows-gnu ZLIB_PACKAGE=mingw-w64-ucrt-x86_64-zlib
	;;
windows-aarch64)
	TARGET=aarch64-pc-windows-gnullvm ZLIB_PACKAGE=mingw-w64-clang-aarch64-zlib
	;;
macos-x86_64) TARGET=x86_64-apple-darwin ;;
macos-aarch64) TARGET=aarch64-apple-darwin ;;
linux-x86_64) TARGET=x86_64-unknown-linux-gnu ;;
linux-aarch64) TARGET=aarch64-unknown-linux-gnu ;;
*)
	echo "No build for $OS on $ARCH." >&2
	exit 2
	;;
esac
if [ "$OS" = windows ]; then EXE=.exe; else EXE=""; fi

# The sha256 of a file or of stdin: GNU's tool, or the one macOS has.
if command -v sha256sum > /dev/null 2>&1; then
	sum() { sha256sum "$@"; }
else
	sum() { shasum -a 256 "$@"; }
fi
if command -v nproc > /dev/null 2>&1; then
	JOBS=$(nproc)
else
	JOBS=$(sysctl -n hw.ncpu)
fi

# The groups asked for, each one codecs.conf has, beside the two always
# built: free, and this platform's own (free-windows, free-macos), which is
# what drives the system's own encoder. A platform with no line of its own
# simply has none. (Not GROUPS, which is bash's own and can't be set.)
CHOSEN=(free "free-$OS")
if [ -n "$WITH" ]; then
	IFS=, read -ra ASKED <<< "$WITH"
	for group in "${ASKED[@]}"; do
		[ -z "$group" ] && continue
		if ! grep -q "^$group " codecs.conf; then
			echo "codecs.conf has no group $group" >&2
			exit 2
		fi
		CHOSEN+=("$group")
	done
fi

# What ffmpeg is enabled with, from the groups' lines.
ENABLE=()
while read -r group kind names; do
	case $group in "" | \#*) continue ;; esac
	[[ " ${CHOSEN[*]} " == *" $group "* ]] || continue
	for name in $names; do ENABLE+=("--enable-$kind=$name"); done
done < codecs.conf
if [ ${#ENABLE[@]} -eq 0 ]; then
	echo "codecs.conf enabled nothing" >&2
	exit 1
fi

# How each is configured, beside where it's installed.
OPUS_OPTIONS=(--enable-static --disable-shared --disable-doc --disable-extra-programs)
# Opus detects its CPU's features at run time, and has no way to do that on
# Windows on ARM: armcpu.c covers Linux, Android, Apple and MSVC, and says
# to reconfigure with --disable-rtcd anywhere else. Nothing is lost by it —
# NEON is part of ARMv8-A, so every machine this runs on has what the
# detection would have looked for, and Opus uses it unconditionally instead.
if [ "$OS-$ARCH" = windows-aarch64 ]; then
	OPUS_OPTIONS+=(--disable-rtcd)
fi
VPX_OPTIONS=(--enable-static --disable-shared
	--disable-examples --disable-tools --disable-docs --disable-unit-tests
	--enable-vp9 --disable-vp8)
# libvpx guesses its target from the shell it's configured in, which under
# MSYS2 isn't the one it builds for; elsewhere its guess is the machine.
case $OS-$ARCH in
windows-x86_64) VPX_OPTIONS+=(--target=x86_64-win64-gcc) ;;
windows-aarch64) VPX_OPTIONS+=(--target=arm64-win64-gcc) ;;
esac
FFMPEG_OPTIONS=(--enable-static --disable-shared --pkg-config-flags=--static
	--disable-programs --disable-doc --disable-network
	--disable-autodetect --disable-everything --disable-avdevice
	--enable-zlib --enable-libvpx --enable-libopus)
case $OS in
windows)
	# Windows' own H.264 encoder, which ffmpeg drives through Direct3D 11.
	FFMPEG_OPTIONS+=(--enable-mediafoundation --enable-d3d11va)
	;;
macos)
	# The Mac's own H.264 encoder, which ffmpeg drives through VideoToolbox.
	FFMPEG_OPTIONS+=(--enable-videotoolbox)
	;;
esac
# The toolchain ffmpeg builds with on Windows on ARM. Its C compiler is
# found on its own, and it picks its aarch64 sources correctly, but it
# assembles them with whatever `as` is on the PATH — and MSYS2's own, an
# x86 one, is the only `as` the CLANGARM64 toolchain leaves there, so
# aarch64 assembly came out as "no such instruction: ldp". clang assembles
# for the architecture it targets, and llvm's binutils go with it, the same
# tools the cargo build below is told to use.
if [ "$OS-$ARCH" = windows-aarch64 ]; then
	FFMPEG_OPTIONS+=(--arch=aarch64 --cc=clang --as=clang
		--ar=llvm-ar --nm=llvm-nm --ranlib=llvm-ranlib --strip=llvm-strip)
fi
FFMPEG_OPTIONS+=("${ENABLE[@]}")

# Where each is built and installed, by what went into it and into those
# it's built on, so a change to one makes only it and what's on it again.
key() { printf '%s\n' "$@" | sum | cut -c1-12; }
# The platform goes into it too, as what one compiler and C runtime built
# can't be linked by another's.
LIBS_KEY=$(key "$OS" "$ARCH" "$OPUS_SHA256" "${OPUS_OPTIONS[@]}" "$VPX_SHA256" "${VPX_OPTIONS[@]}")
LIBS=$ROOT/target/ffmpeg/$TARGET/libs-$LIBS_KEY
PREFIX=$ROOT/target/ffmpeg/$TARGET/ffmpeg-$(key "$LIBS_KEY" "$FFMPEG_SHA256" "${FFMPEG_OPTIONS[@]}")
SOURCES=$ROOT/target/sources
mkdir -p "$SOURCES"

# Downloads a source once and checks it, then unpacks it into a directory
# of its own under where it's built, anew.
fetch() {
	local url=$1 sha=$2 into=$3
	local file=$SOURCES/${url##*/}
	if [ ! -f "$file" ]; then curl -fsSL -o "$file.part" "$url" && mv "$file.part" "$file"; fi
	local got
	got=$(sum "$file" | cut -d' ' -f1)
	if [ "$got" != "$sha" ]; then
		echo "$file is $got, not $sha" >&2
		exit 1
	fi
	rm -rf "$into"
	mkdir -p "$into"
	tar -xf "$file" -C "$into" --strip-components=1
}

# The toolchain each library is configured with, where its own guess is
# wrong. The CLANGARM64 shell has no gcc, and MSYS2 is started with the
# machine's PATH inherited, which leaves the runner's own x86_64 MinGW gcc
# on it: Opus's autotools looks for gcc and finds that one, and libvpx's
# arm64-win64-gcc target names gcc outright. Both then build an x86_64
# library and install it into the aarch64 prefix, where it isn't found by
# pkg-config so much as rejected by the linker — "machine type x64 conflicts
# with arm64". Named here, both use the toolchain the shell is for.
# The two take LD to mean different things, so they're told separately.
# libvpx links through the C++ compiler, as it builds its webm_io and libyuv
# parts as C++, and LD there is that driver: naming only the C compiler had
# clang make an aarch64 object and g++ refuse it, "file format not
# recognized". Opus is autotools, where LD is ld itself and a driver in its
# place is probed as one — libtool decided it wasn't GNU ld and quietly made
# no libopus.a at all, leaving the headers and opus.pc behind for ffmpeg to
# fail on with "unable to find library -lopus". Autotools works the linker
# out from the compiler, so it isn't given one.
OPUS_ENV=()
VPX_ENV=()
if [ "$OS-$ARCH" = windows-aarch64 ]; then
	OPUS_ENV=(CC=clang CXX=clang++
		AR=llvm-ar NM=llvm-nm RANLIB=llvm-ranlib STRIP=llvm-strip)
	VPX_ENV=(CC=clang CXX=clang++ LD=clang++
		AR=llvm-ar NM=llvm-nm RANLIB=llvm-ranlib STRIP=llvm-strip)
fi

if [ ! -f "$LIBS/.done" ]; then
	rm -rf "$LIBS"
	fetch "$OPUS_URL" "$OPUS_SHA256" "$LIBS/build/opus"
	(cd "$LIBS/build/opus" &&
		env ${OPUS_ENV[@]+"${OPUS_ENV[@]}"} ./configure --prefix="$LIBS" "${OPUS_OPTIONS[@]}" &&
		make -j"$JOBS" && make install)
	# libtool has been known to decide it can't make one and say so only
	# here, where the next library's configure would blame pkg-config.
	test -f "$LIBS/lib/libopus.a"
	fetch "$VPX_URL" "$VPX_SHA256" "$LIBS/build/libvpx"
	(cd "$LIBS/build/libvpx" &&
		env ${VPX_ENV[@]+"${VPX_ENV[@]}"} ./configure --prefix="$LIBS" "${VPX_OPTIONS[@]}" &&
		make -j"$JOBS" && make install)
	test -f "$LIBS/lib/libvpx.a"
	touch "$LIBS/.done"
fi

if [ ! -f "$PREFIX/.done" ]; then
	rm -rf "$PREFIX"
	fetch "$FFMPEG_URL" "$FFMPEG_SHA256" "$PREFIX/build/ffmpeg"
	(cd "$PREFIX/build/ffmpeg" &&
		PKG_CONFIG_PATH="$LIBS/lib/pkgconfig" ./configure --prefix="$PREFIX" \
			"${FFMPEG_OPTIONS[@]}" &&
		make -j"$JOBS" && make install)

	# LGPL alone: nothing GPL or non-free got in by a library or an option.
	CONFIG=$PREFIX/build/ffmpeg/config.h
	if ! grep -q '^#define CONFIG_GPL 0' "$CONFIG" ||
		! grep -q '^#define CONFIG_NONFREE 0' "$CONFIG"; then
		echo "ffmpeg was configured with GPL or non-free parts" >&2
		exit 1
	fi
	touch "$PREFIX/.done"
fi

# The program, against that ffmpeg, which ffmpeg-sys-next finds by
# pkg-config, with the libraries it was linked with.
export PKG_CONFIG_PATH=$PREFIX/lib/pkgconfig:$LIBS/lib/pkgconfig
export PKG_CONFIG_ALL_STATIC=1
if [ "$OS" = windows ]; then
	# Rust on Windows is mostly the MSVC one, to which this target is another
	# machine's, where pkg-config isn't asked unless it's said to be.
	export PKG_CONFIG_ALLOW_CROSS=1
	# MinGW's compiler, not MSVC's, which the cc crate would otherwise take
	# where Visual Studio is installed; and MinGW's libclang for the bindings.
	case $ARCH in
	x86_64)
		export CC_x86_64_pc_windows_gnu=gcc AR_x86_64_pc_windows_gnu=ar
		CC_FOR_BINDGEN=gcc
		;;
	aarch64)
		export CC_aarch64_pc_windows_gnullvm=clang AR_aarch64_pc_windows_gnullvm=llvm-ar
		CC_FOR_BINDGEN=clang
		;;
	esac
	LIBCLANG_PATH=$(cygpath -m "$(dirname "$(command -v "$CC_FOR_BINDGEN")")")
	export LIBCLANG_PATH
	# Windows' headers, which ffmpeg's for Direct3D bring in, bring in clang's
	# x86 intrinsics through MinGW's intrin.h, among them AMX's tile type, packed
	# and aligned as Rust can't have it. ffmpeg's API has none of them, so their
	# headers are taken as read.
	case $ARCH in
	x86_64)
		export BINDGEN_EXTRA_CLANG_ARGS="-D__IMMINTRIN_H -D__X86INTRIN_H"
		;;
	aarch64)
		# bindgen gives clang the Rust target triple to parse, and clang
		# can't read gnullvm as an environment: "version 'llvm' in target
		# triple 'aarch64-pc-windows-gnullvm' is invalid". It falls back to
		# a default that isn't this machine's and then can't find its own
		# stdint.h. The compiler is asked what it is rather than told, so
		# this can't drift from the toolchain the shell has.
		export BINDGEN_EXTRA_CLANG_ARGS="--target=$(clang -dumpmachine)"
		;;
	esac
fi
cargo build --release --locked --target "$TARGET"
# Where cargo puts what it builds, which a configuration may have elsewhere.
OUT=$(cargo metadata --format-version 1 --no-deps |
	sed -n 's/.*"target_directory":"\([^"]*\)".*/\1/p' | sed 's/\\\\/\//g')
# Cargo puts a build for a target it's told of under the target's name; the
# program and its notices go to target/release/, as a program built for the
# machine's own target would be, where nothing has to know which that is.
RELEASE=$OUT/release
mkdir -p "$RELEASE"
cp "$OUT/$TARGET/release/ffmpeg-rs$EXE" "$RELEASE/ffmpeg-rs$EXE"

# The licences of what's built into the program, which go wherever it does:
# its own, ffmpeg's and the libraries' it links, from their sources.
section() {
	printf '%s\n\n' "------------------------------------------------------------------------"
	printf '%s\n\n' "$1"
	shift
	for file in "$@"; do tr -d '\r' < "$file" && printf '\n'; done
}
# The Rust crates built into it, for the target, each with the licence it
# says and the licence files its source has.
crates() {
	# CARGO_HOME where it's set, else where cargo itself is: its own bin
	# directory's parent, which is the one place that needs no guess at a
	# home directory (MSYS2's isn't the one Windows' cargo installed into).
	local registry=${CARGO_HOME:-}
	if [ -n "$registry" ] && [ "$OS" = windows ]; then registry=$(cygpath -u "$registry"); fi
	if [ -z "$registry" ]; then
		registry=$(dirname "$(dirname "$(command -v cargo)")")
	fi
	registry=$registry/registry/src
	# Proc macros run as it's built, and aren't in it.
	cargo tree --locked -e normal,no-proc-macro --target "$TARGET" --prefix none -f '{p}|{l}' |
		sed 's/ (.*)//' | sort -u |
		while IFS='|' read -r crate licence; do
			local name=${crate% v*} version=${crate##* v}
			[ "$name" = ffmpeg-rs ] && continue
			local dir files=() found=""
			dir=$(ls -d "$registry"/*/"$name-$version" 2> /dev/null | head -1)
			for file in "$dir"/LICENSE* "$dir"/license* "$dir"/COPYING*; do
				if [ -f "$file" ]; then files+=("$file"); found=1; fi
			done
			if [ -n "$found" ]; then
				section "The Rust crate $name $version: ${licence:-as its source says}" "${files[@]}"
			else
				section "The Rust crate $name $version: ${licence:-as its source says}"
			fi
		done
}
{
	section "ffmpeg-rs $(sed -n 's/^version = "\(.*\)"/\1/p' Cargo.toml | head -1): LGPL 2.1 or later" LICENSE
	section "FFmpeg $FFMPEG_VERSION ($FFMPEG_URL): LGPL 2.1 or later" \
		"$PREFIX/build/ffmpeg/LICENSE.md" "$PREFIX/build/ffmpeg/COPYING.LGPLv2.1"
	section "libvpx $VPX_VERSION ($VPX_URL): BSD 3-clause, and its patent grant" \
		"$LIBS/build/libvpx/LICENSE" "$LIBS/build/libvpx/PATENTS"
	section "Opus $OPUS_VERSION ($OPUS_URL): BSD 3-clause" "$LIBS/build/opus/COPYING"
	# zlib is built into the program on Windows, where MSYS2's static library
	# is what ffmpeg links; on macOS and Linux ffmpeg links the system's own
	# shared library, which the program doesn't carry.
	if [ "$OS" = windows ]; then
		# MSYSTEM_PREFIX is the shell's own tree (/ucrt64, /clangarm64),
		# which is where the zlib ffmpeg linked came from. Not `command -v
		# gcc`: there is no gcc in the CLANGARM64 shell, so that found the
		# runner's own MinGW and looked for the licence under it.
		section "zlib, as MSYS2's $ZLIB_PACKAGE has it: zlib License" \
			"$MSYSTEM_PREFIX/share/licenses/zlib/LICENSE"
	else
		section "zlib: the system's own shared library, linked by ffmpeg but not built into the program"
	fi
	crates
} > "$RELEASE/NOTICES.txt"

if [ -n "$TEST" ]; then
	# The tests ask the program which groups it was built with.
	FFMPEG_RS_GROUPS=$(
		IFS=,
		echo "${CHOSEN[*]}"
	) cargo test --release --locked --target "$TARGET"
fi
echo "$RELEASE/ffmpeg-rs$EXE"

#!/usr/bin/env bash
set -Eeuo pipefail

AIRHAND_REF="${1:-main}"
SDK_VERSION="23.05.3"
SDK_FILE="immortalwrt-sdk-23.05.3-ramips-mt7621_gcc-12.3.0_musl.Linux-x86_64.tar.xz"
SDK_SHA256="bf79207b7b38ff46c3a52baa3c4edae450054a3862c56150e08bb01f614cd24e"
SDK_URL="https://downloads.immortalwrt.org/releases/23.05.3/targets/ramips/mt7621/$SDK_FILE"
TARGET="mipsel-unknown-linux-musl"
WORK="$GITHUB_WORKSPACE"
mkdir -p "$WORK/build-output" "$WORK/build-logs"
exec > >(tee "$WORK/build-logs/build.log") 2>&1

echo "== Airhand MT7621 cross build =="
echo "Official source: sqlpxc/airhand @ $AIRHAND_REF"
echo "Target: $TARGET"
echo "SDK: ImmortalWrt $SDK_VERSION / ramips-mt7621"

sudo apt-get update
sudo apt-get install -y --no-install-recommends build-essential clang cmake curl file git pkg-config python3 xz-utils binutils

cd "$WORK"
curl -fL --retry 3 "$SDK_URL" -o "/tmp/$SDK_FILE"
echo "$SDK_SHA256  /tmp/$SDK_FILE" | sha256sum -c -
mkdir -p /tmp/immortalwrt-sdk
tar -xJf "/tmp/$SDK_FILE" -C /tmp/immortalwrt-sdk --strip-components=1

SDK_ROOT=/tmp/immortalwrt-sdk
# The SDK has two bin directories: the actual cross-toolchain bin and
# a target-prefixed wrapper bin. Search the whole toolchain staging tree,
# rather than accidentally selecting the nested wrapper directory.
TOOLCHAIN_ROOT="$(find "$SDK_ROOT/staging_dir" -maxdepth 1 -type d -name 'toolchain-*' | head -n1)"
if [[ -z "$TOOLCHAIN_ROOT" ]]; then
  echo "::error::Could not locate SDK toolchain root"
  find "$SDK_ROOT/staging_dir" -maxdepth 2 -type d | head -100
  exit 1
fi
CROSS_GCC="$(find "$TOOLCHAIN_ROOT" -type f -o -type l | grep -E '/(mipsel[^/]*)-gcc
export CC_mipsel_unknown_linux_musl="$CROSS_GCC"
export AR_mipsel_unknown_linux_musl="$CROSS_AR"
export CARGO_TARGET_MIPSEL_UNKNOWN_LINUX_MUSL_LINKER="$CROSS_GCC"
export PKG_CONFIG_ALLOW_CROSS=1
export CFLAGS_mipsel_unknown_linux_musl="-Os"
export RUST_BACKTRACE=1

echo "Cross compiler: $CROSS_GCC"
"$CROSS_GCC" -v
"$CROSS_GCC" -dumpmachine

git clone --filter=blob:none --no-checkout https://github.com/sqlpxc/airhand.git /tmp/airhand
git -C /tmp/airhand fetch --depth 1 origin "$AIRHAND_REF"
git -C /tmp/airhand checkout --detach FETCH_HEAD
cd /tmp/airhand

echo "Official commit: $(git rev-parse HEAD)"
test -f Cargo.lock
test -f server/Cargo.toml
grep -q 'name = "airhand-server"' server/Cargo.toml

rustc --version
cargo --version
rustc --print target-list | grep -Fx "$TARGET" || true

# MIPS Linux musl is a Tier-3 target; build its standard library from rust-src.
# This deliberately tests the complete server dependency graph, including ring and bundled SQLite.
cargo +nightly -Z build-std=std,panic_abort build \
  --release --locked --target "$TARGET" -p airhand-server

BIN="target/$TARGET/release/airhand-server"
test -s "$BIN"
cp "$BIN" "$WORK/build-output/airhand-server"
cp Cargo.lock "$WORK/build-output/airhand-Cargo.lock"
printf '%s\n' "$(git rev-parse HEAD)" > "$WORK/build-output/airhand-source-commit.txt"

echo "== ELF verification =="
file "$BIN" | tee "$WORK/build-output/file.txt"
readelf -h "$BIN" | tee "$WORK/build-output/elf-header.txt"
readelf -l "$BIN" | tee "$WORK/build-output/program-headers.txt"
readelf -A "$BIN" > "$WORK/build-output/elf-attributes.txt" 2>&1 || true
sha256sum "$BIN" | tee "$WORK/build-output/sha256.txt"

if ! readelf -h "$BIN" | grep -Eq 'Machine:.*MIPS'; then
  echo "::error::Output ELF is not MIPS"
  exit 1
fi

echo "== Dynamic interpreter (if any) =="
readelf -l "$BIN" | grep -E 'interpreter|Requesting program interpreter' || true
echo "Build completed. Runtime testing on the actual router is still required."
 | head -n1)"
CROSS_AR="$(find "$TOOLCHAIN_ROOT" -type f -o -type l | grep -E '/(mipsel[^/]*)-ar
export CC_mipsel_unknown_linux_musl="$CROSS_GCC"
export AR_mipsel_unknown_linux_musl="$CROSS_AR"
export CARGO_TARGET_MIPSEL_UNKNOWN_LINUX_MUSL_LINKER="$CROSS_GCC"
export PKG_CONFIG_ALLOW_CROSS=1
export CFLAGS_mipsel_unknown_linux_musl="-Os"
export RUST_BACKTRACE=1

echo "Cross compiler: $CROSS_GCC"
"$CROSS_GCC" -v
"$CROSS_GCC" -dumpmachine

git clone --filter=blob:none --no-checkout https://github.com/sqlpxc/airhand.git /tmp/airhand
git -C /tmp/airhand fetch --depth 1 origin "$AIRHAND_REF"
git -C /tmp/airhand checkout --detach FETCH_HEAD
cd /tmp/airhand

echo "Official commit: $(git rev-parse HEAD)"
test -f Cargo.lock
test -f server/Cargo.toml
grep -q 'name = "airhand-server"' server/Cargo.toml

rustc --version
cargo --version
rustc --print target-list | grep -Fx "$TARGET" || true

# MIPS Linux musl is a Tier-3 target; build its standard library from rust-src.
# This deliberately tests the complete server dependency graph, including ring and bundled SQLite.
cargo +nightly -Z build-std=std,panic_abort build \
  --release --locked --target "$TARGET" -p airhand-server

BIN="target/$TARGET/release/airhand-server"
test -s "$BIN"
cp "$BIN" "$WORK/build-output/airhand-server"
cp Cargo.lock "$WORK/build-output/airhand-Cargo.lock"
printf '%s\n' "$(git rev-parse HEAD)" > "$WORK/build-output/airhand-source-commit.txt"

echo "== ELF verification =="
file "$BIN" | tee "$WORK/build-output/file.txt"
readelf -h "$BIN" | tee "$WORK/build-output/elf-header.txt"
readelf -l "$BIN" | tee "$WORK/build-output/program-headers.txt"
readelf -A "$BIN" > "$WORK/build-output/elf-attributes.txt" 2>&1 || true
sha256sum "$BIN" | tee "$WORK/build-output/sha256.txt"

if ! readelf -h "$BIN" | grep -Eq 'Machine:.*MIPS'; then
  echo "::error::Output ELF is not MIPS"
  exit 1
fi

echo "== Dynamic interpreter (if any) =="
readelf -l "$BIN" | grep -E 'interpreter|Requesting program interpreter' || true
echo "Build completed. Runtime testing on the actual router is still required."
 | head -n1)"
if [[ -z "$CROSS_GCC" || -z "$CROSS_AR" ]]; then
  echo "::error::Cross GCC/AR not found under $TOOLCHAIN_ROOT"
  find "$TOOLCHAIN_ROOT" -maxdepth 4 -type f -o -type l | head -200
  exit 1
fi
TOOLCHAIN_BIN="$(dirname "$CROSS_GCC")"

export PATH="$TOOLCHAIN_BIN:$PATH"
export CC_mipsel_unknown_linux_musl="$CROSS_GCC"
export AR_mipsel_unknown_linux_musl="$CROSS_AR"
export CARGO_TARGET_MIPSEL_UNKNOWN_LINUX_MUSL_LINKER="$CROSS_GCC"
export PKG_CONFIG_ALLOW_CROSS=1
export CFLAGS_mipsel_unknown_linux_musl="-Os"
export RUST_BACKTRACE=1

echo "Cross compiler: $CROSS_GCC"
"$CROSS_GCC" -v
"$CROSS_GCC" -dumpmachine

git clone --filter=blob:none --no-checkout https://github.com/sqlpxc/airhand.git /tmp/airhand
git -C /tmp/airhand fetch --depth 1 origin "$AIRHAND_REF"
git -C /tmp/airhand checkout --detach FETCH_HEAD
cd /tmp/airhand

echo "Official commit: $(git rev-parse HEAD)"
test -f Cargo.lock
test -f server/Cargo.toml
grep -q 'name = "airhand-server"' server/Cargo.toml

rustc --version
cargo --version
rustc --print target-list | grep -Fx "$TARGET" || true

# MIPS Linux musl is a Tier-3 target; build its standard library from rust-src.
# This deliberately tests the complete server dependency graph, including ring and bundled SQLite.
cargo +nightly -Z build-std=std,panic_abort build \
  --release --locked --target "$TARGET" -p airhand-server

BIN="target/$TARGET/release/airhand-server"
test -s "$BIN"
cp "$BIN" "$WORK/build-output/airhand-server"
cp Cargo.lock "$WORK/build-output/airhand-Cargo.lock"
printf '%s\n' "$(git rev-parse HEAD)" > "$WORK/build-output/airhand-source-commit.txt"

echo "== ELF verification =="
file "$BIN" | tee "$WORK/build-output/file.txt"
readelf -h "$BIN" | tee "$WORK/build-output/elf-header.txt"
readelf -l "$BIN" | tee "$WORK/build-output/program-headers.txt"
readelf -A "$BIN" > "$WORK/build-output/elf-attributes.txt" 2>&1 || true
sha256sum "$BIN" | tee "$WORK/build-output/sha256.txt"

if ! readelf -h "$BIN" | grep -Eq 'Machine:.*MIPS'; then
  echo "::error::Output ELF is not MIPS"
  exit 1
fi

echo "== Dynamic interpreter (if any) =="
readelf -l "$BIN" | grep -E 'interpreter|Requesting program interpreter' || true
echo "Build completed. Runtime testing on the actual router is still required."

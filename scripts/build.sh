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

# Locate the real cross compiler and archiver anywhere under the SDK toolchain.
TOOLCHAIN_ROOT="$(find "$SDK_ROOT/staging_dir" -maxdepth 1 -type d -name 'toolchain-*' -print -quit)"
if [[ -z "$TOOLCHAIN_ROOT" ]]; then
  echo "::error::Could not locate SDK toolchain root"
  find "$SDK_ROOT/staging_dir" -maxdepth 2 -type d | head -100
  exit 1
fi

CROSS_GCC="$(find "$TOOLCHAIN_ROOT" \( -type f -o -type l \) -name 'mipsel*-gcc' -print -quit)"
CROSS_AR="$(find "$TOOLCHAIN_ROOT" \( -type f -o -type l \) -name 'mipsel*-ar' -print -quit)"
if [[ -z "$CROSS_GCC" || -z "$CROSS_AR" ]]; then
  echo "::error::Cross GCC/AR not found under $TOOLCHAIN_ROOT"
  find "$TOOLCHAIN_ROOT" -maxdepth 5 \( -type f -o -type l \) | head -200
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
echo "Cross archiver: $CROSS_AR"
"$CROSS_GCC" -v
echo "Cross target triple: $("$CROSS_GCC" -dumpmachine)"

git clone --filter=blob:none --no-checkout https://github.com/sqlpxc/airhand.git /tmp/airhand
git -C /tmp/airhand fetch --depth 1 origin "$AIRHAND_REF"
git -C /tmp/airhand checkout --detach FETCH_HEAD
cd /tmp/airhand

# MT7621 is a 32-bit MIPS target without native 64-bit atomics. The upstream
# server currently uses AtomicU64 only for connection IDs and byte counters.
# Apply a build-only Mutex-backed compatibility shim to this temporary checkout;
# the official Airhand repository and its files are never modified.
python3 - <<'PY'
from pathlib import Path

broker = Path("server/src/broker/mod.rs")
relay = Path("server/src/broker/relay.rs")

src = broker.read_text()
old_import = "use std::sync::atomic::{AtomicU64, Ordering};"
assert src.count(old_import) == 1, "Unexpected AtomicU64 import in broker/mod.rs"
src = src.replace(old_import, """use std::sync::Mutex;

// MIPS32 has no native 64-bit atomic operations. Keep the same small API for
// these diagnostic counters and connection IDs using a mutex fallback.
pub(super) enum Ordering { Relaxed }

pub(super) struct AtomicU64(Mutex<u64>);

impl AtomicU64 {
    pub(super) fn new(value: u64) -> Self {
        Self(Mutex::new(value))
    }

    pub(super) fn load(&self, _ordering: Ordering) -> u64 {
        *self.0.lock().expect("AtomicU64 fallback mutex poisoned")
    }

    pub(super) fn fetch_add(&self, value: u64, _ordering: Ordering) -> u64 {
        let mut current = self.0.lock().expect("AtomicU64 fallback mutex poisoned");
        let previous = *current;
        *current = current.wrapping_add(value);
        previous
    }
}

impl Default for AtomicU64 {
    fn default() -> Self { Self::new(0) }
}""")
broker.write_text(src)

src = relay.read_text()
old_import = "use std::sync::atomic::{AtomicU64, Ordering};"
assert src.count(old_import) == 1, "Unexpected AtomicU64 import in broker/relay.rs"
src = src.replace(old_import, "use super::{AtomicU64, Ordering};")
relay.write_text(src)

print("Applied temporary MIPS32 AtomicU64 mutex fallback.")
PY

echo "Official commit: $(git rev-parse HEAD)"
test -f Cargo.lock
test -f server/Cargo.toml
grep -q 'name = "airhand-server"' server/Cargo.toml

rustc --version
cargo --version

# MIPS Linux musl is a Tier-3 target; build its standard library from rust-src.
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

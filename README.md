# Airhand Server — ImmortalWrt MT7621 build test

This repository contains only build automation. It does **not** fork, patch, or modify the official Airhand source.

- Official source: https://github.com/sqlpxc/airhand
- Target device: Xiaomi Redmi Router AC2100 (MediaTek MT7621)
- Target OS ABI: ImmortalWrt 23.05.3, `ramips/mt7621`, `mipsel_24kc`
- Build SDK: ImmortalWrt 23.05.3 MT7621 SDK (GCC 12.3.0, musl)

## Run a test build

1. Open the **Actions** tab in this repository.
2. Select **Build Airhand Server for MT7621**.
3. Click **Run workflow**.
4. Keep `main` as the initial official source ref, then start the workflow.
5. When it finishes, open the run and download its artifact.

The workflow clones the selected ref directly from `sqlpxc/airhand`. It verifies the SDK archive SHA-256, attempts a MIPS musl cross-build, and records ELF headers and attributes for inspection.

## Important limitations

MIPS Rust support is Tier 3 and may require building the Rust standard library from source. The first build is an experiment, not a claim that the complete Airhand server is already compatible. In particular, `ring`, bundled SQLite, the MIPS ABI, and linker behavior must all pass the actual build.

A successful link is not proof that the binary runs correctly on the router. Before deployment, verify the ELF interpreter and shared libraries, then test the binary on the exact ImmortalWrt device. The router has limited RAM and overlay storage; this workflow does not install anything on it.

## Current scope

- Manual workflow only; no automatic deployment.
- No changes to the official Airhand repository.
- No IPK or procd service package yet.
- Build logs and diagnostic files are uploaded even when compilation fails.

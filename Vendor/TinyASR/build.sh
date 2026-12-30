#!/bin/bash
# Rebuilds libtinyasr.a from a pinned commit of https://github.com/dkaraush/tinyasr
# (Apache 2.0). Needs Rust with the aarch64-apple-darwin target. When changing
# the commit, check that TinyASRModel.revision's model files still load.
set -euo pipefail
commit=c2e03f26442ab2e4b9e14c3919a85eede2f86d84
here="$(cd "$(dirname "$0")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

git clone --quiet --filter=blob:none --no-checkout https://github.com/dkaraush/tinyasr.git "$work/tinyasr"
cd "$work/tinyasr"
git sparse-checkout set --no-cone /include/ /src/ /LICENSE /README.md /Cargo.toml
git checkout --quiet "$commit"
MACOSX_DEPLOYMENT_TARGET=26.0 cargo build --release --features c-api --target aarch64-apple-darwin

lib=target/aarch64-apple-darwin/release/libtinyasr.a
strip -S "$lib"
ranlib "$lib"
cp "$lib" include/tinyasr.h LICENSE "$here/"

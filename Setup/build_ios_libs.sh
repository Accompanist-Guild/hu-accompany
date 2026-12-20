#!/bin/bash
# Builds the Rust audio engine (native_ffi) for macOS and iOS and copies the static libraries into
# the Flutter app's ios/ folder. Mac only. Run from anywhere: paths are worked out from this file.
set -e

unset BINDGEN_EXTRA_CLANG_ARGS
unset SDKROOT

ROOT="$(cd "$(dirname "$0")/.." && pwd)"  # repo root (this file is in Setup/)
APP="$ROOT/Frontend/app"
ENGINE="$ROOT/Setup/Engine/native_ffi"

echo "1. Generating Dart glue code..."
cd "$APP"
flutter_rust_bridge_codegen generate

cd "$ENGINE"

echo "2. Compiling Rust for macOS Apple Silicon..."
cargo build --release --target aarch64-apple-darwin

echo "3. Building Rust for Physical iPhone/iPad..."
cargo build --release --target aarch64-apple-ios

# If you also want iOS Simulator support:
cargo build --release --target aarch64-apple-ios-sim

echo "4. Copying compiled binary into the Flutter app..."

cp "$ENGINE/target/aarch64-apple-ios-sim/release/libnative_ffi.a" "$APP/ios/libnative_ffi_sim.a"
cp "$ENGINE/target/aarch64-apple-ios/release/libnative_ffi.a" "$APP/ios/libnative_ffi.a"
cp "$ENGINE/target/aarch64-apple-ios/release/libnative_ffi.a" "$APP/ios/libnative_ffi_desktop.a"


echo "Done! Rust engine rebuilt and copied into the app."

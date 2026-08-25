#!/bin/bash

# Build script untuk Print Everywhere dengan Background Print Service
# Usage:
#   ./build.sh              # quality gate + release APK (universal)
#   ./build.sh --split      # + split per ABI (APK lebih kecil per arsitektur)
#   ./build.sh --skip-clean # skip flutter clean (build lebih cepat)

set -e

SPLIT=false
CLEAN=true
for arg in "$@"; do
  case $arg in
    --split) SPLIT=true ;;
    --skip-clean) CLEAN=false ;;
  esac
done

echo "================================"
echo "Print Everywhere - Build Script"
echo "================================"
echo ""

# Check if Flutter is installed
if ! command -v flutter &> /dev/null; then
    echo "Error: Flutter tidak ditemukan!"
    echo "Pastikan Flutter sudah terinstall dan ada di PATH"
    echo ""
    echo "Download Flutter: https://docs.flutter.dev/get-started/install"
    exit 1
fi

echo "Flutter version:"
flutter --version
echo ""

# ─── Quality Gate ──────────────────────────────────────────────────────────────
echo "Running static analysis..."
flutter analyze
echo ""

echo "Running tests..."
flutter test
echo ""

if [ "$CLEAN" = true ]; then
    echo "Cleaning previous build..."
    flutter clean
fi

# Get dependencies
echo "Getting dependencies..."
flutter pub get

# Build APK
echo ""
if [ "$SPLIT" = true ]; then
    echo "Building APK (release, split per ABI)..."
    flutter build apk --release --split-per-abi
else
    echo "Building APK (release)..."
    flutter build apk --release
fi

echo ""
echo "================================"
echo "Build selesai!"
echo "================================"
echo ""

# Warn jika release masih pakai debug signing
if [ ! -f android/key.properties ]; then
    echo "⚠️  WARNING: android/key.properties tidak ditemukan!"
    echo "   APK release akan di-sign dengan DEBUG key (tidak layak publish)."
    echo ""
fi

echo "APK tersedia di:"
if [ "$SPLIT" = true ]; then
    echo "  build/app/outputs/flutter-apk/app-arm64-v8a-release.apk"
    echo "  build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk"
    echo "  build/app/outputs/flutter-apk/app-x86_64-release.apk"
else
    echo "  build/app/outputs/flutter-apk/app-release.apk"
fi
echo ""
echo "Untuk install ke HP:"
echo "flutter install"
echo ""

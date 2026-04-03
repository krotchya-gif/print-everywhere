#!/bin/bash

# Build script untuk Print Everywhere dengan Background Print Service
# Usage: ./build.sh

set -e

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

# Clean previous build
echo "Cleaning previous build..."
flutter clean

# Get dependencies
echo "Getting dependencies..."
flutter pub get

# Build APK
echo ""
echo "Building APK (release)..."
flutter build apk --release

echo ""
echo "================================"
echo "Build selesai!"
echo "================================"
echo ""
echo "APK tersedia di:"
echo "build/app/outputs/flutter-apk/app-release.apk"
echo ""
echo "Untuk install ke HP:"
echo "flutter install"
echo ""

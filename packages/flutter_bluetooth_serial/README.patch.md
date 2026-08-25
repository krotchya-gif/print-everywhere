# Patch lokal flutter_bluetooth_serial (vendored)

Package ini di-vendor ke `packages/` karena upstream belum support AGP 8 / Dart 3.

Perubahan dari upstream 0.4.0:
- `pubspec.yaml`: SDK constraint `>=2.12.0 <3.0.0` → `>=3.0.0 <4.0.0`, hapus field `authors` (deprecated).
- `android/build.gradle`: hapus `classpath 'com.android.tools.build:gradle:4.1.0'` dan
  `buildToolsVersion '30.0.3'` (konflik dengan AGP 8); tambah `namespace 'io.github.edufolly.flutterbluetoothserial'`.
- `android/src/main/AndroidManifest.xml`: hapus atribut `package=` (digantikan namespace AGP 8).

Dipakai via dependency_overrides di pubspec.yaml root project.

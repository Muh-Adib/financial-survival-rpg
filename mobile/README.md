# Flutter mobile source shell

This source scaffold is intentionally not a complete native project. Android/iOS runners and lockfile must be generated using an installed Flutter SDK and committed after review. Do not overwrite lib/ or test/. No storage or financial commands are implemented yet.

From a machine with Flutter stable, Android SDK and (for iOS) macOS/Xcode, run from repo root:

```sh
flutter --version
flutter doctor -v
# Generate runners in a disposable directory, not over the tracked source.
tmp="$(mktemp -d)"
flutter create --platforms=android,ios --project-name financial_survival_rpg "$tmp/scaffold"
cp -R "$tmp/scaffold/android" "$tmp/scaffold/ios" mobile/
cd mobile
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

Review generated native settings and app identifier before shipping, and commit platform runners and pubspec.lock. A separate macOS gate runs iOS build and device smoke tests. No actual financial data until persistence/security gates pass. In the current automation runner Flutter/Dart are unavailable, so all Flutter checks remain pending.

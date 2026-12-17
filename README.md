# KeepMe

Shopping checklists with reminders, text notes that do the math, and a drawing
board. A Flutter app for Android that keeps everything on the device.

Copyright (c) 2026 KeepMe. All rights reserved. See [LICENSE](LICENSE).

## Develop

```
flutter run
flutter analyze
flutter test
```

## Release

1. Raise `version` in `pubspec.yaml` (the number after `+` must grow every
   time) and `appVersion` in `lib/ui/about_page.dart`.
2. Run `tool/release.sh`. It checks, tests, builds and puts the signed files in
   `dist/`.
3. Upload the `.aab` to Google Play. Share the `.apk` files directly.

Signing needs `android/key.properties` and the upload key it points to. Neither
is in version control. Keep a backup: APKs shared outside Google Play can only
be updated with the same key.

## Other tools

- `python3 tool/make_icons.py` redraws the icon in every size.
- `flutter test --update-goldens tool/screenshots_test.dart` remakes the store
  screenshots.
- `store/` has the store text, graphics and privacy policy. The policy text in
  `assets/privacy.txt` and `store/privacy.html` must stay the same.

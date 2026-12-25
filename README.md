# Cofre

A simple password manager for Windows, in English and Spanish. Passwords are
kept in one encrypted KeePass file (KDBX) that can live in any folder,
including one synced by a cloud service. An extension for Chrome and Edge
fills in and saves logins when you click its button.

Cofre has not had an independent security review and comes without any warranty.

## Building

Needs Flutter 3.50, Visual Studio with C++ and, for the installer, Inno Setup 6.

    flutter test
    powershell -ExecutionPolicy Bypass -File tools\build_installer.ps1

`tools/build_extension.ps1` packs the browser extension, and `tools/e2e/run.py`
tests it with the real app in a real browser.

## Where things are

- `lib/` the app, `windows/runner/` its Windows side
- `extension/` the browser extension, `windows/bridge/` its connector to the app
- `third_party/kdbx/` a modified copy of the kdbx library for Dart
- `store/` the Chrome Web Store texts and the public web page

## Licence

GPL-3.0, see [LICENSE](LICENSE).

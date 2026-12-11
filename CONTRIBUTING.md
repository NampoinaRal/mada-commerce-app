# Contributing to the MadaCommerce app

Thank you for your interest in MadaCommerce. This guide explains how to propose changes to the mobile app.

## Before you start

- Open an issue to discuss any new feature before writing code. The MVP scope is deliberately limited: the app manages the catalogue, the shop settings and the members; it has no statistics, orders or payments.
- Changes of the API belong to the [plugin repository](https://github.com/NampoinaRal/mada-commerce): the app only uses the MadaCommerce API (`madacommerce/v1`), never WooCommerce directly.
- Bugs can be fixed directly through a pull request, with a test that reproduces the bug.
- Security vulnerabilities must **not** be reported in public issues: follow [SECURITY.md](SECURITY.md).

## Developer Certificate of Origin (DCO)

Every commit must be signed off, which certifies that you wrote the code or have the right to submit it under the project licence ([DCO 1.1](https://developercertificate.org/)):

```bash
git commit -s -m "fix: keep the search when a page fails to load"
```

This adds a `Signed-off-by: Your Name <your@email>` line. Pull requests with unsigned commits cannot be merged. No copyright assignment is required: your contribution stays yours, licensed under the [Mozilla Public License 2.0](LICENSE).

## Workflow

1. Fork the repository and create a branch from `main`: `feature/<topic>`, `fix/<topic>`, `docs/<topic>` or `chore/<topic>`.
2. Write the code and its tests.
3. Run the checks locally (see below).
4. Open a pull request describing the goal, the specification it relates to, the tests added, and the devices it was checked on.

`main` is protected: a pull request needs passing CI and a review before it is merged.

## Commit messages

Use [Conventional Commits](https://www.conventionalcommits.org/): `feat:`, `fix:`, `docs:`, `test:`, `refactor:`, `chore:`, `ci:`. Mark breaking changes with `!` and a `BREAKING CHANGE:` footer. One commit, one intention.

## Code conventions

- Dart follows the [Effective Dart](https://dart.dev/effective-dart) guidelines and the `flutter_lints` rules; code is formatted with `dart format`.
- The code lives in three layers under `lib/src/`: `presentation/` (screens, widgets, navigation), `application/` (operations and Riverpod state) and `data/` (API client, authentication, models). Screens never call the API directly.
- Material widgets come from `package:material_ui`, Cupertino ones from `package:cupertino_ui`.
- Code, comments and documentation are written in English.
- Every text shown to the member is in `lib/l10n/app_en.arb`, with its French translation in `app_fr.arb`. Never write a text in a widget.
- Screens stay usable on small phones with large text, and with a screen reader.
- Tokens are kept only in the secure storage of the system, and never written to logs.

## Running the checks

```bash
flutter pub get
dart format lib test
flutter analyze
flutter test
```

Check user-visible changes on an Android device or emulator, and on iOS when the change is specific to it.

A failing critical test (authentication, token renewal, secure storage, permissions, catalogue forms) blocks the merge.

## Releases

Maintainers publish a version by following the [release checklist](.github/release-checklist.md): a release branch that sets the version and dates the changelog, the automated and manual checks, then a signed tag `vX.Y.Z` on `main`. The release workflow then builds the app, signs it with the release key and publishes the APKs in GitHub Releases, with the version's section of `CHANGELOG.md` as notes (`tool/release-notes.sh X.Y.Z` prints them). It keeps the app bundle for Google Play as an artifact of the run.

### Release key

Release builds are signed with the MadaCommerce key, the one Google Play uses too, so that an APK from GitHub Releases and the Google Play version update each other. The key and its passwords never enter the repository:

- On a maintainer's computer, `android/key.properties` (ignored by Git) points to the key:

  ```properties
  storeFile=/absolute/path/to/madacommerce-release.jks
  storePassword=…
  keyAlias=madacommerce
  keyPassword=…
  ```

- In GitHub Actions, the release workflow writes this file from the secrets `ANDROID_KEYSTORE_BASE64` (the key, from `base64 -w0 madacommerce-release.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD`, and fails when one is missing.

Without `android/key.properties`, release builds are signed with the debug key, so that `flutter run --release` works for every contributor; such builds are never published.

## Changelog

Add a line to the `Unreleased` section of [CHANGELOG.md](CHANGELOG.md) for every user-visible change.

## Code of conduct

This project follows the [Contributor Covenant](CODE_OF_CONDUCT.md).

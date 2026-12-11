# Release checklist

Copy this checklist into the description of the release pull request, and tick each item before tagging. An item that cannot be checked is written down in the pull request with the reason.

## Versions

`version: X.Y.Z+N` in `pubspec.yaml`:

- `X.Y.Z` follows [SemVer](https://semver.org/spec/v2.0.0.html), `0.x` until the stable MVP. It is the version members see, and the tag `vX.Y.Z`.
- `N` is the Android version code. It goes up by one with every build sent to Google Play, a test track included, and never goes down: Google Play refuses a version code it has already received. The APKs of GitHub Releases share it, so that the two channels update each other.

## 1. Prepare the release branch

- [ ] Branch `chore/release-X.Y.Z` from an up-to-date `main`. No feature or fix is added to it: only what the release needs.
- [ ] `version: X.Y.Z+N` in `pubspec.yaml`, with `N` one more than the last build sent to Google Play.
- [ ] `CHANGELOG.md`: the `Unreleased` section becomes `## [X.Y.Z] - YYYY-MM-DD`, with a new empty `Unreleased` section above it. It names the minimum version of the MadaCommerce plugin the app needs. `tool/release-notes.sh X.Y.Z` prints it: these are the published release notes.

## 2. Automated tests

- [ ] CI passes on the release pull request: format, analysis, tests, Android build.
- [ ] `tool/device_tests.sh` passes on an Android phone or emulator, against a test shop.

## 3. Manual checks

On a release build signed with the release key (`flutter build apk --release --split-per-abi`, with `android/key.properties`), installed over the previous version from GitHub Releases or Google Play, against a shop running the latest plugin.

- [ ] Sign in, and stay signed in after the access token expired (session renewal).
- [ ] Products: create and change a simple product and a product with variations; add images with the camera and from the phone.
- [ ] Categories, attributes and images of the shop.
- [ ] As Owner: settings and members. As Collaborator: catalogue only.
- [ ] Network errors: airplane mode during a change, then back online.
- [ ] The app in French and in English, with large text.
- [ ] After the update, the member is still signed in.
- [ ] Sign out.
- [ ] On iOS, when the app is distributed on iOS.

## 4. Publish

- [ ] Merge the release pull request.
- [ ] Tag the merge commit with a signed tag, and push it:

  ```bash
  git checkout main && git pull
  git tag -s vX.Y.Z -m "MadaCommerce app X.Y.Z"
  git push origin vX.Y.Z
  ```

- [ ] The release workflow checks the version, runs the tests, builds and signs the app, and publishes the GitHub release with the APKs, their checksums and the changelog section as notes. Check the release page.
- [ ] Download the app bundle `madacommerce-X.Y.Z.aab` from the artifacts of the workflow run (kept 90 days) and upload it to the Google Play track of the release: closed test until 1.0.0, then production. Paste the release notes, shortened if needed (500 characters per language).
- [ ] Install the published APK on a phone, and the Google Play version once it is reviewed.

# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Flutter project for Android and iOS (`io.github.nampoinaral.madacommerce`), organised in presentation, application and data layers, with Riverpod and `go_router`.
- Welcome screen, in English and French: the app uses the language of the device when it is translated, and French otherwise.
- MadaCommerce API client: `data` / `meta` envelope, pages of collections, ETag and `If-Match`, stable error codes with the errors by field, `Retry-After`, network failures and timeouts, and one automatic renewal of an expired access token before the request is sent again.
- Shop address of the seller: `https://` added when missing, HTTP refused except for a development computer in debug builds.
- Discovery of the API of a shop from its address, through the root WordPress announces, with or without pretty permalinks, and detection of a site without WordPress or without MadaCommerce.
- Messages of the app for network failures, timeouts, unexpected answers, too many attempts, configuration problems, conflicts and server errors; the API's own message for the other errors.
- Continuous integration: formatting, analysis, tests and Android build.

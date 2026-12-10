# MadaCommerce app

Mobile app of [MadaCommerce](https://github.com/NampoinaRal/mada-commerce), the WordPress plugin that turns a WooCommerce site into a product catalogue with a contact cart for Malagasy merchants.

The app lets the members of a shop manage its catalogue from their phone. It talks only to the MadaCommerce REST API (`madacommerce/v1`) of the shop, never to WooCommerce directly.

- **Owners** manage the catalogue, the shop settings, the members and the invitations.
- **Collaborators** manage the catalogue: products, variations, categories, attributes and images.

A WordPress administrator without one of these roles cannot use the app.

> **Status:** in development (`0.x`). This version is the foundation of the app: signing in and the catalogue screens come next.

## Requirements

- A WordPress site with WooCommerce and the MadaCommerce plugin, reached over HTTPS.
- Android, the priority platform, or iOS, at the minimum versions of the Flutter release used (see below).
- Flutter 3.50.2 (Dart 3.14.2) to build the app.

## Languages

The app is written in English and translated into French. It uses the language of the device when it is translated, and French otherwise. Messages written by the shop's server are shown in the language of the member's WordPress account.

## Architecture

The code is organised in three layers, under `lib/src/`:

| Layer | Folder | Holds |
|---|---|---|
| Presentation | `presentation/` | Screens, widgets, navigation (`go_router`) |
| Application | `application/` | Operations and state, with Riverpod |
| Data | `data/` | MadaCommerce API client, authentication, models |

The API client (`data/api/`) follows the API contract: `data` / `meta` envelope, stable error codes, ETag and `If-Match` on changes, `Authorization: Bearer` with an automatic renewal of an expired access token, and the failures of the network. It finds the API of a shop from the address the seller types, with or without pretty permalinks, and refuses HTTP addresses: tokens never travel in clear. Debug builds accept HTTP for a shop on the development computer (`http://10.0.2.2` from the Android emulator).

## Development

```bash
flutter pub get       # also generates the translations from lib/l10n/*.arb
flutter run           # on a connected device or an emulator

dart format lib test
flutter analyze
flutter test
```

To try the app against a local shop, start the plugin's development site (`npm run env:start` in the plugin repository, port 8888) and use `http://10.0.2.2:8888` from the Android emulator in a debug build.

See [CONTRIBUTING.md](CONTRIBUTING.md) to propose a change.

## Licence

The app is distributed under the [Mozilla Public License 2.0](LICENSE). It is a separate program from the plugin, which is licensed under the GPL v2 or later: the MPL keeps changes to the app's code open while allowing its distribution on Google Play and the App Store.

WordPress, WooCommerce, WhatsApp and Messenger are trademarks of their respective owners.

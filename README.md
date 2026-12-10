# MadaCommerce app

Mobile app of [MadaCommerce](https://github.com/NampoinaRal/mada-commerce), the WordPress plugin that turns a WooCommerce site into a product catalogue with a contact cart for Malagasy merchants.

The app lets the members of a shop manage its catalogue from their phone. It talks only to the MadaCommerce REST API (`madacommerce/v1`) of the shop, never to WooCommerce directly.

- **Owners** manage the catalogue, the shop settings, the members and the invitations.
- **Collaborators** manage the catalogue: products, variations, categories, attributes and images.

A WordPress administrator without one of these roles cannot use the app.

> **Status:** in development (`0.x`). Members sign in, manage their sessions, and list, create and edit simple products. Variations, categories, attributes and images come next.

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

## Signing in and sessions

The member signs in with the address of their shop and the email address and password of their WordPress account. "Forgot your password?" opens the WordPress page of the shop in the browser.

Each device where a member signs in opens its own session on the shop:

- The access token (15 minutes) lives in memory only. It is renewed shortly before it expires, and when the shop refuses it, one renewal at a time.
- The refresh token (30 days, replaced at each renewal) is kept in the secure storage of the system: Android Keystore, iOS Keychain. It stays on the device: Android backups are off for the app, and the Keychain entry is not synchronised.
- At launch, the stored session is opened again, which also gives the current role of the member. When the shop cannot be reached, the app offers to try again.
- When the shop ends the session (closed from another device, password changed, access removed or deactivated), the app returns to the sign-in form and tells why.
- "My sessions" lists the devices where the member is signed in, and closes one of them or all the others.
- Signing out closes the session on the shop. When the shop cannot be reached, the app offers to sign out on the phone only.

## Products

Owners and Collaborators manage the products of the shop:

- The list shows the price, drafts and products changed outside MadaCommerce. It searches by name or reference, filters published products and drafts, sorts by last change or name, and loads the next products while scrolling.
- A new product is a simple product, created as a draft. Its price is a whole number of ariary, or "on request" when no price is shown.
- Changes are sent with the ETag of the product: when it was changed on another device in the meantime, the app offers to reload it. Leaving a form with unsaved changes asks first.
- Variable products, and products changed outside MadaCommerce, are shown without being editable, with the reasons, and can be moved to the trash.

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

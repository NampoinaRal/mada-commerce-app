# MadaCommerce app

Mobile app of [MadaCommerce](https://github.com/NampoinaRal/mada-commerce), the WordPress plugin that turns a WooCommerce site into a product catalogue with a contact cart for Malagasy merchants.

The app lets the members of a shop manage its catalogue from their phone. It talks only to the MadaCommerce REST API (`madacommerce/v1`) of the shop, never to WooCommerce directly.

- **Owners** manage the catalogue, the shop settings, the members and the invitations.
- **Collaborators** manage the catalogue: products, variations, categories, attributes and images.

A WordPress administrator without one of these roles cannot use the app.

> **Status:** in development (`0.x`). Members sign in, manage their sessions and manage the catalogue: products with or without variations, categories, attributes and images. Owners also manage the settings of the shop, its members and the invitations.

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

The API client (`data/api/`) follows the API contract: `data` / `meta` envelope, stable error codes, ETag and `If-Match` on changes, `Authorization: Bearer` with an automatic renewal of an expired access token, and the failures of the network. It finds the API of a shop from the address the seller types, with or without pretty permalinks, and refuses HTTP addresses: tokens never travel in clear. Debug builds accept HTTP for a shop on the development computer (`http://localhost`, forwarded to the device with `adb reverse`).

## Signing in and sessions

The member signs in with the address of their shop and the email address and password of their WordPress account. "Forgot your password?" opens the WordPress page of the shop in the browser.

Each device where a member signs in opens its own session on the shop:

- The access token (15 minutes) lives in memory only. It is renewed shortly before it expires, and when the shop refuses it, one renewal at a time.
- The refresh token (30 days, replaced at each renewal) is kept in the secure storage of the system: Android Keystore, iOS Keychain. It stays on the device: Android backups are off for the app, and the Keychain entry is not synchronised.
- At launch, the stored session is opened again, which also gives the current role of the member. When the shop cannot be reached, the app offers to try again.
- When the shop ends the session (closed from another device, password changed, access removed or deactivated), the app returns to the sign-in form and tells why.
- "My sessions" lists the devices where the member is signed in, and closes one of them or all the others.
- Signing out closes the session on the shop. When the shop cannot be reached, the app offers to sign out on the phone only.

## Catalogue

Owners and Collaborators manage the catalogue of the shop:

- The product list shows the price, drafts and products changed outside MadaCommerce. It searches by name or reference, filters published products and drafts, sorts by last change or name, and loads the next products while scrolling.
- A product is simple or has variations; the type is chosen when it is created. A simple product has a price, a whole number of ariary, or is "on request". A product with variations takes its variations from its attributes, and each variation has its own price, on request or not, and reference. Such a product is published once it has a valid variation.
- A product has categories and attributes: global attributes of the shop with some of their values, or attributes of this product only. Each attribute can be hidden on the product page, and, for a product with variations, used for the variations.
- The categories of the shop form a tree, and the global attributes have their values. Both are created, renamed and deleted from the app; the shop refuses to delete those still in use.
- A product has a main image and a gallery, in the order of its page; a long press moves a gallery photo. A variation and a category can have an image. Each image is taken with the camera, chosen from the phone, or chosen among the images of the shop. Photos are reduced to 2048 pixels on their longer side before they are sent, and the shop accepts JPEG, PNG and WebP up to 10 MB.
- "Images" lists the images of the shop, the newest first, to add one or delete one; the shop refuses to delete an image still in use.
- Changes are sent with the ETag of what was read: when it changed on another device in the meantime, the app offers to reload it. Leaving a product form with unsaved changes asks first.
- Products changed outside MadaCommerce are shown without being editable, with the reasons, and can be moved to the trash.

## Settings and members

Owners also manage the shop, as in WordPress Admin; Collaborators do not see these screens:

- "Shop settings": the name of the shop, and the channels buyers send their cart on: a WhatsApp number in international format and a Messenger link, each turned on or off. The shop keeps the number in digits only, and the app shows it as kept. Leaving the form with unsaved changes asks first.
- "Members": the members of the shop, searched by name or email, with their role and status. An Owner makes a member Owner or Collaborator, deactivates or reactivates them, or removes their access; each change is confirmed. A deactivated member, or one whose access is removed, is signed out of the app at once. Nobody changes their own role, status or access, and the shop keeps at least one active Owner.
- "Invitations": an Owner invites an email address as a Collaborator; the person receives a link valid for seven days. An invitation waiting for an answer, or expired, can be sent again, with a new link, or cancelled. The app tells when the site could not send the email.

## Privacy

The app talks only to the shop the member signs in to, and sends nothing to the publisher or to any other company: no advertising, analytics or tracking. See the [privacy policy](PRIVACY.md) ([en français](PRIVACY.fr.md)). The Google Play setup, store listing and Data safety answers are in [docs/google-play.md](docs/google-play.md).

## Development

```bash
flutter pub get       # also generates the translations from lib/l10n/*.arb
flutter run           # on a connected device or an emulator

dart format lib test
flutter analyze
flutter test
```

To try the app against a local shop, start the plugin's development site (`npm run env:start` in the plugin repository, port 8888), forward its port to the emulator or the phone with `adb reverse tcp:8888 tcp:8888`, and sign in with `http://localhost:8888` in a debug build. The app reaches the API at the address WordPress announces, built from the site's own address: through `http://10.0.2.2:8888`, the emulator would be sent to `localhost`, which is the emulator itself.

### Device tests

`integration_test/smoke_test.dart` runs the main path of the app on an Android emulator or phone, against a real shop. It signs in, relaunches the app to reopen the session from the Android Keystore, then creates a category, an attribute with two values, and a product with a main image and a gallery photo and a variation, which it publishes. The image is drawn by the test and sent to the shop, since a test cannot drive the camera or the photos of the phone; the test waits until it loads back from the shop. Then it opens the images of the shop, the settings without changing them and the members, where it sends an invitation to an `@example.com` address and cancels it, then the sessions, and signs out, taking screenshots in `build/device-screenshots/` along the way. It runs in the language of the device, taking its texts from the app's translations, and types as a member does: it taps a field, types, then closes the keyboard. When it fails, it prints the texts of the screen and takes a screenshot of it. Run it on a test shop, with an Owner account:

```bash
MADACOMMERCE_SITE=http://localhost:8889 \
MADACOMMERCE_EMAIL=owner@example.com \
MADACOMMERCE_PASSWORD=... \
tool/device_tests.sh [device-id]
```

The script forwards the port of a `localhost` shop to the device. Port 8889 is the plugin's tests site (`tests-cli` in wp-env), where an Owner is created with `wp user create` and the `_madacommerce_role` and `_madacommerce_status` user meta (`owner`, `active`).

The emulator needs about 2.5 GB of free memory for Android 16. When its software graphics crash (`-gpu swiftshader_indirect` or `guest`), start it with the computer's graphics: `emulator -avd <name> -no-window -gpu host`.

See [CONTRIBUTING.md](CONTRIBUTING.md) to propose a change.

## Licence

The app is distributed under the [Mozilla Public License 2.0](LICENSE). It is a separate program from the plugin, which is licensed under the GPL v2 or later: the MPL keeps changes to the app's code open while allowing its distribution on Google Play and the App Store.

WordPress, WooCommerce, WhatsApp and Messenger are trademarks of their respective owners.

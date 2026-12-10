# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Products: list with the price and the state of each product, search by name or reference, filters for published products and drafts, sorting by last change or name, and the next products loaded while scrolling.
- Creation and change of simple products: name, publication, fixed price in ariary or price on request, reference, short description and description. Fields are checked before sending, and the errors of the shop are shown next to their field.
- Changes are sent with the ETag of the product: a product changed on another device in the meantime is offered for reloading. Leaving a form with unsaved changes asks first.
- Variable products and products changed outside MadaCommerce are shown read-only, with the reasons, and can be moved to the trash; a published product opens on the shop.

- Sign-in with the address of the shop, the email address and the password, with "Forgot your password?" opening the WordPress page of the shop. Messages tell a wrong password (without telling whether the account exists), an account that is not a member, a deactivated access, an address in clear, a site without WordPress or without MadaCommerce, and too many attempts.
- Session of the device: the access token in memory, renewed before it expires and when the shop refuses it, one renewal at a time; the refresh token in the Android Keystore or iOS Keychain, on this device only (Android backups off). The new refresh token is stored before the new access token is used.
- At launch, the stored session opens again with the current role of the member; when the shop cannot be reached, the app offers to try again or to sign out.
- When the shop ends the session (closed from another device, password changed, access removed or deactivated, reused token), the app returns to the sign-in form, tells why and keeps the address of the shop.
- Home of the member with their name and role, the products for members who manage the catalogue, and navigation that follows the signed-in state.
- "My sessions": the devices where the member is signed in, the closing of one session or of all the others, each confirmed.
- Sign-out, which closes the session on the shop; when the shop cannot be reached, the app offers to sign out on the phone only.

- Flutter project for Android and iOS (`io.github.nampoinaral.madacommerce`), organised in presentation, application and data layers, with Riverpod and `go_router`.
- English and French: the app uses the language of the device when it is translated, and French otherwise.
- MadaCommerce API client: `data` / `meta` envelope, pages of collections, ETag and `If-Match`, stable error codes with the errors by field, `Retry-After`, network failures and timeouts, and one automatic renewal of an expired access token before the request is sent again.
- Shop address of the seller: `https://` added when missing, HTTP refused except for a development computer in debug builds.
- Discovery of the API of a shop from its address, through the root WordPress announces, with or without pretty permalinks, and detection of a site without WordPress or without MadaCommerce.
- Messages of the app for network failures, timeouts, unexpected answers, too many attempts, configuration problems, conflicts and server errors; the API's own message for the other errors.
- Continuous integration: formatting, analysis, tests and Android build.

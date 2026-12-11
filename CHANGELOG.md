# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- New products are published by default: saving a product puts it on the shop. A new product with variations stays a draft until its first valid variation, then the shop publishes it, unless the member switched "Published" off. Needs the MadaCommerce plugin with the same change.
- Settings of the shop, for Owners: its name, and the WhatsApp number and Messenger link buyers send their cart to, each turned on or off. A warning shows when no channel is on.
- Members, for Owners: the members with their role and status, a search by name or email, and the change of role, the deactivation, the reactivation and the removal of access, each confirmed. Invitations: an email address is invited as a Collaborator, and an invitation is sent again or cancelled; the app tells when the site could not send the email. The refusals of the shop (last active Owner, own access, address already a member or already invited) are explained in the app.

- Images: a main image and a gallery for each product, in the order of its page, and an image for each variation and category. An image is taken with the camera, chosen from the phone, or chosen among the images of the shop; photos are reduced before they are sent. The products and variations are listed with their image.
- "Images" for members who manage the media: the images of the shop, the newest first, with the addition of a photo and the deletion of an image, which the shop refuses while it is in use. The messages of the shop for an image too large or of a refused type are shown in the app.

- Products with variations: the type is chosen when the product is created. Their variations are listed with their price and whether they are valid, with the reasons otherwise, and are added, changed and deleted on their own screen: a value for each attribute used for variations (or any value), a price in ariary or on request, and a reference. The product is published once it has a valid variation.
- Categories and attributes of a product: the categories are chosen in the tree of the shop, where a new one can be created; the attributes are global attributes with some of their values, a new value can be added on the way, or attributes of this product only. Each can be hidden on the product page and, for a product with variations, used for the variations.
- Categories of the shop, as a tree: creation, renaming, moving under another category and deletion. Attributes of the shop and their values: creation, renaming, identifier, order of the values, a page per value, and deletion. The shop refuses to delete what is still used, and the app shows its reason.

- Products: list with the price and the state of each product, search by name or reference, filters for published products and drafts, sorting by last change or name, and the next products loaded while scrolling.
- Creation and change of simple products: name, publication, fixed price in ariary or price on request, reference, short description and description. Fields are checked before sending, and the errors of the shop are shown next to their field.
- Changes are sent with the ETag of the product: a product changed on another device in the meantime is offered for reloading. Leaving a form with unsaved changes asks first.
- Products changed outside MadaCommerce are shown read-only, with the reasons, and can be moved to the trash; a published product opens on the shop.

- Sign-in with the address of the shop, the email address and the password, with "Forgot your password?" opening the WordPress page of the shop. Messages tell a wrong password (without telling whether the account exists), an account that is not a member, a deactivated access, an address in clear, a site without WordPress or without MadaCommerce, and too many attempts.
- Session of the device: the access token in memory, renewed before it expires and when the shop refuses it, one renewal at a time; the refresh token in the Android Keystore or iOS Keychain, on this device only (Android backups off). The new refresh token is stored before the new access token is used.
- At launch, the stored session opens again with the current role of the member; when the shop cannot be reached, the app offers to try again or to sign out.
- When the shop ends the session (closed from another device, password changed, access removed or deactivated, reused token), the app returns to the sign-in form, tells why and keeps the address of the shop.
- Home of the member with their name and role, the products, categories and attributes for members who manage the catalogue, and navigation that follows the signed-in state.
- The main button of each form is at the bottom of the screen, where it fits any text size. A message replaces the previous one instead of waiting behind it.
- "My sessions": the devices where the member is signed in, the closing of one session or of all the others, each confirmed.
- Sign-out, which closes the session on the shop; when the shop cannot be reached, the app offers to sign out on the phone only.

- Flutter project for Android and iOS (`io.github.nampoinaral.madacommerce`), organised in presentation, application and data layers, with Riverpod and `go_router`.
- English and French: the app uses the language of the device when it is translated, and French otherwise.
- MadaCommerce API client: `data` / `meta` envelope, pages of collections, ETag and `If-Match`, stable error codes with the errors by field, `Retry-After`, network failures and timeouts, and one automatic renewal of an expired access token before the request is sent again.
- Shop address of the seller: `https://` added when missing, HTTP refused except for a development computer in debug builds.
- Discovery of the API of a shop from its address, through the root WordPress announces, with or without pretty permalinks, and detection of a site without WordPress or without MadaCommerce.
- Messages of the app for network failures, timeouts, unexpected answers, too many attempts, configuration problems, conflicts and server errors; the API's own message for the other errors.
- Continuous integration: formatting, analysis, tests and Android build.

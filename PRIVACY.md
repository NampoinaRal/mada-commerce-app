# Privacy policy of the MadaCommerce app

*Last updated: 11 December 2026.* [Version française](PRIVACY.fr.md)

The MadaCommerce app lets the members of a shop manage its catalogue from their phone. It is published by Nampoina Razafindralaisa as open source software, under the [Mozilla Public License 2.0](LICENSE).

**In short:** the app talks only to the shop you sign in to. It sends nothing to the publisher of the app or to any other company. It has no advertising, no analytics and no tracking.

## The shop is in charge of your data

The app works with a shop: a WordPress site with WooCommerce and the MadaCommerce plugin, run by a merchant on their own hosting. Everything you enter in the app goes to that site, and is kept there under the responsibility of the shop's owner, according to their own privacy policy. The publisher of the app has no access to it.

## What the app handles

| Data | Why | Where it goes |
|---|---|---|
| Address of the shop | To reach the shop. | Kept on the phone, so that the next sign-in offers it again. |
| Email address and password of your account | To sign in. | Sent to the shop when you sign in, over HTTPS. The password is never stored on the phone. |
| Model of the phone, such as "Samsung SM-A515F" | So that you recognise this phone in the list of your sessions. | Sent to the shop when you sign in. |
| Session tokens, your name, email address and role in the shop | To keep you signed in. | Kept on the phone in the secure storage of the system (Android Keystore, iOS Keychain), for this phone only. They are deleted when you sign out. |
| Products, categories, attributes, settings of the shop, members and invitations | To manage the shop. | Sent to and read from the shop. Members and invitations are only shown to Owners. |
| Photos | To add images to products, variations and categories. | Sent to the shop, after being reduced, only when you choose a photo or take one. |

The app connects only over HTTPS: it refuses a shop address in clear (HTTP), so that your password and sessions never travel unencrypted.

Phone backups are turned off for the app: your session is not copied to another phone.

## Permissions

- **Internet**, to reach the shop.
- **Camera and photos**: when you choose to take a photo or pick one, the app opens the camera or the photo picker of the system, and receives only the photo you take or choose. It does not browse your photos.

A photo keeps the information your camera recorded in it, such as the date, and the place when location is turned on in the camera settings. Turn it off there if you do not want the place published with your product images.

## What the app does not do

- It does not send any data to the publisher of the app, or to any other company.
- It contains no advertising, analytics, crash reporting or tracking library.
- It does not sell or share data.
- It creates no account: accounts are created by the shop, on the website.

## Your rights

Your account and the data of the shop are on the shop's website. To see, correct or delete them, contact the owner of the shop. Signing out deletes what the app kept on the phone, except the address of the shop; uninstalling the app deletes everything.

## Children

The app is meant for merchants and their collaborators. It is not intended for children.

## Changes

Changes to this policy are published on this page, with a new date. Its history is public in the repository.

## Contact

For a question about this policy, open an issue in the [app repository](https://github.com/NampoinaRal/mada-commerce-app/issues), or write to the email address shown on the app's Google Play page. To report a security vulnerability, follow [SECURITY.md](SECURITY.md).

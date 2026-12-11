# Google Play

How the app is set up in the Google Play Console. The answers below follow what the app does: change them together with [PRIVACY.md](../PRIVACY.md) when that changes.

## Store listing

The texts are in [`fastlane/metadata/android/`](../fastlane/metadata/android/), one folder per language: `fr-FR` (default language) and `en-US`. Paste them in **Grow users → Store presence → Main store listing**, or upload them with `fastlane supply`.

| File | Play Console field | Limit |
|---|---|---|
| `title.txt` | App name | 30 characters |
| `short_description.txt` | Short description | 80 characters |
| `full_description.txt` | Full description | 4,000 characters |

Graphics, also stored under `fastlane/metadata/android/<language>/images/` once made:

- App icon: 512 × 512 PNG (`icon.png`).
- Feature graphic: 1024 × 500 PNG or JPEG (`featureGraphic.png`).
- Phone screenshots: 2 to 8, 1080 × 1920 or larger (`phoneScreenshots/`), taken on a demo shop with realistic Malagasy products.

**Category:** Business. **Tags:** catalogue, small business.

**Contact details:** an email address the publisher reads, shown publicly on the Play page; a website when the public website exists.

## Privacy policy

URL: `https://github.com/NampoinaRal/mada-commerce-app/blob/main/PRIVACY.md` (it links to the French version), until the public website hosts it.

## App content

| Section | Answer |
|---|---|
| App access | All functionality needs an account: give the reviewers the address of a demo shop and the email and password of an Owner account on it. Keep that account on a test shop with demo data only, and never write its password in the repository. |
| Ads | No ads. |
| Content rating | Category "Utility, Productivity, Communication, or Other". No violence, sexual content, profanity, drugs or gambling. Users do not interact with each other in the app, share no location and buy nothing in it. Expected rating: Everyone / PEGI 3. |
| Target audience | 18 and over. Not designed for children. |
| News app | No. |
| Government app | No. |
| Financial features | None. |
| Health | None. |
| Data safety | See below. |

## Data safety

Google counts as "collected" any data the app sends off the phone, even to a server the user chooses. The app sends data only to the member's shop, so it is declared as collected, for app functionality, and never shared.

General questions:

- Does the app collect or share user data? **Yes.**
- Is all data encrypted in transit? **Yes**: the app refuses HTTP shop addresses.
- Account creation: **the app does not allow users to create an account.** Accounts are created by the shop, on its website.
- Deletion of data: the data is on the merchant's shop, under the responsibility of its owner; the policy tells members to ask the owner. Signing out deletes the data the app kept on the phone.

Data types, all **collected, not shared, required, for app functionality** (and account management where noted), and **not processed ephemerally**, since the shop keeps them:

| Google category | Data type | What it is |
|---|---|---|
| Personal info | Email address | Sign-in; the member's own email, and the emails Owners invite. Also account management. |
| Personal info | Name | Names of the members, shown to Owners. Also account management. |
| Photos and videos | Photos | Product, variation and category images the member chooses or takes. |
| App activity | Other user-generated content | Products, categories, attributes and shop settings. |
| Device or other IDs | — | Not collected. The model name sent at sign-in is not an identifier. |

Not collected: location, financial info, health, messages, contacts, calendar, audio, files, web history, app interactions, crash logs, diagnostics, advertising ID.

The password is sent to the shop to sign in and never kept by the app; it is part of the sign-in, not a separate data type.

## App signing

Play App Signing uses the MadaCommerce release key, uploaded with "Use a different key" before the first app bundle, so that the APKs of GitHub Releases and the Play version update each other. See [CONTRIBUTING.md](../CONTRIBUTING.md#releases).

## Tracks

- **Closed testing** until 1.0.0, with the pilot merchants and their teams. A new personal developer account needs at least 12 testers opted in for 14 days in a row before it can apply for production.
- **Production** from 1.0.0.

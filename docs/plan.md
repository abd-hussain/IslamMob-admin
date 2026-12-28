# Admin panel: first version

**Panel changes reach nobody** yet: no hosted backend, no app using it.

## Firebase by hand, while 2.1.0 lives

2.1.0 reads only Firebase (live):
- `version/android`, `version/ios`: `latestVersion`, `minSupportedVersion`. Three single digits (`2.1.0`), written only once stores show that version. Minimum never above latest or store version.
- `quran_prints`: never replace a live copy's PDF or page lists, or upload over files. Add a new ID; hide the old.
- Add only copies that passed review, starting `hidden: true`; after checking your typing, set `false`. `hidden` is `true`/`false`, pages are numbers: one wrong type empties 2.1.0's whole list.
- Remove, rename or move nothing.

The panel repeats this after saving, publishing or hiding.

## Sign-in and every page

- **Proposed, waits for the founder** (team's decision list shows yes, 28 December): one admin, email and password, made by `./scripts.sh create-admin`.
- The token expires after 8 hours. A 401 returns to sign-in: "Please sign in again", keeping typed input. Reload signs out.
- At sign-in: 401 wrong email or password; 429 wait 15 minutes; 503 no account yet.
- **DEVELOPMENT** or **PRODUCTION** bar, also named in confirmations. Missing setting or `/health` mismatch blocks sign-in. Release builds require `https`.
- Loading, empty, error (Retry) states; failed saves keep input. Laptop first; Arabic right-to-left.
- `PUT`, hide and delete take no `revision`: the panel reads again first, and stops if the record changed.

## Page 1: App settings

Per platform: **latest** (suggests updating), **minimum** (forces it).

- First values: the backend's import from Firebase. If `null`: "Not filled in yet", empty boxes, nothing guessed; no update popup.
- Three single digits; minimum not above latest. Enter latest only once the store shows it.
- Saving confirms old → new.
- A higher or first minimum asks: "Is this version in the store? Everyone below it must update." The founder types it, sent as `confirm_min_supported_version`.

## Page 2: Quran copies

List: name, ID, language, size, state (`draft`, `checked`, `published`, `hidden`), review. Each opens with preview, PDF and pages. Empty: "No Quran copies yet".

- **Add:** upload preview (jpg, png, webp) and PDF, then save all eight fields: name (≤100), description (≤500), language (`ar`/`en`), both files, surah and juz page lists (pasted JSON), position (1–1000).
- **ID:** 3–40 of `a-z 0-9 _ -`, starting with letter or digit; refused if listed. Imported IDs stay.
- **Pages:** keys `quranSorahName1`–`quranSorahName114` and `1`–`30`; whole numbers from 1, never going back.
- **Edit:** never published: any change except position returns it to draft. Published or hidden: only position (published asks first).
- **Review:** the Islamic Reviewer checks the whole copy. **Proposed, waits for the founder** (list shows yes, 28 December): the founder records `result` (`passed`/`failed`), date, note (no names), sent with `revision`. Only `passed` makes it checked.
- Unreviewed imported published copies take one; `failed` hides them, so ask first. Other published copies: none.
- **Publish:** checked, or hidden with passed review. Confirm: phones will see it.
- **409 on review or publish** (old `revision`): "This copy has changed", load again, save nothing.
- **Hide:** confirm; downloads stay on phones. Warn if it is the last published copy.
- **Delete:** only never-published copies (`draft`, `checked`), after confirmation.

## Routes (only `/health` is built)

`GET /health`; `POST /v1/admin/login`, `/v1/admin/logout`; `GET /v1/admin/app-settings`, `PUT …/{platform}`; `GET /v1/admin/mushafs`; `PUT`, `DELETE …/mushafs/{id}`; `POST …/{id}/review`, `/publish`, `/hide`; `POST /v1/admin/files`.

Other errors show `detail`.

## Build order

1. Remove the default environment (`environment-change.md`); bar, sign-in.
2. App settings.
3. Quran copies.
4. One command starts it on port 8100.

Fake-API widget tests cover these rules. New packages: `http`, `web`.

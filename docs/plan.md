# Admin panel: first version

**Changes reach nobody yet:** the server has only `/health`.

## Sign-in (decided)

Only you: email and password made on the Mac (`./scripts.sh create-admin`). `POST /v1/admin/login` (`email`, `password`), `/logout`. Token in memory, 8 hours, server-checked.

## Every page

- Bad settings block the panel; the environment always shows.
- **Recheck `GET /health` at sign-in and before every change.** No answer or wrong environment: send nothing, block.
- Loading, empty, error (Retry). Laptop first, Arabic right-to-left.
- **Failed saves keep input**, also through sign-in again (401). No answer: load again, it may have saved.
- 422: show field and `msg`, never `input` or `ctx` (may repeat a password). Sign-in: 401 wrong email or password, 429 wait 15 minutes, 503 no account.
- 409: load again. New `revision` (settings: `updated_at`): look again; otherwise show `detail`.
- `PUT`, hide and delete take no `revision`: read first, stop if changed.

## Page 1: App settings

`GET /v1/admin/app-settings`; `PUT …/{platform}`: `latest_version`, `min_supported_version`.

- iOS, Android; `null`: "Not filled in yet".
- Three single digits; minimum not above latest. Latest only once stores show it.
- Saving confirms old → new.
- **Forced update** (first or higher minimum; `api.md` §3, §5) asks: "Is this version in the store? Everyone below it must update." You type the version, sent as `confirm_min_supported_version`.

## Page 2: Quran copies

`GET /v1/admin/mushafs`; empty: "No Quran copies yet".

**Columns:** position, preview, name, ID, language, state, review (result, date), updated.

**States:** `draft`: edit, review, delete. `checked`: also publish. `published`: move (`position`), hide. `hidden`: move, review, republish.

**Publish or republish only after a `passed` review** (`POST …/{id}/publish`, `revision`).

**Confirmations** name copy and environment:

- Publish/republish: "Apps reading this server show it to everyone. File, pages and texts can never change; it can't be deleted."
- Delete (`DELETE …/{id}`, never published): "Removed for good; uploaded files stay."
- Hide (`POST …/{id}/hide`): "Downloads stay on phones." Last published: "Apps show no Quran copies."
- Moving a published copy asks first: "Everyone's order changes."

**Add or edit:**

- `POST /v1/admin/files`: PDF, or JPEG/PNG/WebP preview. The answer's `name` fills `pdf_file` or `preview_file`.
- `PUT /v1/admin/mushafs/{id}`, all eight: `name`, `description`, `language` (`ar`/`en`), `preview_file`, `pdf_file`, `sorah_to_page_numbers`, `juz_to_page_numbers`, `position` (1–1000).
- **Page lists are pasted JSON:** keys `quranSorahName1`–`quranSorahName114` and `1`–`30`; whole pages from 1, never going back.
- New ID: 3–40 of `a-z 0-9 _ -`, starting with letter or digit; refused if listed.
- Imported empty description or preview may stay.
- Before publication, any change except `position` removes the review.

**Review** (you record the Islamic Reviewer's whole-copy check): `POST …/{id}/review`: `revision`, `result`, `date`, `note` (no names). First check 114 surah and 30 juz starts, counting PDF pages from 1.

Hide a published copy before reviewing. Exception: imported, never reviewed. There `failed` hides it: ask first, then hide in Firebase.

**Awaiting backend:** you decided phones remove a wrong copy and require the corrected one; `api.md` §9 proposes warning.

## Firebase by hand, while 2.1.0 is used

- Releases: once in stores, match `latestVersion`, `minSupportedVersion` (`version/ios`, `version/android`) to the server. Firebase never warns about forced updates.
- Add reviewed copies to `quran_prints` (fields: `api.md` §2). `fieldName` = server `id`. Pages are numbers; `hidden` is `true`/`false`, `true` until typing is checked.
- **One wrong type empties 2.1.0's whole list**, even in a hidden document.
- Never remove, rename, move or overwrite. Corrections get new IDs; hide old ones.
- Run the comparison script (not built).

The panel shows these reminders after changes.

## Build order

Stop loading from Google; sign-in; settings; Quran copies; start command (port 8100). Fake-API tests. Backend must let browsers call `/health`.

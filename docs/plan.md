# Admin panel: first version

**Panel changes reach nobody** until the backend is hosted and a new app uses it. **Version 2.1.0 reads only Firebase**, so the founder updates it by hand in the Firebase console (live, no test copy):
- `version` → `android`/`ios`: `latestVersion`, `minSupportedVersion`.
- `quran_prints` and files: only checked copies, same ID, page numbers typed as numbers. Set `hidden` to hide.

The panel repeats this after saving, publishing or hiding.

## Sign-in and every page

- One admin, the founder: email and password (to be confirmed), created by a backend command. No sign-up or reset page.
- The server checks every request and limits wrong tries. Reloading signs out.
- A **DEVELOPMENT** or **PRODUCTION** bar. A missing setting or mismatch with `/health` blocks the panel.
- Loading, empty and error (Retry) states. Failed saves keep input. Laptop first; Arabic right-to-left.

## Page 1: App update settings

Android and iPhone: **latest** version (suggests updating) and **minimum** (blocks older apps).

- Form `0.0.0`, one digit each; minimum cannot exceed latest.
- Saving confirms old → new and who is affected. Raising the minimum also requires typing it: it must already be in the store.
- A value changed since the page opened is not overwritten.

## Page 2: Quran copies

A table: name, language, size, state (**draft, checked, published, hidden**).

- **Add:** ID, name, description, language (`ar` or `en`), preview image, PDF, surah and juz start pages (pasted JSON, shown as a table).
- **ID:** 3–40 of `a-z 0-9 _ -`, unique; phones use it as the file name. Imported IDs stay.
- **Page numbers**, validated by the server at save, check and publish:
  - exactly `quranSorahName1`…`quranSorahName114` and juz `1`…`30`;
  - whole numbers within the PDF's pages;
  - in order: surahs never go back; each juz starts after the last.
- **Check:** this is religious content, so the Islamic Reviewer checks the whole record (ID, texts, language, image, PDF, page numbers). The founder records result and date (to be confirmed). Any change returns it to draft.
- **Publish:** only a checked, unchanged record, after confirmation.
- **Locked:** editing, uploading to or deleting a published or hidden copy gets 409. Any correction is a new copy with a new ID.
- **Hide:** confirms first; phones keep their download. The last published copy cannot be hidden.
- **Republish:** hidden copies, after confirmation and with a recorded check (recordable while hidden; imported ones need it).
- **Delete:** never-published drafts, after confirmation.

## Routes needed in the backend's `docs/api.md`

Only `/health` is built. Other `/admin` routes need the login token.

- `GET /health`: environment
- `POST /admin/login`, `/admin/logout`
- `GET /admin/settings/version`: versions and `revision`
- `PUT /admin/settings/version/{platform}`: old `revision` gets 409
- `GET`, `POST /admin/quran-prints`: list (with `revision`), create

Under `/admin/quran-prints/{id}`:
- `PATCH`, `DELETE`: edit, delete
- `PUT .../file`, `.../preview`: upload
- `GET .../download-link`: short-lived PDF link
- `POST .../review`: `revision`, date, note
- `POST .../publish`: `revision`; also republishes
- `POST .../hide`

The server enforces every rule above (bad page numbers: 422 listing errors), checks uploads (type, size, own file names), allows only the panel's address (development: `http://localhost:8100`) and logs changes.

**Import:** `hidden: true` copies arrive hidden, others published. Keep today's field names (`fieldName` is the ID). Report any breaking the page rules.

## Build order

1. Environment bar, sign in.
2. Update settings.
3. Quran copies.
4. One command starts the panel on port 8100 (server: 8000).

Widget tests use a fake API: mismatch, signed out, errors, conflicts, locked copies, confirmations. New packages: `http`, `web` (Dart team).

## Later

Editing religious text, app messages, more admins, production hosting (HTTPS).

# Admin panel: first version

Sign in, update settings, Quran copies. Nothing else.

**Not live yet.** Panel changes reach nobody until the backend is hosted and the app uses it. Version 2.1.0 keeps reading Firebase.

## Who signs in

The founder only: one admin account, email and password (to be confirmed), created by a backend command on the founder's Mac. No sign-up or reset page. The server checks every request and limits wrong tries. The token stays in memory only: reloading signs out.

## On every page

- A coloured bar: **DEVELOPMENT** or **PRODUCTION**.
- The panel compares its build with the server's `/health`. Any mismatch, missing value or missing address blocks the panel. There is no default environment.
- Loading, empty and error (with Retry) states. A failed save keeps what was typed.
- English; Arabic fields right-to-left; laptop first.

## Page 1: App update settings

For Android and iPhone separately: **latest version** (app suggests updating) and **minimum version** (older apps are blocked).

- Both required, exactly `0.0.0` form, one digit each: the app today compares other numbers wrongly (2.10.0 beats 3.0.0).
- Minimum cannot exceed latest. The server checks both rules.
- Saving shows old → new and who is affected. Raising the minimum also requires typing it, and warns: it must already be in the store.
- If the value changed since the page opened, nothing is overwritten.

## Page 2: Quran copies

A table: name, language, size, state (**draft, checked, published, hidden**).

- **Add:** ID, name, description, language, preview image, PDF, surah and juz page numbers (pasted as JSON, shown as a table). Upload shows progress.
- A new copy is a draft, invisible to users.
- **Check:** a Quran file is religious text. The founder downloads it for the Islamic Reviewer, then records the result and date (to be confirmed). The record is tied to that exact content; any change returns it to draft.
- **Publish:** only after the check, with a confirmation. The server enforces this.
- **Hide:** removes it from the list; phones that downloaded it keep it.
- A published PDF, ID or page numbers are never replaced: the app never downloads the same ID again. A correction is a new copy.
- **Delete:** only drafts never published.

## Routes needed in the backend's `docs/api.md`

Only `/health` exists. All `/admin` routes except login need the token.

| Route | Purpose |
|---|---|
| `GET /health` | server's environment |
| `POST /admin/login`, `POST /admin/logout` | token and expiry; end it |
| `GET /admin/settings/version` | both platforms: `latestVersion`, `minSupportedVersion`, `revision` |
| `PUT /admin/settings/version/{platform}` | save; old `revision` gives 409 |
| `GET /admin/quran-prints`, `POST /admin/quran-prints` | list; create draft |
| `PATCH /admin/quran-prints/{id}` | edit details |
| `PUT /admin/quran-prints/{id}/file`, `.../preview` | upload; return size and SHA-256 |
| `GET /admin/quran-prints/{id}/download-link` | short-lived link |
| `POST /admin/quran-prints/{id}/review` | SHA-256, date, note |
| `POST /admin/quran-prints/{id}/publish`, `.../hide` | publish checked, unchanged content; hide |
| `DELETE /admin/quran-prints/{id}` | never-published drafts |

Fields match today's app: `fieldName` (the ID), `name_referance`, `description`, `language`, `previewImage`, `attachmentLocation`, `addedPagesAttachmentLocation`, `juz2ToPageNumbers`, `sorahToPageNumbers`, `hidden`.

The backend also needs: state enforced on app routes; content checks on uploads (real PDF or image, size limit, server-chosen file names); CORS for the panel's exact address only (development: `http://localhost:8100`); a log of changes; existing copies imported as published.

## Build order

1. Environment bar and blocking, sign in.
2. Update settings.
3. Quran copies.
4. One command to start the panel on the founder's Mac.

Widget tests use a fake API: mismatch, signed out, errors, conflicts, confirmations. New packages: `http`, `web` (Dart team).

## Later

Editing religious text, app messages, more admins, production hosting (needs HTTPS).

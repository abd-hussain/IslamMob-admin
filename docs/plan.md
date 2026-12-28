# Admin panel: first version

**No app reads this server yet: 2.1.0 reads only Firebase.** Health, sign-in and settings are built; file and Quran routes aren't.

**Sign-in (decided):** only you, with an email and password made on the Mac (`./scripts.sh create-admin`). `POST /v1/admin/login`, `/logout`. Token in memory, 8 hours.

## Every page

- Environment always shown. Recheck `GET /health` before sign-in and every change; wrong or no answer blocks.
- **Every confirmation starts with [where]: environment and platform or copy** ("PRODUCTION · Android", "DEVELOPMENT · Name (ID)").
- Loading, empty, error (Retry). Laptop first, Arabic right-to-left.
- Failed saves keep input, also after signing in again (401). No answer: reload; it may have saved.
- Plain error messages: 422 field, 413/415 file, 401 password, 429 wait 15 minutes, 503 no account.
- 409 or changed record: reload. `PUT`, hide, delete take no `revision`: read first.

## Page 1: App settings

`GET /v1/admin/app-settings`; `PUT …/app-settings/{platform}`. iOS and Android; `null` shows "Not filled in yet".

- `latest_version` **suggests** an update; `min_supported_version` **forces** it.
- Three single digits; minimum never above latest or store version. Set latest once the store shows it.
- Save: "[where] Latest: old → new. Minimum: old → new."
- **Forced update** (first or higher minimum): "[where] Is 3.0.0 in the store? Everyone below it must update." You type the version, sent as `confirm_min_supported_version`.

## Page 2: Quran copies

`GET /v1/admin/mushafs`.

**Columns:** position, preview, name, ID, language, size (`pdf.size_bytes`), state, review, updated.

**Open a copy:** preview (`preview_url`), PDF (`pdf.url`), pages (`sorah_to_page_numbers`, `juz_to_page_numbers`); files via `GET /v1/files/{name}`.

**States:** `draft`: edit, review, delete. `checked`: also publish. `published`: move, hide. `hidden`: move, review, republish.

**(Re)publish only after a `passed` review** (`POST …/{id}/publish`).

**Confirmations:**

- Publish/republish: "[where] Apps reading this server show it to everyone. File, pages and texts can never change; it can't be deleted."
- Delete (`DELETE …/{id}`, never published): "[where] Removed for good; uploaded files stay."
- Hide (`POST …/{id}/hide`): "[where] Downloads stay on phones." Last one: "Apps show no Quran copies."
- Move published: "[where] Everyone's order changes."
- Failed review of a published import: "[where] This hides it." Then hide it in Firebase.

**Add or edit:**

- `POST /v1/admin/files` (PDF, or JPEG/PNG/WebP preview): its `name` fills `pdf_file` or `preview_file`.
- `PUT /v1/admin/mushafs/{id}`: `name`, `description`, `language` (`ar`/`en`), `preview_file`, `pdf_file`, both page lists, `position` (1–1000).
- Page lists are pasted JSON: keys `quranSorahName1`–`quranSorahName114` and `1`–`30`; whole pages from 1, never going back.
- New ID: unused, 3–40 of `a-z 0-9 _ -`, starting with letter or digit.
- Editing anything but `position` removes the review.

**Review:** you record the Islamic Reviewer's whole-copy check (`POST …/{id}/review`; no names). First check surah and juz starts, counting PDF pages from 1. Hide published copies first, except unreviewed imports.

**Not yet:** removing wrong copies from phones (your decision): no `api.md` fields (§9).

## Firebase by hand, while 2.1.0 is used

**Firebase is live. Never copy development test values or copies.**

- Once a release is in stores, set `latestVersion`, `minSupportedVersion` (`version/ios`, `version/android`) as in production. Three single digits; minimum never above latest or store version. Firebase never warns.
- Add only reviewed copies to `quran_prints` (`api.md` §2). `fieldName` = server `id`; page numbers as numbers; `hidden` `true` until typing is checked.
- One wrong type empties 2.1.0's whole list.
- Never remove, rename, move or overwrite. Corrections get new IDs; hide old ones.
- Run the comparison script (not built).

The panel reminds you after production changes.

## Build order

Stop loading from Google; sign-in; settings; Quran copies (needs routes); start command (port 8100). Fake-API tests. Server's `ISLAMMOB_ADMIN_ORIGINS` must include `http://localhost:8100`.

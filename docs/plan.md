# Admin panel: first version

**No app reads this server yet: 2.1.0 reads only Firebase.** Health, sign-in and settings are built; file and Quran routes aren't.

**Sign-in:** only you, with an email and password made on the Mac (`./scripts.sh create-admin`). `POST /v1/admin/login`, `/logout`. Token in memory, 8 hours.

## Every page

- Environment always shown. Recheck `GET /health` before sign-in and every change; wrong or no answer blocks.
- **Every confirmation starts with [where]: environment and platform or copy** ("PRODUCTION · Android").
- Loading, empty, error (Retry). Laptop first, Arabic right-to-left.
- Failed saves keep input, even through re-sign-in (401). No answer: reload; it may have saved.
- Plain messages: 401, 413, 415, 429, 503.
- 422 shows field and `msg`, never `input`/`ctx` (may show passwords).
- On 409 reload; if unchanged, show `detail`.
- `PUT`, hide and delete take no `revision`: read first; stop if the record changed.

## Page 1: App settings

`GET /v1/admin/app-settings`; `PUT …/app-settings/{platform}`. `null` shows "Not filled in yet".

- `latest_version` **suggests** an update; `min_supported_version` **forces** it.
- Three single digits; minimum never above latest or store version. Set latest once the store shows it.
- Save: "[where] Latest, minimum: old → new."
- **Forced update** (first or higher minimum): "[where] Is 3.0.0 in the store? Everyone below it must update." You type the version, sent as `confirm_min_supported_version`.

## Page 2: Quran copies

`GET /v1/admin/mushafs`.

**Columns:** position, preview, name, ID, language, size, state, review, updated.

**Open a copy:** preview, PDF (`GET /v1/files/{name}`), page lists.

**States:** `draft`: edit, review, delete. `checked`: also publish. `published`: move, hide. `hidden`: move, review, republish.

**(Re)publish only after a `passed` review:** `POST …/{id}/publish` sends `revision`.

**Confirmations:**

- Publish/republish: "[where] Apps reading this server show it to everyone. File, pages and texts can never change; it can't be deleted."
- Delete (`DELETE …/{id}`, never published): "[where] Removed for good; uploaded files stay."
- Hide (`POST …/{id}/hide`): "[where] Downloads stay on phones." Last one: "Apps show no Quran copies."
- Move published: "[where] Everyone's order changes."
- Failed review of a published import: "[where] This hides it." On PRODUCTION, then hide it in Firebase.

**Add or edit:**

- `POST /v1/admin/files` (PDF, or JPEG/PNG/WebP preview): its `name` fills `pdf_file` or `preview_file`.
- `PUT /v1/admin/mushafs/{id}` needs all eight: `name`, `description`, `language` (`ar`/`en`), `preview_file`, `pdf_file`, both page lists, `position` (1–1000). Imported empty description or preview may stay.
- Page lists are pasted JSON: keys `quranSorahName1`–`quranSorahName114` and `1`–`30`; whole pages from 1, never going back.
- New ID: unused, 3–40 of `a-z 0-9 _ -`, starting with letter or digit.
- Editing anything but `position` removes the review.

**Review:** you record the Islamic Reviewer's whole-copy check: `POST …/{id}/review` sends `revision`, `result`, `date`, `note` (no names). First check surah and juz starts, counting PDF pages from 1. Hide published copies first, except unreviewed imports.

**Not yet:** withdrawing wrong copies (only in Backend's draft).

## Firebase by hand (for 2.1.0)

**Firebase is live. Never copy development test values or copies.**

- After a store release, set `latestVersion`, `minSupportedVersion` (`version/ios`, `version/android`) as in production, by Page 1's rules. Firebase never warns.
- Add only reviewed copies to `quran_prints` (`api.md` §2). `fieldName` = server `id`; page numbers as numbers; `hidden` `true` until typing is checked.
- One wrong type empties 2.1.0's whole list, even in a hidden copy.
- Never remove, rename, move or overwrite. Corrections get new IDs; hide old ones.
- Run the comparison script (not built).

The panel reminds you after production changes.

## Build order

Stop loading from Google; sign-in; settings; Quran copies (needs routes); start command (port 8100). Fake-API tests. `ISLAMMOB_ADMIN_ORIGINS` needs `http://localhost:8100`.

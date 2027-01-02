# Admin panel: first version

**No app reads this server yet. Version 2.1.0 reads only Firebase.** All panel routes, including files and Quran copies, are built on the development server.

**Sign-in:** only you, with an email and password made on the Mac (`./scripts.sh create-admin`). `POST /v1/admin/login`, `/logout`. Token in memory, 8 hours. The password can be shown; a wrong one empties the box and leaves the cursor in it.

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

**Open a copy:** preview, riwayah ("Not entered" until typed), PDF with its size (`GET /v1/files/{name}`), page lists.

**States:** `draft`: edit, review, delete. `checked`: also publish. `published`: move, hide, withdraw. `hidden`: move, review, republish, withdraw. `withdrawn`: permanent, only position and replacement details can change.

**(Re)publish only after a `passed` review:** `POST …/{id}/publish` sends `revision`.
Only if a withdrawn copy shares this `pdf.sha256`, ask "[where] This PDF belongs to a withdrawn copy. Is the file itself correct?" On yes, also send that hash as `confirm_pdf_sha256`. On no, cancel.

**Confirmations:**

- Publish/republish: "[where] Apps reading this server show it to everyone. File, pages and texts can never change; it can't be deleted."
- Delete (`DELETE …/{id}`, never published): "[where] Removed for good; uploaded files stay."
- Hide (`POST …/{id}/hide`): "[where] Downloads stay on phones." Last one: "Apps show no Quran copies."
- Move published: "[where] Everyone's order changes."
- Failed review of a published import: "[where] This hides it." On PRODUCTION, then hide it in Firebase.

Before Hide or a `failed` review that would hide a copy, reload the list. Follow each withdrawn copy's `replaced_by` through any later withdrawals. If it leads here, name the affected copies and warn "[where] Phones will have no correction to download and will say the fix is coming." Offer to update each withdrawal with another replacement or mark it gone.

**Add or edit:**

- `POST /v1/admin/files` (PDF, or JPEG/PNG/WebP preview): its `name` fills `pdf_file` or `preview_file`.
- `PUT /v1/admin/mushafs/{id}` needs eight fields: `name`, `description`, `language` (`ar`/`en`), `preview_file`, `pdf_file`, both page lists, `position` (1–1000). Imported empty description or preview may stay.
- `riwayah`, the ninth: 1 to 100 characters, or `null` when the box is empty. Never guessed.
- A `hidden` copy: only the riwayah can be edited. To change a published one: hide, save, record the review, publish.
- Page lists are pasted JSON: keys `quranSorahName1`–`quranSorahName114` and `1`–`30`; whole pages from 1, never going back.
- New ID: unused, 3–40 of `a-z 0-9 _ -`, starting with letter or digit.
- Editing anything but `position` removes the review.

**Review** records the Islamic Reviewer's check of the whole copy. Every `POST …/{id}/review` sends `revision`, `result`, `date`, `note` (no names) and `no_page_missing_or_repeated`, the tick "No page of the Quran is missing or repeated". **Passed** requires both this tick and the surah and juz start page check, counting PDF pages from 1. **Failed** sends the new tick as `true` or `false` as selected. Hide published copies first, except unreviewed imports.

**Start pages past the end** (`IslamMob-backend/docs/api.md` section 5): the panel reads `pdf.page_count` on copies and `page_count` on PDF uploads. A start beyond the last PDF page is named on the copy, edit and review pages and blocks **Passed**; drafts and **Failed** remain available. The server refuses such a `passed` with 409, and the panel shows its reason. A missing or malformed count blocks **Passed** too. An explicit `null` warns and requires the manual check first (1 January). Never infer the length from the index.

The server does not check pages again at publish. Publish and Republish name the problem when they ask once more, in their own words, and send nothing if the count changes meanwhile.

**Withdraw a wrong copy**

- After a failed review of a previously published copy, ask "[where] Is the Quran file or a page number wrong?" If yes, offer Withdraw immediately, even without a correction. Hiding alone leaves downloads on phones.
- Show other copies with the same `pdf.sha256` and ask about each separately. If the PDF is wrong, withdraw all affected copies. If only page numbers were wrong, the correction can reuse the PDF.
- Ask "[where] Phones will delete this Quran copy. This cannot be undone." Only after yes, send `POST /v1/admin/mushafs/{id}/withdraw` with the displayed `revision`, `confirm_id` matching the URL's `id`, and both fields below.

| Choice | `replaced_by` | `replacement_coming` |
|---|---|---|
| Correction ready | Another `published` copy's ID with a `passed` review | `true` |
| Fix coming | `null` | `true` |
| No replacement | `null` | `false` |

Phones remove the copy when they learn of the withdrawal. Version 2.1.0 keeps downloads. On a `withdrawn` row, repeat the request to update only the replacement choice. Before choosing "No replacement", name all earlier copies this also leaves without a correction.

## Page 3: Hijri dates

`GET /v1/hijri`; `PUT` and `DELETE …/admin/hijri/{country}/{authority}[/months/{month}]` (`api.md` section 5).

- You type each announced first day. The panel never works out a date for users.
- The server has no list, so the panel holds the Islamic Reviewer's: 18 countries. Comoros, Djibouti, Libya and Yemen take nothing (your decision, 30 December 2026). Umm al-Qura is refused as an authority.
- **Coming month:** the next one by the arithmetic calendar, or one begun in the last three days. Missing countries are named, for it and for the month before.
- Iraq and Lebanon need both authorities: with one, the app shows its date to everyone there.
- A new authority's ID is made from its English name and never changes.
- The add window is filled with the Reviewer's names (30 December 2026). Bahrain, Sudan and Mauritania get Arabic only until you decide their English names.
- Every save and removal asks first ("Has this authority announced it?"), then reads again; if the country changed meanwhile, nothing is sent. The answer is checked by reading once more.

## Firebase by hand (for 2.1.0)

**Firebase is live. Never copy development test values or copies.**

- After a store release, set `latestVersion`, `minSupportedVersion` (`version/ios`, `version/android`) as in production, by Page 1's rules. Firebase never warns.
- Add only reviewed copies to `quran_prints` (`api.md` §2). `fieldName` = server `id`; page numbers as numbers; `hidden` `true` until typing is checked.
- One wrong type empties 2.1.0's whole list, even in a hidden copy.
- Never remove, rename, move or overwrite. Corrections get new IDs; hide old ones.
- After every Quran copy change, run `./scripts.sh compare` in `IslamMob-backend` on the server computer. It checks against live Firebase without changing either side. The Islamic Reviewer's check is still required.

The panel reminds you after production changes.

## Build order

Stop loading from Google; sign-in; settings; Quran copies; start command (port 8100); Hijri dates. Fake-API tests. `ISLAMMOB_ADMIN_ORIGINS` needs `http://localhost:8100`.

# Admin panel: first version

**Changes reach nobody yet:** the server has only `/health`; the panel, only its environment check.

## Sign-in (decided)

One admin, you: email and password, made on the Mac (`./scripts.sh create-admin`).

- `POST /v1/admin/login` sends `email`, `password`; `POST /v1/admin/logout` ends it.
- Bearer token in memory only: reload signs out. Lasts 8 hours.
- The server checks it on every other admin route.
- 401: sign in again, input kept. At sign-in: 401 wrong email or password; 429 wait 15 minutes; 503 no account.

## Every page

- Missing or invalid `ENVIRONMENT` or `API`, or a different environment in `/health`, blocks the panel. Confirmations name the environment.
- Loading, empty, error (Retry) states. Laptop first; Arabic right-to-left.
- 422: show field names and `msg` only, never `input` or `ctx` (they can repeat a password).
- **409:** load again. Changed `revision` (settings: `updated_at`) means **stale**: save nothing, look again. Otherwise **forbidden**: show `detail`, don't resend.
- `PUT`, hide and delete take no `revision`: read first, stop if changed.

## Page 1: App settings

`GET /v1/admin/app-settings`; `PUT …/app-settings/{platform}` with `latest_version`, `min_supported_version`, `confirm_min_supported_version`.

- `null`: "Not filled in yet".
- Three single digits; minimum not above latest. Enter latest once the store shows it.
- Saving confirms old → new.
- A higher or first minimum asks: "Is this version in the store? Everyone below it must update." Only yes sends the confirm field.

## Page 2: Quran copies

`GET /v1/admin/mushafs`; empty: "No Quran copies yet".

- **Upload:** `POST /v1/admin/files`, raw PDF, JPEG, PNG or WebP with its `Content-Type`.
- **Save:** `PUT /v1/admin/mushafs/{id}` with all eight: `name` (1–100), `description` (1–500), `language` (`ar`/`en`), `preview_file`, `pdf_file`, `sorah_to_page_numbers` (`quranSorahName1`–`quranSorahName114`), `juz_to_page_numbers` (`1`–`30`), `position` (1–1000). Pages: whole numbers from 1, never going back.
- **Imported exception:** unchanged `description: ""` or `preview_file: null` is accepted.
- **New ID:** 3–40 of `a-z 0-9 _ -`, starting with a letter or digit; refused if listed.
- **Locks:** never published: an edit, except `position`, removes the review. Published or hidden: only `position`.
- **Manual page check:** the server can't tell whether a page is right. Before `passed`, check all 114 surah and 30 juz starts in the PDF, counting PDF pages from 1, not printed numbers.
- **Review** (decided: you record the Islamic Reviewer's whole-copy check): `POST …/{id}/review` with `revision`, `result`, `date`, `note` (no names).
- **Failed:** a never-published copy stays `draft`; a hidden one can't be republished. An imported published copy without review is hidden at once: ask first, then hide it in Firebase. Other published copies: hide first.
- **Publish:** `POST …/{id}/publish` with `revision`; confirm.
- **Hide:** `POST …/{id}/hide`; confirm, say downloads stay on phones, warn if last published.
- **Delete:** `DELETE …/{id}`, never-published only; confirm.

**Awaiting backend correction:** you decided a wrong downloaded copy is removed and the corrected one required. `api.md` §9 only proposes a warning.

## Firebase by hand, while 2.1.0 is used

- Every release: `version/ios` and `version/android` match the server, once stores show the version.
- Every Quran copy: Firebase `fieldName` and server `id` are **identical**. Add only reviewed copies, `hidden: true` until your typing is checked. Pages are numbers; `hidden` is `true`/`false`.
- Remove, rename, move or overwrite nothing. A correction gets a new ID; hide the old.
- After each Quran change, run the **comparison script** (not built). Differences mean not done.

The panel shows these reminders after each change.

## Build order

1. Sign-in. 2. App settings. 3. Quran copies. 4. One start command, port 8100.

Each gets fake-API tests. The backend must let browsers call `/health`.

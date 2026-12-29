# IslamMob admin panel

The panel where you change the app's versions and manage its Quran copies. It runs in your browser and talks only to the IslamMob server.

Today it runs on your Mac, for **development** only. There is no production server yet.

## Open the panel

You need two Terminal windows. To go into a folder, type `cd ` (with a space), drag the folder into the window and press Return.

### Only the first time

1. **Get the panel.** It is on the development version, `dev`. Type these in a window inside `IslamMob-backend`, and again in a window inside `IslamMob-admin`:

   ```bash
   git fetch
   git switch dev
   git pull
   ```

   If one of them shows an error, stop there. Later, `git pull` in both folders gets the newest version.

2. **The server.** In a window inside `IslamMob-backend`:

   ```bash
   cp -n .env.example .env
   open -e .env
   ```

   In the file that opens, write your PostgreSQL password after `ISLAMMOB_DATABASE_PASSWORD=`, check that it has the line `ISLAMMOB_ADMIN_ORIGINS=http://localhost:8100`, and save. Then make your sign-in:

   ```bash
   ./scripts.sh create-admin
   ```

   The password needs at least 12 characters. Nothing shows while you type it.

3. **Arabic letters.** Without them, Arabic shows as empty boxes. Open [Noto Sans Arabic](https://fonts.google.com/noto/specimen/Noto+Sans+Arabic), press **Get font**, then **Download all**, and open the downloaded zip. Copy `NotoSansArabic-Regular.ttf` (in its `static` folder) and `OFL.txt` (its licence) into `IslamMob-admin/assets/fonts/`.

### Every time

1. Window 1, inside `IslamMob-backend`: `./scripts.sh start`
2. Window 2, inside `IslamMob-admin`: `bash scripts.sh start`
3. When window 2 says the page is being served, open **http://localhost:8100** in Chrome. Type `localhost`, not `127.0.0.1`.

To stop: press `q` in window 2, and Ctrl+C in window 1.

**Look at the bar at the top.** Green **DEVELOPMENT** is for practice. Red **PRODUCTION** is what real users get.

Before you add a real Quran copy by hand, copy what Firebase has to the server (`IslamMob-backend/README.md`, "Copy what is in Firebase to the server").

### If something is wrong

| You see | Do this |
|---|---|
| "Cannot confirm the development server" | Start window 1, check the `ISLAMMOB_ADMIN_ORIGINS` line, press **Retry** |
| "Wrong email or password" | To set a new one, run `./scripts.sh create-admin` again |
| "Too many wrong sign-in tries" | Wait 15 minutes, or run `create-admin` again |
| "Your sign-in ended" | Sign in again. It lasts 8 hours, and reloading the browser signs you out |
| "This panel is not set up" | You started `prod`. Use `bash scripts.sh start` |

## Practice run with made-up files

This is meant to give you an empty, throwaway server for made-up files. **Nobody has run these steps with the real server yet, so don't count on them being safe.** If your development data matters to you, first run `./scripts.sh backup` inside `IslamMob-backend`.

Window 1, inside `IslamMob-backend` (stop the server first if it runs). Type every command of this part in this same window: a new window forgets these lines and uses your usual development data.

```bash
mkdir -p ~/IslamMob-trial
export ISLAMMOB_ENVIRONMENT=development
export ISLAMMOB_DATABASE_URL="sqlite:///$HOME/IslamMob-trial/trial_dev"
export ISLAMMOB_FILES_DIR="$HOME/IslamMob-trial/files_dev"
export ISLAMMOB_ADMIN_ORIGINS="http://localhost:8100"
```

Then make a sign-in for practice only, with a made-up email and password:

```bash
./scripts.sh create-admin
```

When it has finished, type `ls ~/IslamMob-trial`. It must show `trial_dev`. If it doesn't, stop: the server is using something else. If it does, type `./scripts.sh start`.

Start window 2 as usual, open the panel and try:

1. Type a wrong password, then the right one.
2. On **App settings**, write `2.1.0` in both boxes of iOS, press **Save iOS**, type `2.1.0`, press **Force update**.
3. Press **Quran copies** on the left, then **Add a copy**. Write the ID `trial_copy` and any name and description. Choose **Arabic**, any harmless picture, and the PDF `docs/trial/TEST-ONLY.pdf`. Open `docs/trial/surah-pages.json` and `juz-pages.json` in TextEdit and paste each into its box. Position `1`. Press **Save as draft**. The page of the new copy opens.
4. On that page:
   - Press **Open the PDF**, then come back to the panel.
   - Press **Record the review**. Choose **Passed**, write today's date as year-month-day, tick the box and press **Record the result**. It asks once more: press **Record Passed**. Then press **Back to the copy**.
   - Press **Publish**, and **Publish** again when it asks. Then press **Back**.
   - Press **Withdraw a wrong copy**, choose **No replacement** and press **Continue**. It asks once more: press **Withdraw trial_copy**. Then press **Back**.
5. **Server off:** press the arrow at the top left to see the list. Press Ctrl+C in window 1, then **Reload** in the panel. It should say there is no answer.
6. **Sign-in ended:** in window 1 run `./scripts.sh create-admin`, then `./scripts.sh start`. Press **Retry** in the panel. It asks you to sign in again, then shows the page.

**Afterwards:** stop both, close window 1 (so it forgets the throwaway settings) and put the `IslamMob-trial` folder of your home folder in the Bin.

## For developers

`bash scripts.sh start` uses the development settings; `start prod` uses `config/prod.json`.

```bash
bash scripts.sh test    # widget tests, then the browser tests in Chrome
bash scripts.sh check   # analysis and build
```

### Rules

- No default environment. The panel stays blocked without `ENVIRONMENT` and `API`, or when the server's `/health` names another environment. It asks again before sign-in and before every change. Production and release builds need `https`.
- The token is in memory only, for 8 hours. Reloading signs out.
- Nothing loads from Google: `web/flutter_bootstrap.js`, and fonts from `assets/fonts/` (see its README). Start through `scripts.sh`: a bare `flutter run` has no letters.
- A sign in the panel's own words must be in Roboto, or a browser shows a box (`test/letters_test.dart`).
- `config/dev.json` and `config/prod.json` hold addresses only, never keys: everything in a web app can be read by anyone.
- Flutter 3.35.3 through fvm: always `fvm flutter`.
- Branches: `dev` for development, `main` for production.
- The plan is in `docs/plan.md`.

### Adding a page

Add it to `panelSections` in `lib/frame.dart`.

- The look comes from `lib/theme.dart`: don't style fields, buttons or cards one by one. A note to read first is an `InfoNote`.
- Load with `LoadView` (loading, empty, error, Retry; it loads again by itself after a sign-in that had ended).
- A page opened on top of the frame puts `SignOutButton` in its title bar.
- Read with `api.get`, change with `api.change`. It confirms the server first and never repeats a change by itself. Show `ApiError.message` when it fails, and keep the typed text in the page's state.
- Text that can be Arabic takes its direction from its `language`, or from `directionOf`.
- Ask once more with `askToConfirm`, its title from `whereFor`. A page with typed input sits in a `LeaveGuard` (`lib/quran_parts.dart`); its `SignOutButton` then asks too.
- Send a file with `api.upload`. The founder picks it through `pickFile`, which must be called straight from the click.

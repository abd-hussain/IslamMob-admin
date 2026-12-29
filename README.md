# IslamMob admin panel

The panel where you change the app's versions and manage its Quran copies. It runs in your browser and talks only to the IslamMob server.

Today it runs on your Mac, for **development** only. There is no production server yet.

## Open the panel

You need two Terminal windows. To go into a folder, type `cd ` (with a space), drag the folder into the window and press Return.

### Only the first time

1. **The server.** In a window inside `IslamMob-backend`:

   ```bash
   cp -n .env.example .env
   open -e .env
   ```

   In the file that opens, write your PostgreSQL password after `ISLAMMOB_DATABASE_PASSWORD=`, check that it has the line `ISLAMMOB_ADMIN_ORIGINS=http://localhost:8100`, and save. Then make your sign-in:

   ```bash
   ./scripts.sh create-admin
   ```

   The password needs at least 12 characters. Nothing shows while you type it.

2. **Arabic letters.** Without them, Arabic shows as empty boxes. Open [Noto Sans Arabic](https://fonts.google.com/noto/specimen/Noto+Sans+Arabic), press **Get font**, then **Download all**, and open the downloaded zip. Copy `NotoSansArabic-Regular.ttf` (in its `static` folder) and `OFL.txt` (its licence) into `IslamMob-admin/assets/fonts/`.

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

## Try it safely

This uses an empty, throwaway server with made-up files, so nothing you have is touched. No PostgreSQL or password file is needed.

Window 1, inside `IslamMob-backend` (stop the server first if it runs):

```bash
mkdir -p ~/IslamMob-trial
export ISLAMMOB_DATABASE_URL="sqlite:///$HOME/IslamMob-trial/trial.db"
export ISLAMMOB_FILES_DIR="$HOME/IslamMob-trial/files_dev"
export ISLAMMOB_ADMIN_ORIGINS="http://localhost:8100"
./scripts.sh create-admin
./scripts.sh start
```

Start window 2 as usual, open the panel and try:

1. Type a wrong password, then the right one.
2. **App settings:** write `2.1.0` in both boxes of iOS, press **Save iOS**, type `2.1.0`, press **Force update**.
3. **Quran copies → Add a copy:** ID `trial_copy`, any name and description, a language, any harmless picture, and the PDF `docs/trial/TEST-ONLY.pdf`. Open `docs/trial/surah-pages.json` and `juz-pages.json` in TextEdit and paste each into its box. Position `1`. **Save as draft**.
4. **Open the PDF**. Then **Record the review** (Passed, today's date, tick the box), **Publish**, and **Withdraw a wrong copy** (No replacement).
5. **Server off:** press **Back** to the list, press Ctrl+C in window 1, then **Reload** in the panel. It should say there is no answer.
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

- Load with `LoadView` (loading, empty, error, Retry; it loads again by itself after a sign-in that had ended).
- A page opened on top of the frame puts `SignOutButton` in its title bar.
- Read with `api.get`, change with `api.change`. It confirms the server first and never repeats a change by itself. Show `ApiError.message` when it fails, and keep the typed text in the page's state.
- Text that can be Arabic takes its direction from its `language`, or from `directionOf`.
- Ask once more with `askToConfirm`, its title from `whereFor`. A page with typed input sits in a `LeaveGuard` (`lib/quran_parts.dart`); its `SignOutButton` then asks too.
- Send a file with `api.upload`. The founder picks it through `pickFile`, which must be called straight from the click.

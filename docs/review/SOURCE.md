# The copies in this folder

These copies let reviewers check the practice commands and the walkthrough.

A reviewer's copy of the project leaves out top-folder files such as `README.md` and `scripts.sh`, even when it is taken from `dev`. **Read these two instead. Each has a test that fails if it differs from the original, byte for byte:**

| Read | It is | Checked by |
|---|---|---|
| `admin-README-copy.md` | `IslamMob-admin/README.md`, whole | `test/review_copy_test.dart` |
| the code block in `practice-script.md` | `IslamMob-admin/scripts.sh`, whole | `test/practice_script_copy_test.dart` |

The tests need the originals, so they run in a full copy of the project, not in the reviewer's.

For the reviewer:

- **Read only. Don't run these commands on real data.**
- On 31 December 2026 the practice server started, and sign-in and Arabic entry worked in Chrome. We did not run the full walkthrough.
- In the README, see "If something is wrong" on lines 54 to 64 and "Practice run with made-up files" on lines 66 to 99.
- They rely on the setup and the "Every time" steps under "Open the panel".
- The command is `practice` in `scripts.sh`; `practice-script.md` explains each step. Its tests are `test/practice_script_test.dart`.
- It replaces the typed settings of `IslamMob-backend/docs/admin-practice.md`: the same four values, plus the server's address and port 8000.

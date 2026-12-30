# The copies in this folder

Temporary copies for the check of the practice commands. When the real server start has been tried, delete this folder, `test/review_copy_test.dart` and `test/practice_script_copy_test.dart`.

A reviewer's copy of the project leaves out top-folder files such as `README.md` and `scripts.sh`, even when it is taken from `dev`. **Read these two instead. Each has a test that fails if it differs from the original, byte for byte:**

| Read | It is | Checked by |
|---|---|---|
| `admin-README-copy.md` | `IslamMob-admin/README.md`, whole | `test/review_copy_test.dart` |
| the code block in `practice-script.md` | `IslamMob-admin/scripts.sh`, whole | `test/practice_script_copy_test.dart` |

The tests need the originals, so they run in a full copy of the project, not in the reviewer's.

For the reviewer:

- **Read only. Don't run these commands on real data.** The real server start has not been tried.
- Practice commands: the README's section "Practice run with made-up files", lines 66 to 100, and the table above it.
- They rely on the setup and the "Every time" steps under "Open the panel".
- The command is `practice` in `scripts.sh`; `practice-script.md` explains each step. Its tests are `test/practice_script_test.dart`.
- It replaces the typed settings of `IslamMob-backend/docs/admin-practice.md`: the same four values, plus the server's address and port 8000.

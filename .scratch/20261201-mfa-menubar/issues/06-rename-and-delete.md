# 06: Rename and delete

**What to build:** entries can be corrected and removed. Right-clicking a row offers Rename, which
opens the same sheet with only the name editable and focused; saving keeps the entry's position and
everything else about it. Delete sits beside Rename, asks for confirmation, and only then removes the
entry and rewrites the file.

**Blocked by:** 04.

**Repo:** mfabar

**Status:** done

- [x] Right-clicking a row offers Rename and Delete
- [x] Rename opens the sheet with the name editable and focused, and secret, digits, period and algorithm read-only
- [x] Saving a rename updates the name in the list and in the file, leaving the entry's position, parameters and secret unchanged
- [x] Delete asks for confirmation and removes the entry only on confirmation, rewriting the file
- [x] Cancelling a delete leaves the entry and the file as they were
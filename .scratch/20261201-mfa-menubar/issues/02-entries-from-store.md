# 02: Entries listed from the JSON store

**What to build:** the codes are visible. A JSON file at `~/.mfabar/secrets.json` is read at launch,
and each entry it holds becomes a row in the popover — name, a depleting ring, the seconds left, and
its current code — newest entry first. Codes and rings advance every second and a code rolls over by
itself at the end of its period. A file that does not exist reads as an empty list; a save writes the
whole list atomically with the file readable only by its owner. A list longer than the popover's
limit scrolls instead of growing.

**Blocked by:** 01.

**Repo:** mfabar

**Status:** done

- [x] A hand-written `~/.mfabar/secrets.json` lists one row per entry, newest first, each with name, ring, remaining seconds and code
- [x] Codes render zero-padded and grouped for display: six digits as `abc def`, eight as `abcd efgh`
- [x] Ring fill and the seconds text track remaining time, and at a period boundary the code changes without any interaction
- [x] Stored digits, period and algorithm drive generation — an eight-digit SHA-256 entry with a 60 s period renders correctly
- [x] A missing file yields the empty state, not an error
- [x] A save writes `~/.mfabar/secrets.json` with mode `0600` inside a `0700` directory, replacing the file atomically and preserving unknown fields
- [x] A list of ten entries scrolls inside a popover that stops growing at about eight rows
- [x] `./test.sh` covers the RFC 6238 vectors at six and eight digits for SHA1, SHA256 and SHA512 plus a non-default period, Base32 normalisation and rejection, list ordering, and the file modes after a save
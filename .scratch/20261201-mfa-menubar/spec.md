**Status:** done

## Problem Statement

The user needs TOTP codes quickly, many times a day. pocket holds the same accounts but is a Go
terminal app: it needs a sqlite file, a master password, and a terminal window. A code that takes a
terminal, a password entry and a page switch costs more attention than the login it unlocks.

## Solution

`mfabar` is a macOS menubar app. Its menubar item is a single icon; clicking it opens a popover that
lists every stored entry — name, a countdown ring with the seconds left, and the code. Codes are
masked by default and revealed on hover; clicking a code copies it. Entries are added from the
clipboard (an otpauth URI, a bare Base32 secret, or a QR image) or typed, renamed, and deleted
in the same popover. Secrets live unencrypted in `~/.mfabar/secrets.json`, so the file can be read
and hand-edited outside the app.

## Repos

- mfabar — base `main`

## User Stories

1. As a macOS user, I want a menubar icon for my codes, so that I reach them in one click without a terminal.
2. As a user, I want the popover to list every stored entry with its name, so that I recognise an account before reading its code.
3. As a user, I want entries listed newest first, so that a freshly added account is at the top.
4. As a user, I want each row's code masked by default, so that codes are not visible to anyone glancing at my screen.
5. As a user, I want a masked code to appear while I hover its row, so that revealing takes no click.
6. As a user, I want to click a code to copy it, so that I can paste it into a login form.
7. As a user, I want a short "Copied" confirmation on the row, so that I know the click landed.
8. As a user, I want a countdown ring and the remaining seconds per row, so that I know whether a code is about to expire.
9. As a user, I want a code to roll over by itself when its period ends, so that I never copy a stale code.
10. As a user, I want to add an entry by pasting an `otpauth://totp/...` URI, so that I can carry an entry over from another authenticator.
11. As a user, I want to add an entry by pasting a bare Base32 secret, so that a service that shows only the seed still works.
12. As a user, I want to add an entry from a QR image on my clipboard, so that a setup page's QR code needs no other tool.
13. As a user, I want the name field prefilled from the pasted URI, so that I do not retype it.
14. As a user, I want to type an entry by hand when I have no URI, so that nothing is unusable.
15. As a user, I want 8-digit and SHA-256/SHA-512 entries supported, so that non-default services work.
16. As a user, I want an entry's digits and period written from its URI, so that the stored entry matches the service.
17. As a user, I want to rename an entry later, so that a poor auto-filled name can be fixed.
18. As a user, I want to delete an entry after confirming, so that a wrong paste does not linger.
19. As a user, I want a duplicate secret refused with a message naming the existing entry, so that I cannot accidentally store the same seed twice.
20. As a user, I want the popover to scroll past a handful of entries, so that the list stays usable when it grows.
21. As a user, I want a masking toggle in the popover, remembered across launches, so that I can keep codes visible on a private machine.
22. As a user, I want the app to have no Dock icon and no launch-at-login entry, so that it stays out of the way.
23. As a user, I want a corrupt `secrets.json` reported in the popover without being overwritten, so that I can repair my file.
24. As a user, I want to hand-edit `secrets.json` between launches, so that bulk changes need no UI work.
25. As a user, I want HOTP entries and non-TOTP QR codes rejected with a clear message, so that I know why an import failed.
26. As a user, I want an invalid Base32 secret rejected at save, so that a broken entry never reaches the list.

## Implementation Decisions

- **Shell.** A status item (`NSStatusItem`, variable length) shows one SF Symbol and nothing else; it
  opens an `NSPopover` hosting SwiftUI content. The app runs as an accessory: `LSUIElement` true and
  `NSApp.setActivationPolicy(.accessory)` at launch, so no Dock icon and no app switch entry.
- **Build.** `build.sh` compiles with `swiftc` against the macOS SDK for `arm64-apple-macos13.0`,
  assembling a bundle by hand and installing it to `~/Applications`, unsigned. No Xcode project.
  A new Swift file is added to the hardcoded source list in `build.sh`; missing that is a silent
  no-op. Tests run through `test.sh`, a plain executable harness: no XCTest.
- **Row.** Name, a depleting circular ring whose fill is `remaining / period`, the remaining seconds
  as digits with an `s` suffix, and the code. The ring restarts each period.
- **Masking.** Masked by default. A masked code renders as dots in the display grouping — six digits
  as `••• •••`, eight as `•••• ••••`. Hovering the row reveals the real code; leaving hover masks it
  again. A toggle in the popover footer switches masking for every row and persists.
- **Copy.** Clicking a code (masked or revealed) copies the bare digits — never the grouped form.
  The row shows a "Copied" state for about a second, then returns to normal. No sound, no
  notification.
- **Refresh.** One one-second ticker recomputes every row's code and seconds from the system clock.
  Codes are computed on read and never stored.
- **Ordering.** Entries list by creation time descending, then by identifier descending.
- **Sizing.** The popover fits its content up to eight rows (about 420 pt), then the list scrolls.
  Empty state shows a line of text and the add affordance.
- **Add sheet.** Name, secret, digits, period, algorithm. One Paste button reads the clipboard:
  image content is decoded as a QR code, text content is parsed as an otpauth URI or a bare Base32
  secret. A parsed result fills name (from the URI's label, `Issuer:Account`), secret, and the
  three parameters; a bare secret fills only the secret and keeps the defaults. Fields stay
  editable before save. Defaults: 6 digits, 30 seconds, SHA1.
- **Immutable after creation.** Name is the only editable field of a stored entry. Secret, digits,
  period and algorithm are fixed at creation; correcting one means deleting and re-adding.
- **Rename** opens the same sheet in edit mode with only the name editable and focused.
- **Delete** sits in the row's right-click menu, behind a confirmation.
- **Duplicate rule.** Saving is refused when the secret already exists, in any entry, whatever its
  name and parameters. The message names the existing entry.
- **Storage.** One JSON file at `~/.mfabar/secrets.json`; the directory is created `0700` and the
  file written `0600`. Writes are atomic: encode the whole list, write a sibling temporary file,
  replace the target. The file is read once at launch and the app then owns the in-memory list; no
  filesystem watching, no re-read on popover open.
- **Corrupt file.** An unreadable or unparsable file puts the popover into an error state: a line
  naming the problem and a control that reveals the file in Finder. The file is never rewritten in
  that state, and saving is refused until it parses.
- **Ownership and ordering of a mutation.** The app model (main actor) owns the entry list. Every
  mutation — add, rename, delete — encodes the full file, writes it atomically, and only then
  commits the new list and republishes it to the view. There is no lock, no cache and no second
  writer: the app is the only process that writes the file, and a failed write leaves both the file
  and the in-memory list unchanged, surfacing an error in the sheet.
- **Import errors** are shown in the sheet, never as a silent no-op: HOTP rejected, invalid Base32,
  invalid digits/period/algorithm, clipboard holding neither text nor image, image holding no QR,
  QR holding a non-TOTP payload, duplicate secret.
- **QR decoding** uses the system Vision framework. HMAC and the dynamic-truncation step use CryptoKit.
  Swift has no platform Base32 decoder, so that one step is a small pure decoder over the RFC 4648
  alphabet — tolerant of lower case, spaces and padding — exercised by the tests like any other
  logic.
- **No network, no telemetry, no keychain, no sandbox entitlement beyond what running unsigned
  requires.**

## Contracts

### Data

`~/.mfabar/secrets.json` — one object, UTF-8.

| Field | Type | Null | Default | Meaning |
|---|---|---|---|---|
| `version` | integer | no | `1` | Format version; only `1` is written and read |
| `entries` | array of entry | no | `[]` | All stored entries |

Entry object:

| Field | Type | Null | Default | Meaning |
|---|---|---|---|---|
| `id` | non-empty string (the app writes a lowercase hyphenated UUID) | no | — | Stable identifier, unique across entries |
| `name` | string, non-empty after trimming | no | — | Display label; not unique |
| `secret` | string, uppercase Base32 without padding | no | — | Seed |
| `digits` | integer, `6` or `8` | no | `6` | Code width |
| `period` | integer, `1`…`3600` | no | `30` | Seconds a code stays valid |
| `algorithm` | string, `SHA1` / `SHA256` / `SHA512` | no | `SHA1` | HMAC hash |
| `createdAt` | integer, epoch milliseconds | no | now | Ordering key |

Cardinality, per key the app addresses:

- `id` — one entry at most; uniqueness is enforced by generating a fresh UUID per entry.
- `secret` — one entry at most. The store refuses a second entry carrying an equal secret (compared
  after upper-casing and stripping padding), and enforces this in code at save, not by a file-level
  constraint, since the file is also hand-editable. A hand-edited file holding a duplicate is
  accepted at load and listed; the refusal applies to saves made by the app.
- `name` — many entries may share one name.

A hand-edited file with unknown extra fields keeps them on the next write; a missing `version`,
`entries`, `digits`, `period`, `algorithm` or `createdAt` falls back to its default; a missing or
empty `id` is generated at load, and a repeated `id` is replaced with a freshly generated one so
every row stays addressable. A missing or empty `name` or a missing `secret` makes the file invalid.
A value that is present but out of domain — a secret that is not Base32, `digits` outside 6|8,
`period` outside 1–3600, an unknown `algorithm`, a non-integer `createdAt` — also makes the file
invalid: an entry that could only ever show a wrong code is refused, never silently corrected.
An `id` that is any non-empty string is kept as written: the file is hand-editable, and a friendly
key is not a reason to refuse the whole file.

### Interfaces

| Surface | Input | Output | Failures |
|---|---|---|---|
| TOTP generation | entry, instant | code string, width = `digits`, zero-padded | invalid secret; unsupported algorithm |
| Text import | clipboard string | entry draft: name, secret, digits, period, algorithm | HOTP unsupported; invalid secret; invalid parameter; not an otpauth URI and not a bare secret |
| Image import | clipboard image bytes | same as text import | no QR in image; QR is not a TOTP URI |
| Store load | file at `~/.mfabar/secrets.json` | entry list | missing file → empty list, not an error; unreadable, unparsable, or entry missing `name`/`secret` → corrupt |
| Store save (add / rename / delete) | entry list | written file | duplicate secret (add); corrupt state; write failure |
| Mask toggle | boolean | persisted setting | — |

Failure messages are user-facing strings naming what failed; they appear in the sheet or the
popover's error line. Codes are `6` or `8` characters; the grouped display is `abc def` and
`abcd efgh`; the copy always carries the bare digits.

### Config

| Key | Type | Domain | Default | Owner | Effect |
|---|---|---|---|---|---|
| `mfabar.maskCodes` | boolean | true/false | `true` | popover view (`@AppStorage`), read at each render | When true, codes render masked until hovered |
| storage path | constant | — | `~/.mfabar/secrets.json` | — | Not configurable |

Nothing else is user-configurable: `digits`, `period` and `algorithm` are per-entry data, not
settings.

## Invariants

- A code is never written anywhere: not to disk, not to logs, not to the clipboard except by the
  explicit click.
- The secret is never displayed, in the list, the sheet's rows, or an error message.
- Stored `digits`, `period` and `algorithm` always drive generation; defaults apply only when the
  import omits them.
- A copied code is the bare digits; only the display groups them.
- The list order is creation time descending, then id descending.
- Adding never modifies an existing entry; renaming never replaces a secret.
- A failed save leaves the file and the in-memory list exactly as they were.
- An unparsable file is never overwritten by the app.
- HOTP is not representable: no stored entry can hold a counter.
- Codes are derived from the entry's secret and the system clock; there is no skew window and no
  network time.

## States and failure

Add/rename sheet:

- `blank` — nothing typed; Save disabled.
- `parsing` — the Paste button's read and decode in progress; Save disabled.
- `valid` — name non-empty, secret decodes as Base32, digits/period in domain; Save enabled.
- `invalid` — one error line naming the first failure; Save disabled.
- `duplicate` — secret already stored; error line names the existing entry; Save disabled.
- `writeFailed` — the file write failed; the sheet stays open with the error; nothing changed.
- `corrupt` — the loaded file does not parse; every save is refused until it does.

Popover:

- `loaded` with zero entries — empty line plus the add control.
- `loaded` with entries — list; scrolling past eight rows.
- `corrupt` — error line plus reveal-in-Finder; no list, saving refused.
- Per row: `masked`, `revealed` (hover), `copied` (about one second), returning to the former state.

Store writes are terminal per attempt: no retry, no queue. A failed write is reported and the app
continues on its in-memory state, which still matches the file.

## Boundaries

- **Clipboard** — read only, and only when the Paste button is pressed. Nothing is ever written to
  the clipboard except the code the user clicked. A clipboard holding neither text nor image is an
  error, not an empty parse.
- **Filesystem** — `~/.mfabar/` is the only path the app touches; no other file is read. The
  directory is created on first save. The app is the sole writer; hand edits happen while it is not
  writing, so last writer wins, and the app does not detect them until the next launch.
- **Vision** — on-device, no network; a QR that does not decode is a normal failure.
- **pocket** — read at design time as the behavioural reference (algorithm domain, parsing rules,
  display grouping). It is not a dependency at runtime, is not migrated from, and its sqlite file is
  never opened.

## Testing Decisions

One seam: every non-UI piece of logic, compiled together with the test harness by `test.sh`.

- **What a test may assert**: externally visible behaviour — a code string for an entry and an
  instant, a parse result or failure for a clipboard payload, file contents and modes after a save,
  a message for a rejected import, the masked string and copied string for a code. No private
  helpers, no view bodies, no timer internals.
- **Covered at the seam**: TOTP generation against the RFC 6238 vectors for SHA1/SHA256/SHA512 at
  six and eight digits, plus a non-default period; period-relative seconds-left; Base32 normalising
  and rejection; otpauth parsing (defaults, non-default parameters, issuer override, label split,
  percent-encoded parts); bare-secret parsing; HOTP and malformed input rejections; QR decoding from
  a PNG fixture and the non-TOTP payload case; store load/save/rename/delete round trips, ordering,
  duplicate refusal, corrupt-file detection, unknown-field preservation, and the `0700`/`0600` modes;
  display grouping and masking.
- **Prior art**: ocbar's harness — a `check(condition, name, detail)` helper accumulating failures, a
  `main.swift` of `do` blocks, `PASS`/`FAIL` lines, exit status from the failure count.
- **Not covered here**: popover layout, hover, animations, status item rendering, and the sheet's
  wiring. Those are verified by building and running the app (`build.sh` installs and launches it).

## Required Skills

- Swift, AppKit (`NSStatusItem`, `NSPopover`, `NSPasteboard`, `LSUIElement`) — app shell.
- SwiftUI — popover content, rows, sheet, hover and animation.
- CryptoKit (`HMAC`) — TOTP generation.
- Vision (`VNDetectBarcodesRequest`) — QR decoding.
- RFC 6238 / RFC 4226 — counter derivation and dynamic truncation.
- Base32 decoding — seed normalisation.

## Acceptance Criteria

- [x] `build.sh` produces an app bundle that installs to `~/Applications` and launches with no Dock icon.
- [x] The menubar item shows an icon only; clicking it opens the popover.
- [x] The popover lists entries newest first, each with name, countdown ring, remaining seconds and code.
- [x] Codes are masked by default; hovering a row reveals its code and leaving hover masks it again.
- [x] The footer toggle switches masking for all rows and survives a relaunch.
- [x] Clicking a code copies the bare digits and shows "Copied" for about a second.
- [x] Codes and the ring advance every second and a period rollover replaces the code.
- [x] `~/.mfabar/secrets.json` is created `0600` in a `0700` directory, and a save is atomic.
- [x] A file missing at launch yields an empty list, not an error; an unparsable file yields the
      error state and is left untouched.
- [x] Pasting an otpauth URI with non-default digits/period/algorithm stores and generates those.
- [x] Pasting a bare Base32 secret stores an entry with 6/30/SHA1.
- [x] Pasting a QR image adds the entry it encodes.
- [x] A HOTP URI, an invalid Base32 secret, an out-of-domain parameter, a non-TOTP QR and an empty
      clipboard are each rejected with a message in the sheet.
- [x] Adding an entry whose secret already exists is refused, naming the existing entry.
- [x] Rename changes only the name; delete removes the entry only after confirmation.
- [x] More than eight entries scroll inside the popover while the popover stops growing.
- [x] `./test.sh` passes, covering the seam listed in Testing Decisions, and fails when a TOTP
      vector or a duplicate rule is broken.
- [x] No code is written to disk, logs or clipboard by the app, and no secret is displayed.

## Out of Scope

- HOTP, Steam Guard, Yubikey, or any non-TOTP second factor.
- Encryption, key derivation, a master password, or any unlock step; the keychain.
- sqlite, or importing pocket's database.
- Search, filtering, folders, tags, or manual reordering.
- Editing a secret, digits, period or algorithm after creation.
- Syncing between devices, network time, skew detection, or clock-drift warnings.
- QR PNG export, batch export or migration to other authenticators.
- Launch at login, a global hotkey, notifications or sounds.
- Code signing, notarisation, a dmg, or an Intel/universal build.
- Safari/AutoFill integration or a browser extension.

## Further Notes

- Behaviour is ported from pocket's authenticator (its `totp.go`, `clipboard.go`, `export_test.go`
  expectations and its `.scratch/20261106-totp-authenticator` spec), minus encryption and sqlite.
  Its invariants still hold here; its export-by-QR and remark field do not carry over — the display
  name covers what the remark disambiguated.
- Shell, build and test conventions follow ocbar: `NSStatusItem`, accessory activation, `swiftc`
  build script with a hardcoded source list, unsigned bundle in `~/Applications`, `check()` test
  harness. Unlike ocbar, the popover content is SwiftUI and there is no island.
- Plaintext storage is recorded in `docs/adr/0001-plaintext-secrets.md`; the file is hand-editable by
  design, which is why load-once-at-launch was chosen over watching the file.
- Domain language lives in `GLOSSARY.md` (Entry, Name, Secret, Code, Period, Masked, otpauth URI).
# 04: Add sheet — manual entry and text paste

**What to build:** a new entry can be created. An add affordance in the popover opens a sheet with
name, secret, digits, period and algorithm; Save stays disabled until the entry is valid. One Paste
button reads the clipboard as text: an `otpauth://totp/...` URI fills the name from its label and
every parameter it carries, while a bare Base32 secret fills only the secret and keeps the defaults
of six digits, 30 seconds and SHA1. Saving writes the file and the new row appears at the top of the
list at once. A secret already stored is refused with the name of the entry that holds it, and every
other refusal — HOTP, invalid Base32, an out-of-domain parameter, an empty clipboard — is reported in
the sheet instead of failing silently.

**Blocked by:** 02.

**Repo:** mfabar

**Status:** done

- [x] An add affordance in the popover opens the entry sheet with name, secret, digits, period and algorithm
- [x] Save is enabled only when the name is non-empty and the secret and parameters are valid
- [x] Pasting an otpauth URI fills the name as `Issuer:Account`, the secret, and any digits, period and algorithm the URI carries; omitted ones take 6, 30 and SHA1
- [x] Pasting a bare Base32 secret fills the secret, normalised to uppercase without padding, and leaves the defaults
- [x] Saving adds the entry, rewrites the file, and the row appears first in the list without a relaunch
- [x] A secret already stored is refused, with a message naming the existing entry
- [x] A HOTP URI, an invalid Base32 secret, digits outside 6|8, a period outside 1–3600, an unknown algorithm and an empty clipboard are each reported in the sheet
- [x] `./test.sh` covers otpauth parsing (defaults, non-default parameters, issuer override, percent-encoded label parts, the colon split), bare secrets, and every rejection above
# mfabar

A macOS menubar app that shows TOTP codes for the MFA secrets the user has stored.

## Language

**Entry**:
One stored MFA account: a name, a secret, and the parameters that generate its codes.
_Avoid_: Item, account, token, record

**Name**:
The display label of an entry, editable and never unique.
_Avoid_: Title, label, remark, account

**Secret**:
The Base32 seed an entry's codes are derived from. Stored in plaintext, never displayed.
_Avoid_: Key, seed, password

**Code**:
The short-lived numeric one-time password an entry produces. Never stored.
_Avoid_: Token, OTP, password

**Period**:
The number of seconds a code stays valid, counted from the epoch.
_Avoid_: Interval, lifetime

**Masked**:
An entry whose code is displayed as dots; nothing reveals the code in place, and clicking still copies it.
_Avoid_: Hidden, protected

**otpauth URI**:
The standard `otpauth://totp/...` text form of an entry, used for import.
_Avoid_: QR code, link
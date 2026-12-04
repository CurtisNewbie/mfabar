# mfabar

A macOS menu bar app that keeps your TOTP codes one click away.

> Not safe for your real second factor: secrets are stored as plain text in `~/.mfabar/secrets.json`, readable by anything that runs as you.

## What it does

The popover lists your entries. Each row shows the name, the current code, the seconds left in its period, and a ring counting down. Clicking the code copies it to the clipboard.

Codes render as dots by default; Mask codes in the gear menu turns that off. A masked code stays masked under the pointer, and clicking it copies the real value.

Add an entry by pasting into the add sheet. It accepts an `otpauth://` URI, a bare Base32 secret, or a QR code image. Rename and delete an entry from its context menu.

## Security

The app keeps every secret as plain text in `~/.mfabar/secrets.json`, with no encryption.

The file is mode `0600` inside a `0700` directory. That keeps other users on the same Mac out. It does not stop you, any process running as you, a copy of the file, or an unencrypted backup. Anyone who reads the file can generate your codes from then on, so treat a leaked `secrets.json` like a stolen phone.

Use it where losing the secret costs you little: throwaway accounts, test fixtures, local services. Keep the accounts you care about in a hardware key or a password manager that encrypts its vault.

## Build

```
./build.sh   # compile, bundle, install to ~/Applications, launch
./test.sh    # run the headless checks
```
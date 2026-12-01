# Secrets stored in plaintext under `~/.mfabar`

mfabar keeps every entry's secret in `~/.mfabar/secrets.json` unencrypted, where pocket
(AES-256-GCM under a master password) encrypted them and kept them in sqlite. Reversing this later
is not a config change: it needs a key-derivation scheme, a migration of every stored entry, and an
unlock step in the UI.

The trade made: the file stays hand-editable and greppable, the app owns no key material and no
unlock state, and the code that reads it stays small. In exchange, anything running as the user can
read every secret, so the file is written `0600` inside a `0700` directory and is never copied
elsewhere. Entries are refused at import when the secret duplicates one already stored, which keeps
a stray paste from adding a second copy of the same seed.
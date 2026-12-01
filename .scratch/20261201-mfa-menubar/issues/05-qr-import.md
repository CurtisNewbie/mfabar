# 05: QR image import

**What to build:** a setup page's QR code is enough. With an image on the clipboard, the same Paste
button decodes the QR and fills the sheet exactly as a pasted URI would. An image with no QR, and a
QR that is not a TOTP URI, each say what went wrong rather than leaving the form untouched.

**Blocked by:** 04.

**Repo:** mfabar

**Status:** done

- [x] Paste with an image on the clipboard decodes its QR and fills the form as a URI paste does
- [x] An image holding no QR code reports that, and the form keeps what it had
- [x] A QR whose payload is not an otpauth TOTP URI reports that, and HOTP payloads are rejected as before
- [x] `./test.sh` covers QR decoding from a PNG fixture and both failure cases
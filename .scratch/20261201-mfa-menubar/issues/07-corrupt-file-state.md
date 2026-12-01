# 07: Corrupt-file state

**What to build:** a broken file never loses data. When `~/.mfabar/secrets.json` cannot be read or
parsed, the popover shows what is wrong and offers to reveal the file in Finder instead of a list,
and nothing can be saved over it until it parses again. Fields the app does not know about are kept
when it next writes the file.

**Blocked by:** 04.

**Repo:** mfabar

**Status:** done

- [x] An unreadable or unparsable file shows an error line and a control that reveals the file in Finder, with no list
- [x] No save is possible in that state, and the file is left byte-identical
- [x] Unknown fields in an otherwise valid file survive the next save
- [x] After the file is repaired by hand, the next launch lists its entries again
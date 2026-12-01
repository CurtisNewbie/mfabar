# 03: Masking, hover reveal, click-to-copy

**What to build:** codes are hidden until wanted. Every row renders its code as dots; hovering a row
reveals that row's code, and leaving it hides it again. Clicking a code — masked or already revealed
— copies the bare digits and the row says "Copied" for about a second before returning. A toggle in
the popover footer switches masking for the whole list and is remembered across launches.

**Blocked by:** 02.

**Repo:** mfabar

**Status:** done

- [x] Every code is masked by default, as dots in the display grouping (`••• •••`, `•••• ••••`)
- [x] Hovering a row reveals only that row's code; leaving hover masks it again
- [x] Clicking a code copies the bare ungrouped digits, whether it was masked or revealed
- [x] The clicked row shows "Copied" for about a second, then returns to its previous masked/revealed state
- [x] The footer toggle switches masking for all rows, and the choice survives a relaunch
- [x] `./test.sh` covers the masked string and the copied string for six- and eight-digit codes
# 01: Menubar shell, empty popover, test harness

**What to build:** the app exists and runs. Launching it puts a single icon in the menubar with no Dock
icon and no app-switcher presence; clicking the icon opens a popover that closes when the user clicks
away, and with nothing stored it says so. The repo can build, install and test itself: one script
compiles the app into a bundle and installs it, another compiles the non-UI logic with a hand-rolled
check harness and reports pass or fail with a meaningful exit status.

**Blocked by:** None (can start immediately).

**Repo:** mfabar

**Status:** done

- [x] `./build.sh` compiles the sources, assembles the app bundle, installs it to `~/Applications` and relaunches the app
- [x] A launch shows one icon-only menubar item and no Dock icon
- [x] Clicking the item opens the popover; clicking outside closes it
- [x] With no stored entries the popover shows an empty-state line
- [x] `./test.sh` compiles the logic layer with the harness, prints one PASS/FAIL line per check, and exits non-zero when any check fails
- [x] Adding a source file and forgetting it in the build script is the only known silent failure mode, and the build script carries that note
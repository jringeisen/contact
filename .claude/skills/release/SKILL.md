---
name: release
description: Build, sign and publish a new version of Contact for the Mac. Use when asked to release, ship, cut or push out a version, or to build the signed zip.
---

# Releasing Contact

A release is a signed and notarized `Contact-<version>.zip` on the GitHub Releases page under the tag `v<version>`.
Every installed game looks there and offers **Update Now**, so a published release reaches all players at once.
**Never publish, push or merge without the owner's go-ahead in this conversation**, and show them the notes first.

## What this Mac needs (once)

- **Godot 4.7.2**, the version releases are built with, not whatever newer editor is used day to day:
  `~/Downloads/godot-4.7.2/Godot.app`. From the official release `4.7.2-stable` of `godotengine/godot`; check it against `SHA512-SUMS.txt`.
- **Its export template** for the Mac: `macos.zip` and `version.txt` from `Godot_v4.7.2-stable_export_templates.tpz`, in
  `~/Library/Application Support/Godot/export_templates/4.7.2.stable/`.
- **`models/motions.res`**, Mixamo's recordings. It is ignored by git and must never be committed or uploaded on its own.
  It is made by `tools/make_motions.tscn` from Mixamo's packs. Without the packs, the copy inside the installed game's
  `Contact.pck` can be taken out (the pack lists each file's place and size), as long as the game does not call it "an older one".
- **Signing**: one "Developer ID Application" certificate in the keychain and the notary login `contact-notary`
  (`xcrun notarytool history --keychain-profile contact-notary` must work). `tools/sign-mac.sh` checks both.

Below, `GODOT` is `~/Downloads/godot-4.7.2/Godot.app/Contents/MacOS/Godot`.

## Steps

1. **Agree on what goes in.** `git log --oneline main..HEAD` shows what is not released yet; say so to the owner. Leave the
   modified `*.import` files of the working folder out of every commit.
2. **Set the version** (`0.32.0` here) in three lines and commit them alone as `Version 0.32.0`:
   `config/version` in `project.godot`, and `application/short_version` and `application/version` in `export_presets.cfg`.
   All three must match the tag, or nobody is offered the update. A version with "test" in it plays on a copy of the profile.
3. **Build in a clean folder**, so the folder the owner plays from is not re-imported by another Godot:

       git worktree add --detach ../contact-release HEAD
       cp models/motions.res ../contact-release/models/
       cd ../contact-release
       GODOT --headless --path . --import          # about 3 minutes

   If `../contact-release` exists already: `git -C ../contact-release checkout --detach <commit>` and import again.
4. **Test on 4.7.2** in that folder. `controls` writes the real `user://settings.cfg`, so copy that file away first and put it back.

       GODOT --headless --fixed-fps 60 --path . res://tests/controls.tscn
       GODOT --headless --fixed-fps 60 --path . res://tests/island.tscn
       GODOT --path . res://tests/big_screen.tscn
       GODOT --path . res://tests/pace.tscn -- 1      # twice: the first run after an import compiles shaders and fails

   The tests with a window need it in front and the computer left alone. Add whatever tests the changes call for (see the README).
5. **Export, sign, notarize** (the export takes about a minute and Apple about three; run the signing in the background):

       mkdir -p build
       GODOT --headless --path . --export-release macOS build/Contact-mac.zip
       bash tools/sign-mac.sh build/Contact-mac.zip build/Contact-<version>.zip

   The script refuses a build without `motions.res`, signs, waits for Apple, staples and checks with `spctl`.
6. **Check the zip**: unpack it somewhere temporary, confirm the version in `Contact.app/Contents/Info.plist`, and start the app once.
7. **Write the notes** as earlier releases do (`gh release view v0.31.0`): what players will notice, in plain words, bold lead-ins,
   and the closing paragraph about Update Now. Show them to the owner with the list of commits.
8. **Only after the owner says so:** get the commits onto `main` the way they ask (earlier versions went through pull requests),
   push, and publish as a normal release, not a draft or pre-release:

       gh release create v<version> build/Contact-<version>.zip --title "Contact <version>" --notes-file <notes> --target <commit on GitHub>

9. **Afterwards:** `gh release view v<version>` shows the asset `Contact-<version>.zip`; the installed game should offer Update Now.
   The build folder can stay for next time, or go with `git worktree remove ../contact-release`.

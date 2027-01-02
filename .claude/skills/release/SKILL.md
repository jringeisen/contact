---
name: release
description: Build, sign and publish a new version of Contact for the Mac. Use when asked to release, ship, cut or push out a version, or to build the signed zip.
---

# Releasing Contact

A release is a signed and notarized `Contact-<version>.zip` on the GitHub Releases page under the tag `v<version>`.
Every installed game looks there and offers **Update Now**, so a published release reaches all players at once.
**Never publish, push or merge without the owner's go-ahead in this conversation**, and show them the notes first.
Their go-ahead to publish also covers tidying up afterwards (steps 10 and 11), as those steps say and no further.

Each version is gathered and released from a branch of its own, `release/<version>`, which the release before it opened (step 11).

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

1. **Agree on what goes in.** On `release/<version>`, `git log --oneline v<last version>..HEAD` shows what is not released yet; say so
   to the owner, with the open pull requests and the branches that are not in it. If `main` has moved on, merge it in. Leave the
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
8. **Only after the owner says so:** push `release/<version>`, bring it to `main` by a pull request with a merge commit (a squash would
   hide which branches are in it), and publish as a normal release, not a draft or pre-release. The target is that merge commit:

       gh release create v<version> build/Contact-<version>.zip --title "Contact <version>" --notes-file <notes> --target <commit on GitHub>

9. **Check it:** `gh release view v<version>` shows the asset `Contact-<version>.zip`; the installed game should offer Update Now.
   Do not go on to the next steps until the release is there.
10. **Delete the branches that went into it.** In the owner's folder (the first in `git worktree list`), pull `main` down, then look at
    every branch, here and on GitHub:

        git switch main && git pull --ff-only && git fetch --prune --tags origin
        git worktree list
        gh pr list --state open --json number,headRefName,baseRefName
        git for-each-ref --format='%(refname)' refs/heads refs/remotes/origin | grep -vE '/(HEAD|main)$' | while read -r ref; do
            name=${ref#refs/heads/}; name=${name#refs/remotes/origin/}; tip=$(git rev-parse "$ref"); verdict=keep
            git merge-base --is-ancestor "$tip" "v<version>^{commit}" &&
                gh pr list --state merged --head "$name" --json headRefOid -q '.[].headRefOid' | grep -q "$tip" && verdict=delete
            echo "$verdict $ref $tip"
        done

    If changes in that folder stop the switch or the pull, leave them and ask the owner. `delete` means that the branch is in the
    release **and** that its merged pull request ends at its last commit. Being in the release is not enough: a branch just started
    from `main` is too, though its work has yet to come. Keep a branch that an open pull request comes from or goes to, whatever it says.

    - A branch that is checked out in another folder cannot be deleted. If `git -C <folder> status --short` shows nothing, let go of it with
      `git -C <folder> switch --detach`, which changes no file. Otherwise keep the branch. Never remove the folder: a session may be using it.
    - Here: `git branch -d <name>`, never `-D`. If git refuses, keep the branch.
    - On GitHub: `git push --force-with-lease=<name>:<tip> origin :<name>`, which deletes nothing if someone has pushed to it since.

    Tell the owner which branches are gone, each with its last commit so that it can be brought back, and which are left and why:
    not merged, more commits since, or never had a pull request. Those are the owner's to decide about.
11. **Open the next release branch** in the owner's folder, from the `main` just pulled, and leave it checked out:

        git switch --no-track -c release/<next version> main
        git push -u origin release/<next version>

    The next version is 0.1 up (`0.33.0`, then `0.34.0`) unless the owner says otherwise. If the branch exists already, check it out and
    merge `main` into it instead. The version number itself is still set in step 2, when it is released.

The build folder can stay for next time, or go with `git worktree remove ../contact-release`.

---
layout: default
title: What the reviews found
parent: Is valt safe?
nav_order: 2
permalink: /safety/reviews/
---

# What the reviews found

In December 2026, before inviting people to try valt, I had Claude, an AI model from Anthropic, review valt and rayvn in
detail, twice. Each review was made in four passes, each of a different part or question. A separate step then checked the
findings against the code, most of them with a script that shows the problem.

**These are not independent audits.** Claude also helped to write the code. They are published so that you can see what was
looked for, what was wrong, and what is still open.

| Review | Of | Findings | Fixed in |
|---|---|---|---|
| 22 December | The versions before valt 0.9.0 and rayvn 0.11.0 | 77 | valt 0.9.0 and 0.10.0, rayvn 0.11.0 to 0.12.0 |
| 25 December | valt 0.10.0 and rayvn 0.12.0, with later changes | 44 | valt 0.11.0 and rayvn 0.13.0 |

One finding of the first review was rejected, and parts of a few others. Not all of the second review's are fixed: see
[Still open](#still-open). Fixes were tested on macOS and Linux, and reviewed again.

## The most serious, all fixed

**Secrets that could reach the disk or other programs**
- During a Bitwarden backup, parts of the unencrypted vault could be written to temporary files on disk, and pressing
  ctrl-c could leave the exported vault behind.
- On a Mac without memory-backed storage, the unencrypted signing key was written to disk while signing.
- bash itself kept some captured secrets in temporary files on macOS.
- If valt was killed while it decrypted a file, what it had decrypted stayed in a hidden directory. The next valt command now
  removes it.
- Part of a passphrase's SHA-1 hash, and the key info for a paper key, were visible to other programs for a moment, in a
  command's arguments.

**Lost data, or backups that weren't complete**
- A Bitwarden backup with missing attachments was reported as made.
- A newer 2FAS export could be deleted as if it were an older one.
- Extracting an archive could overwrite files that were already there, or leave files cut short if the disk filled up.
- `valt archive create` reported success if you declined, with no archive made.

**Recovery that would have failed**
- The command printed on paper keys for comparing the checksum never gave the printed one. **Paper keys made before valt
  0.9.0 should be printed again.**
- Restoring with the Nix recovery command told heirs to run a program they did not have.
- A photo of the QR code that could not be read gave an empty key file, with no error.

**Checks that said too much**
- `valt verify` could say that a signature verified when it had not been checked.
- An error from the breach service was taken as "not found in any breach".
- A signed file was checked and then opened again to decrypt it, so someone who could write to its directory might have
  replaced it in between.

**rayvn**
- A settings file could run commands.
- Anyone who could connect to your computer could have interfered with the sign-in of a rayvn program that uses OAuth.
  valt doesn't.

## Still open

None of these is known to expose a secret or lose data in ordinary use.

- To decrypt exactly what it checked, valt makes a temporary copy of a signed file. If there is no space for one, it warns,
  and opens the file again instead.
- With no network, a Bitwarden backup shows errors from `bw` that are hard to read.
- With no terminal and no key, `valt encrypt` gives the right message, then a second, wrong one.
- With Nix on macOS, the `rayvn-tmp` command is not on the PATH.
- If several containers or computers share the same temporary storage, a rayvn program in one can remove the temporary
  files of a program still running in another.
- Several smaller problems in rayvn's tools for people who write programs with it: tests, lint fixes, new projects.

## What was not covered

- age, minisign, `bw` and the other programs that valt runs.
- Windows, where valt runs only in WSL (Windows' own Linux environment).
- Anything an independent expert would have thought of and Claude did not.

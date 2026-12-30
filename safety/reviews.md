---
layout: default
title: Reviews and known limits
parent: Is valt safe?
nav_order: 2
permalink: /safety/reviews/
---

# Reviews and known limits

## How valt was reviewed

In December 2026, before inviting people to try valt, I had Claude, Anthropic's AI, review valt and rayvn several times,
looking for ways that they could expose secrets, lose data or fail when you need to recover. Most of the reviews used Fable
5.2, the model that Anthropic recommends for demanding reasoning, and the others Opus 5.6. Two of them, one with each
model, started fresh, with only [the prompt that you can use yourself](/valt/safety/#ask-an-ai-to-review-it).

- **The two that started fresh found no malicious code,** and nothing that sends secrets where they shouldn't go.
- **The reviews did find bugs, some of them serious.** All the serious ones are fixed, in valt 0.11.0 and rayvn 0.13.0 or
  the releases before them. Two examples:
  - **A copy of the vault could be left on the disk.** During a backup or restore, valt kept the unencrypted vault in memory,
    but bash, the language valt is written in, was itself writing the entries, passwords included, to a temporary file. It
    deleted the file at once, but deleted data can sometimes be recovered, unless the disk is encrypted. This happened every
    time on a Mac, and with larger vaults on Linux. valt 0.9.0 fixed it, by no longer using the parts of bash that do this with
    the vault, and a test checks that.
  - **Someone else's archive could run a command that valt didn't show.** An archive can say which program restores it. valt
    0.11.0 always shows the exact command first, and runs it for someone else's archive only if you say yes.
- **What they listed is either fixed, or checked and found not to be a problem, or below.** Some smaller points, in tools for
  people who write programs with rayvn and in how a few errors read, are left for later releases.

Fable 5.2 also reviewed [mrld](https://github.com/phoggy/mrld), my program that rates each new passphrase. It found nothing
malicious, but mrld accepted some passphrases that are easy to guess. That is fixed in mrld 0.1.18.

**This is not an independent audit.** Claude also helped to write the code, and nobody independent has audited it yet. This is
also a beta: keep the backups you have now while you try it.

## Known limits

None of these is known to expose a secret or lose data in ordinary use.

**Files and archives**
- A single `.age` file with no signature is decrypted with only a warning, unless you use `--from`. That is on purpose, as
  `age` files from elsewhere have none.
- valt does not notice if someone replaces your newest backup with an older one of yours, or renames a file that you signed.
- The README outside an archive can't be encrypted, and isn't signed. Someone who can change the archive could change its
  instructions, so give people who may need them a copy of their own.

**Temporary storage**
- If valt can't keep the unencrypted vault in memory during a backup, or what is in an archive while it opens or checks it,
  it asks before using the disk. If you agree, and the computer then loses power, that stays on the disk until the next valt
  command removes it.
- valt checks a file's signature and then decrypts it, both from a temporary copy, so that nobody can swap the file in
  between. If there is no space for a copy, it warns you and uses the file itself, so someone who can write to that file could
  swap it in that short time.
- If you have set up containers to share a temporary directory (e.g. Docker with `-v /tmp:/tmp`), or your computers use one on
  a network drive, don't run valt in two of them at once. Each can't see that the other is running, so it may remove the
  other's temporary files as leftovers, and that command could then fail.

**Other programs**
- Programs that valt runs during a Bitwarden backup could read its session key.
- Some ways to restore download a program from GitHub or Homebrew and run it, so you are trusting those accounts, mine
  included.
- valt itself backs up Bitwarden and 2FAS. Other projects built with rayvn can add more sources, such as another password
  manager. If you install one, its code runs inside valt, where it could read your key's passphrase and whatever is being
  backed up, so install only those that you trust as much as valt. `valt sources` lists the sources you have.
- Someone who controls your shell's environment, or your computer, can change what valt does.

## What was not covered

- age, minisign, `bw` and the other programs that valt runs, except mrld.
- Windows, where valt runs only in WSL (Windows' own Linux environment).
- Anything an independent expert would have thought of and Claude did not.

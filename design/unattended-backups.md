# Unattended backups

Status: designed 2026-12-12, **not built**. Agreed in principle, then deferred: for now, the README explains why
backups aren't unattended ("Why Backups Aren't Unattended"), and the pages home page links to it. Build this only if
people ask for it.

## Why not by default

A backup needs secrets only its owner holds:

- **The key's passphrase.** Every backup is signed with the owner's private key, which only the passphrase unlocks.
  Encrypting needs only public keys.
- **The Bitwarden master password**, to unlock the vault for `bw export`. An API key (`BW_CLIENTID`,
  `BW_CLIENTSECRET`) skips the login, not the unlock.
- **A person, for 2FAS**, whose exports can only be made in the app (it is a snapshot source: the kept copy is used,
  with a warning after `snapshotMaxAge` days).

Running with no one present means storing those secrets where a job can read them, as the same user, on the computer
that also holds the key file and probably the backups. Then anything running as that user (malware, a compromised
tool, someone at the unlocked computer) gets the key and passphrase, which decrypt *every* backup ever made, the
vault's master password, and the means to sign forged backups. Typed secrets are never stored, so a lost or stolen
computer, or a copy of its disk, opens nothing.

## The concern that shaped the design

Offering this risks users who don't understand the trade-off putting themselves at risk. So the design limits **what
is at stake**, not only who opts in, and adds friction and visible warnings.

## Design

1. **The main key's passphrase is never stored, by design.** Unattended backups are encrypted to the owner's public
   key (no secret needed) and signed by a separate **unattended signing key**, made for that machine. Only that key is
   stored. A compromise can then forge a signature, but decrypt nothing. Restore says which key signed a backup
   ("signed by alex's unattended key on laptop, not by alex's key"), so the owner can decide whether to trust it.
2. **`valt backup --unattended`** never asks anything:
   - answers yes to the sources' questions (`-y`);
   - fails at once, clearly, if a setting is missing (`backupSources`, `backupDir`, source settings) or a secret is
     unavailable, never falling back to asking;
   - plain log lines, no spinners;
   - exit codes: done, done with warnings (e.g. the 2FAS copy is old), failed;
   - optionally a desktop notification at the end (`osascript` on macOS, `notify-send` on Linux).
3. **Secrets come from commands the user configures** (the "command provider"), one setting per secret, holding a
   command, never the secret, e.g.:

   ```bash
   # valt.conf
   bitwardenPasswordCommand=(security find-generic-password -s valt-bitwarden -a alex -w)
   unattendedKeyPassphraseCommand=(op read 'op://Private/valt unattended key/password')  # if that key has one
   ```

   - The setting is a list (an argument array), run directly without a shell; pipes need `bash -c '...'`.
   - Run with no terminal and a time limit; stdout read into a variable, trailing newline removed; never written to a
     file or log, never passed as an argument (visible in `ps`). Failure or empty output means no secret, an error in
     `--unattended`. Stderr passes through.
   - Used as typed secrets are: `_age --passphrase-var`, and `bw unlock --passwordenv` with the variable set only for
     that call (as `VALT_BITWARDEN_DEV_PASSWORD` is used today).
   - valt refuses to run them unless valt.conf is owned by the user and writable by no one else (as ssh does).
   - Examples for the docs: 1Password `op read ...` (needs a service account token unattended), `pass show ...`
     (needs gpg-agent unlocked), macOS `security find-generic-password ... -w`, Linux `secret-tool lookup ...`,
     Bitwarden Secrets Manager `bash -c 'bws secret get UUID --output json | jq -r .value'` (needs
     `BWS_ACCESS_TOKEN`). Each needs some secret of its own stored somewhere; the docs say where.
   - Used only with `--unattended`, unless a setting says to use them always.
4. **`valt unattended check`** runs each command and says whether it gave a secret and whether that secret works
   (unlocks the key, unlocks the vault), never showing it or its length. Possibly also `valt unattended remove`.
5. **Friction and visibility:**
   - **No setup wizard.** The user makes the unattended key and writes the command settings themselves, from one
     documented page. Anyone who can set up `op read` or a keychain item likely understands storing a secret.
   - `valt config` shows a warning line while unattended backups are set up.
   - Each unattended backup records that it was made unattended, and restore points it out.
   - Nothing risky is a default; no secret is used unless the user set a command.
6. **Later, if wanted:** retention (a `backupKeep` setting, keeping the last N backups) and a scheduling helper
   (`valt unattended schedule DAILY|WEEKLY`, writing a launchd agent or a systemd user timer).

## Decided against

- **A built-in keychain or Bitwarden Secrets Manager provider.** The command provider covers both, and every other
  secrets tool, with very little code.
  - The keychain (`security`, `secret-tool`) is tied to one machine and locked while logged out, but `secret-tool`
    needs a desktop D-Bus session, which cron, systemd timers and headless servers usually lack.
  - Secrets Manager (`bws`) works headless, is revocable remotely, can be scoped read-only with an expiry, and serves
    many machines. But its access token must still be stored locally, works from anywhere if stolen, needs an
    organization and the network, and keeping a Bitwarden backup's secrets in the same Bitwarden account is circular.
- **Storing the main key's passphrase**, by any means. That is the catastrophic case: it opens every past backup.
- **Leaving it out entirely** was weighed too: people who want automation build it anyway, often with the passphrase
  in a plain text script, which is worse than any of the above.

## Notes

- `rayvnTest_ValtKeyPassphrase` is a test hook that, if exported, supplies the passphrase silently. It is not a
  feature; this design would be the supported way.
- Settings are never secrets: the command settings hold commands only.

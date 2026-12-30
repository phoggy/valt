---
layout: home
title: Home
nav_order: 1
---

<img class="only-light" src="{{ '/assets/images/valt-logo.svg' | relative_url }}" alt="valt" width="140">
<img class="only-dark" src="{{ '/assets/images/valt-logo-dark.svg' | relative_url }}" alt="valt" width="140">
{: .page-logo}

Public key encryption and signing for files, archives and backups, e.g. of your
[Bitwarden](https://bitwarden.com/) vault and 2FA tokens, using [age](https://age-encryption.org/) and
[minisign](https://jedisct1.github.io/minisign/), both with **post-quantum** keys. Designed so that what you encrypt
today can still be opened years, or decades, from now: by you, or by the people who come after you, such as your heirs,
your executor and whoever helps them. Built on [rayvn](/rayvn).

That goal shapes the design:

- **A paper key for your successors.** valt creates a passphrase-protected key pair, plus a printable *paper key*: a
  PDF that backs up the key and explains, step by step, how to use it
  ([see a sample](/valt/assets/sample-paper-key.pdf)).
- **Recovery without valt, or expertise.** One [Nix](https://nixos.org/download/) command recovers your files, with
  the versions of valt and its tools that were tested together, and installs nothing (see [Recovery](#recovery)). The
  paper key also explains how to recover with `age` and `tar` alone.
- **Standard, long-lived tools.** Files are encrypted with age and signed with minisign, open formats with more than
  one implementation, and archives are tar files. valt itself is written in bash: ubiquitous, stable and small,
  maintained and improved for decades, and almost elemental in computing, so it should be around long into the future.
  As a script, valt is also readable: anyone can check what it does, or ask an AI assistant to explain it (they are
  fluent in bash).
- **Post-quantum from the start.** Keys are always age's hybrid of ML-KEM-768 and X25519, so files encrypted today stay
  protected against future quantum computers, even if recorded now and attacked later. Signatures use SLH-DSA (with
  minisign 2.0 or later), so that they still prove who made a file when it is checked years from now (see the
  [design notes](/valt/api/valt-keys#design-notes)).
- **Tampering is detected.** Files are encrypted to your own key (and optionally to others), and signed, so that any
  change is detected on decryption. Any number of files and directories can be kept together in a signed, encrypted
  [*secure archive*](/valt/api/valt-archive#secure-archives).
- **Backups for recovery.** `valt backup` gathers what someone needs to recover into one signed, encrypted backup,
  from *sources* such as your Bitwarden vault, attachments included, and your authenticator app's tokens (see
  [Backups](#backups)).

**valt handles your most valuable secrets, so be wary of it.** [Is valt safe?](/valt/safety/) says what it can see, what it
does with that, how to try it with nothing at stake, and how to check it yourself.

## First Look

```bash
valt setup                         # the guide, then your key pair: USER.key and USER.pub, and its paper key
valt keys --name work              # create another key pair, work.key and work.pub, and its paper key
valt encrypt taxes.pdf             # writes taxes.pdf.age and taxes.pdf.age.minisig2, and keeps taxes.pdf
valt decrypt taxes.pdf.age -o t.pdf  # verifies the signature, writes t.pdf (without -o: taxes.pdf, if it is gone)
valt archive create -C ~/docs .    # writes USER-TIMESTAMP.valt and a shareable .valt.pub
valt decrypt USER-TIMESTAMP.valt   # verifies and extracts into the current directory
valt pass-check -u file            # rates a passphrase and checks it against known breaches
valt backup bitwarden 2fas         # backs up a Bitwarden vault and 2FAS tokens into one archive
```

- Until you have a key, the commands that need one start with setup, which offers the [guide](/valt/guide/) and
  creates your key. Then valt reminds you, after the commands you run, to finish what makes your files recoverable:
  printing and storing the paper key, and backing up your private key.
- Keys are named after your user name, e.g. `alex.key` and `alex.pub` for user `alex` (or another name with
  `--name`), so that the public keys you share, and the ones others share with you, say whose they are. Your first key
  is the default; most commands take `-i KEY_FILE` to use another.
- Your own key is always a recipient. Add others with `-r AGE_PUBLIC_KEY` or `-R their.pub`, or leave yours out with
  `--no-self`.
- The private key is only as safe as its passphrase, so `valt setup` and `valt keys` reject weak or breached ones.
  `valt passphrase` generates strong, memorable ones.
- An archive can say how to restore it, in its [manifest](/valt/api/valt-archive#manifests): a backup made with
  `valt backup` is restored with `valt restore`, which `valt decrypt` then offers (installed, or with Nix or Homebrew)
  rather than extracting its files.
- **Back up your private key.** It is encrypted with its passphrase, so copies are safe to keep: put one in a password
  manager, on a USB drive or in cloud storage. Without a copy, losing your computer leaves only the paper key.

See the [CLI reference](/valt/cli/) for every command and option.

## Install

With [Homebrew](https://brew.sh):

```bash
brew tap rayvn-central/tap
brew trust --tap rayvn-central/tap
brew install valt
```

Homebrew installs formulae from taps other than its own only once you trust them, hence `brew trust`.

Or with [Nix](https://nixos.org/download/):

```bash
nix profile add github:phoggy/valt/release
```

See the [README](https://github.com/phoggy/valt#installation) for installing Nix, upgrading and other options.

## Tab Completion

The first time you run valt in a terminal, it may offer to add a line or two to your shell's start-up files (`~/.zshrc`,
or `~/.bashrc` and `~/.bash_profile`), so that the tab key completes its commands and options. It shows you the exact lines,
changes nothing unless you say yes, and asks only once. They are marked "added by rayvn", the library valt is built with. To undo
it, delete them.

See the [README](https://github.com/phoggy/valt#tab-completion) for adding them yourself.

## Backups

`valt backup` makes one signed, encrypted backup of several *sources*, each a kind of data that matters for recovery,
so that whoever restores it has everything in one place:

```bash
valt sources                       # list the sources, and what each backs up
valt backup bitwarden 2fas         # back up a Bitwarden vault and 2FAS tokens
valt restore backup-TIMESTAMP.valt # restore every source in it
```

- **Sources.** valt has `bitwarden`, for a [Bitwarden](https://bitwarden.com) vault with its attachments (see the
  [README](https://github.com/phoggy/valt#bitwarden) for logging in and restoring), and `2fas`, for
  [2FAS](https://2fas.com) authenticator tokens. That set is not fixed: anyone can add a source, in a project of their
  own or in valt (see below). Your first backup asks which sources to back up when you name none, and which directory to write backups to, and saves the answers as settings (see
  [Settings](/valt/cli/#settings)). Backups are named `backup-TIMESTAMP.valt`; `-o` and `-n` choose another directory
  and name for one backup.
- **Tools a source needs** that valt does not install, such as the Bitwarden CLI, are checked before anything else:
  valt offers to install a missing one (with Homebrew or Nix, as valt was installed), or says where to get it.
- **Questions first.** Every source asks its questions, logs in and checks what it needs before anything is written,
  and your passphrase is asked for once, so a backup is never left waiting halfway for an answer.
- **Source settings**, such as which vault item holds the 2FAS export password, are asked for the first time and
  saved as settings too (see `valt config`). They are never secrets.
- **Exports made by hand.** Some data can only be exported from its app. For 2FAS, export a backup with a password
  (Settings → 2FAS Backup → Export), keep the password in your vault, and copy the export to your Downloads folder.
  The next backup offers to take it: it keeps it encrypted to your key in `~/valt-sources/`, deletes it from Downloads,
  and uses the kept copy in later backups, warning once it is more than 90 days old (`valt config snapshotMaxAge DAYS`
  changes that). Export again when you add tokens.
- **Restoring** puts each source back: a Bitwarden vault into an empty vault, and a 2FAS export, still encrypted, into
  `BACKUP-restored/`. Then it says how to finish, e.g. how to open the export, and where the restored vault keeps its
  password.
- **Adding a source.** Anything whose data matters for recovery can be a source: a source is a small bash library of
  *hooks* that get its data and put it back, and valt does the rest. Run `rayvn new backup-source NAME` in a
  [rayvn](/rayvn) project of your own that depends on valt: once its command is on the PATH, valt finds its sources.
  Or, for data many people would back up, run it in a checkout of valt and propose the source by pull request at
  [github.com/phoggy/valt](https://github.com/phoggy/valt). The template documents each step,
  [valt/source](/valt/api/valt-source) describes the hooks, and the
  [README](https://github.com/phoggy/valt#adding-sources) says more.
- **Sources are code** that runs inside valt while it holds your key's passphrase, so only install projects whose
  sources you trust.
- **Never unattended.** A backup is made only while you are there to give your passphrase, never on a schedule: the
  secrets it needs would otherwise have to be stored on your computer, where anything running as you could read them
  and open every backup you have made. The [README](https://github.com/phoggy/valt#why-backups-arent-unattended)
  explains why.

For each command's options, see [Backups](/valt/cli/#backups) in the CLI reference.

## Recovery

*Recovery* is what someone else does to get at your files when you can't: typically an heir, an executor or a person
helping them, using your paper key and its passphrase to decrypt a file or extract an archive you left. They don't need
valt installed, only [Nix](https://nixos.org/download/):

```bash
nix run github:phoggy/valt#recover -- decrypt FILE -i KEY_FILE
```

We suggest this for recovery, rather than installing valt, because it doesn't depend on what the computer has (Nix runs
valt with exactly the versions of age and its other tools that valt pins and has tested together), it installs nothing,
and it does only what recovery needs.

The paper key ([sample](/valt/assets/sample-paper-key.pdf)) explains this step by step, how to rebuild the key file from its QR code or printed text, and how to
recover without Nix, using `age` and `tar` directly.

## Best Practices

Your files stay private as long as no one gets all three of: the encrypted files (archives, `.age` files, backups),
your private key (the key file, or the paper key) and its passphrase. Any two are not enough. These practices keep
the three apart, while making sure the right people can still bring them together.

- **Keep encrypted files apart from the paper key.** For example, archives and backups on a NAS or in cloud storage,
  and the paper key in a fire safe or a safe deposit box, so that no single theft or loss gets both.
- **A paper key with the passphrase written on it is a complete key.** If you write the passphrase on a copy (see
  [where to keep the passphrase](https://rayvn.ink/valt/guide/#where-to-keep)), keep that copy in your most secure
  place, never with your encrypted files, and give out copies with a note saying where to find it instead.
- **Use a strong passphrase:** one from `valt passphrase`, or checked with `valt pass-check`. Keep it in your head, or
  somewhere apart from the paper key.
- **A password manager is a good place for the passphrase, but not the only one.** Its emergency access can let
  someone you choose reach it. But a disaster that takes your computer may take the password manager too, e.g. if its
  two-step login is on a lost phone, so keep another copy you can reach without it: memorized, or in a sealed envelope.
- **Type the passphrase only on a computer you trust.** Malware that captures it, and finds your key file and encrypted
  files on the same computer, gets everything. To recover, use your own computer, or that of someone you trust, not a
  shared or public one.
- **Practice a recovery.** Once in a while, say yearly, open an archive using only a paper key and its passphrase, the
  way someone else would (see Recovery). It shows that the passphrase still works, the QR code still scans and the
  instructions still make sense, while you can still fix them.
- **Regenerate the paper key when its information changes** (`valt paper`), and destroy the old copies.

## Libraries

### Encryption

| Library | Description |
|---|---|
| [valt/keys](/valt/api/valt-keys) | Key pair generation, verification and recipients. |
| [valt/encrypt](/valt/api/valt-encrypt) | Encryption with public keys or a passphrase. |
| [valt/decrypt](/valt/api/valt-decrypt) | Decryption with a private key or a passphrase. |
| [valt/sign](/valt/api/valt-sign) | File signing and verification with valt keys. |
| [valt/archive](/valt/api/valt-archive) | Signed, encrypted secure archives of files and directories. |

### Writing Backup Sources

For a project that adds its own backup source (see [Backups](/valt/#backups)), as valt's own `bitwarden` and `2fas`
are.

| Library | Description |
|---|---|
| [valt/source](/valt/api/valt-source) | Backup sources, the helpers their hooks use, and making and restoring backups of them. |
| [valt/snapshot](/valt/api/valt-snapshot) | Snapshot sources: data exported by hand, kept encrypted between backups. |

### Paper Keys

| Library | Description |
|---|---|
| [valt/paper-keys](/valt/api/valt-paper-keys) | Paper key PDF generation from your key info, and reminders to keep it current. |
| [valt/key-info](/valt/api/valt-key-info) | The paper key's personal information (the key info file), and filling it in. |

### Passwords

| Library | Description |
|---|---|
| [valt/password](/valt/api/valt-password) | Password and passphrase generation, secure input and strength estimates. |
| [valt/pwned](/valt/api/valt-pwned) | HaveIBeenPwned breach checking. |

### Internals

These libraries are part of valt's own implementation, such as its `bitwarden` and `2fas` backup sources: their
functions are not meant to be called from your scripts, and may change in any release.

| Library | Description |
|---|---|
| [valt/bitwarden](/valt/api/valt-bitwarden) | Bitwarden vaults, with the Bitwarden CLI: logging in, exporting with attachments, and restoring. |
| [valt/source-2fas](/valt/api/valt-source-2fas) | The 2fas backup source: 2FAS authenticator tokens. |
| [valt/source-bitwarden](/valt/api/valt-source-bitwarden) | The bitwarden backup source: a Bitwarden vault, with its attachments. |
| [valt/settings](/valt/api/valt-settings) | valt's settings, kept in valt.conf in the valt config directory and shown and changed with 'valt config' (see defineSetting in rayvn/config): the default key, the backup preferences, and the backup sources' settings. |
| [valt/guide](/valt/api/valt-guide) | valt's guide to keys, passphrases and the paper key (etc/guide.html): installed with valt, so that it can be read offline and matches the version installed. Opening it, the essentials for when it cannot be opened, and the web site's copy, which is made from it. |

## Related Projects

- [rayvn](/rayvn) — the shared library framework valt is built on
- [wardn](https://github.com/phoggy/wardn) — formerly valt's companion for Bitwarden vault backups, now part of valt (see [Backups](#backups))

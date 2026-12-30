<picture>
  <source media="(prefers-color-scheme: dark)" srcset="etc/valt-logo-dark.svg">
  <img src="etc/valt-logo.svg" alt="valt" width="140">
</picture>

<br><br>

Public key encryption and signing for files, archives and backups, e.g. of your
[Bitwarden](https://bitwarden.com/) vault and 2FA tokens, using [age](https://age-encryption.org/) and
[minisign](https://jedisct1.github.io/minisign/), both with **post-quantum** keys. Designed so that what you encrypt
today can still be opened years, or decades, from now: by you, or by the people who come after you, such as your heirs,
your executor and whoever helps them.

**Wary of trusting it with your secrets?** You should be: [Is valt safe?](https://rayvn.ink/valt/safety/) says what valt can
see, how to try it with nothing at stake, and how to check it yourself.

That goal shapes the design:

- **A paper key for your successors.** valt creates a passphrase-protected key pair, plus a printable "paper key" PDF
  that backs up the key and explains, step by step, how to use it
  ([see a sample](https://rayvn.ink/valt/assets/sample-paper-key.pdf)).
- **Recovery without valt, or expertise.** One [Nix](#install-with-nix) command recovers your files, with the versions of
  valt and its tools that were tested together, and installs nothing (see [Recovery](#recovery)). The paper key also
  explains how to recover with `age` and `tar` alone.
- **Standard, long-lived tools.** Files are encrypted with age and signed with minisign, open formats with more than
  one implementation, and archives are tar files. valt itself is written in bash: ubiquitous, stable and small,
  maintained and improved for decades, and almost elemental in computing, so it should be around long into the future.
  As a script, valt is also readable: anyone can check what it does, or ask an AI assistant to explain it (they are
  fluent in bash).
- **Post-quantum from the start.** Keys are always age's hybrid of ML-KEM-768 and X25519, so files encrypted today stay
  protected against future quantum computers, even if recorded now and attacked later. Signatures use SLH-DSA (with
  minisign 2.0 or later), so that they still prove who made a file when it is checked years from now (see the
  [design notes](https://rayvn.ink/valt/api/valt-keys#design-notes)).
- **Tampering is detected.** Files are encrypted to your own key (and optionally to others), and signed, so that any
  change is detected on decryption. Any number of files and directories can be kept together in a signed, encrypted
  [secure archive](https://rayvn.ink/valt/api/valt-archive#secure-archives).
- **Backups for recovery.** `valt backup` gathers what someone needs to recover into one signed, encrypted backup,
  from *sources* such as your Bitwarden vault, attachments included, and your authenticator app's tokens (see
  [Backups](#backups)).

## Installation

valt can be installed with [Homebrew](https://brew.sh) or [Nix](https://nixos.org/): see
[Install with Homebrew](#install-with-homebrew) or [Install with Nix](#install-with-nix) below.

## Commands

| Command | Description |
|---------|-------------|
| `valt setup` | Get started: the guide to keys and passphrases, then your key pair and its paper key. |
| `valt guide` | Open the guide to keys, passphrases and the paper key ([online](https://rayvn.ink/valt/guide/)), installed with valt. |
| `valt keys` | Create a key pair with an encrypted private key and a paper key as backup. |
| `valt paper` | Create or regenerate the paper key ([sample](https://rayvn.ink/valt/assets/sample-paper-key.pdf)) for an existing key pair. |
| `valt key-info` | Fill in the paper key's personal information (`key-info.json`, shared by your keys, or a key's own) in a web page, or your editor. |
| `valt encrypt FILE` | Encrypt and sign a single file. |
| `valt decrypt FILE` | Decrypt a file, or verify and extract a [secure archive](https://rayvn.ink/valt/api/valt-archive#secure-archives). |
| `valt archive create INPUT...` | Create a signed, encrypted archive of files and directories. |
| `valt archive verify ARCHIVE` | Verify both signatures of a secure archive without extracting it. |
| `valt archive extract ARCHIVE` | Verify and extract a secure archive. Existing files are replaced only with `--force`. |
| `valt backup [SOURCE...]` | Back up one or more sources, e.g. a Bitwarden vault and 2FAS tokens, into one secure archive (see [Backups](#backups)). |
| `valt restore BACKUP [SOURCE...]` | Restore a backup made with `valt backup`: every source in it, or those named. |
| `valt sources` | List the backup sources, with what each backs up. |
| `valt verify [FILE...]` | Verify a key pair (the private key decrypts, and matches its public key), and optionally encrypted files and secure archives. |
| `valt public-key [KEY_FILE]` | Recreate a lost public key file (`.pub`) from its private key. |
| `valt default-key [KEY_FILE]` | Show or set the default private key file, used when no key is given. |
| `valt config [NAME [VALUE...]]` | Show or change valt's settings: the default key, backup preferences and more. |
| `valt passphrase` | Generate random passphrases to choose from. |
| `valt password` | Generate a random password. |
| `valt pass-check` | Check a password or passphrase: rate its strength, and look it up in known data breaches. |

An archive can say what it is and how to restore it, in its
[manifest](https://rayvn.ink/valt/api/valt-archive#manifests): a backup made with `valt backup`, for example, is
restored with `valt restore`, which puts each source back, not by extracting its files. `valt decrypt` then offers to
restore it that way, with the program that made it if it is installed, or with Nix or Homebrew; add `--extract` to
extract its files instead.

Use `valt COMMAND --help` for details. Commands that need a private key use `-i KEY_FILE`, or the default key: the
`VALT_KEY_FILE` environment variable, else the key set with `valt default-key` (your first key, unless you change
it), else `USER.key` in the valt config directory.

## Quick Start

```bash
valt setup                         # the guide, then your key pair: USER.key and USER.pub, and its paper key
valt keys --name work              # create another key pair, work.key and work.pub, and its paper key
valt paper                         # (re)generate the first key's paper key after changing your key info
valt encrypt taxes.pdf             # writes taxes.pdf.age and taxes.pdf.age.minisig2, and keeps taxes.pdf
valt decrypt taxes.pdf.age -o t.pdf  # verifies the signature, writes t.pdf (without -o: taxes.pdf, if it is gone)
valt archive create -C ~/docs .    # writes USER-TIMESTAMP.valt and a shareable .valt.pub
valt decrypt USER-TIMESTAMP.valt   # verifies and extracts into the current directory
```

Until you have a key, the commands that need one start with setup, which offers the guide (installed with
valt, so it works offline; also [online](https://rayvn.ink/valt/guide/)) and creates your key.

The paper keys are made if your key info is complete (see `valt key-info`). Your keys are in `~/.config/valt`, with your
public key, the one to give to others, in `USER.pub`.

Keys are named after your user name, e.g. `alex.key` and `alex.pub` for user `alex` (or another name with `--name`),
so that the public keys you share with others, and theirs, say whose they are.

**Back up your private key.** `USER.key` is encrypted with your passphrase, so copies are safe to
keep: put one in a password manager, on a USB drive or in cloud storage. Without a copy, losing your
computer leaves only the paper key to recover your files with.

To encrypt for someone else as well, add `-r AGE_PUBLIC_KEY` or `-R their.pub` (both can be
repeated). Use `--no-self` to leave your own key out. Give them your own public key file, `USER.pub`, too: they need it
to check that the file is from you:

```bash
valt encrypt letter.txt -R bob.pub                # alex sends bob letter.txt.age and letter.txt.age.minisig2
valt decrypt letter.txt.age --from alex.pub       # bob checks alex's signature, then decrypts it with his own key
```

`--from` works for archives and backups as well. Without it, valt opens only what you signed yourself. Get the public
key file from the person in a way you trust: anyone could send you one and say that it is someone else's.

## Backups

`valt backup` makes one signed, encrypted backup of several *sources*, each a kind of data that matters for recovery,
so that whoever restores it has everything in one place:

```bash
valt sources                       # list the sources, and what each backs up
valt backup bitwarden 2fas         # back up a Bitwarden vault and 2FAS tokens
valt restore backup-TIMESTAMP.valt # restore every source in it
```

- **Sources.** valt has `bitwarden`, for a [Bitwarden](https://bitwarden.com) vault with its attachments (see
  [Bitwarden](#bitwarden)), and `2fas`, for [2FAS](https://2fas.com) authenticator tokens. That set is not fixed:
  anyone can add a source, in a project of their own or in valt (see [Adding Sources](#adding-sources)). Your first backup asks which sources to back up when you name none, and which directory to write
  backups to, and saves the answers as settings (see [Settings](#settings)). Backups are named
  `backup-TIMESTAMP.valt`; `-o` and `-n` choose another directory and name for one backup.
- **Tools a source needs** that valt does not install, such as the Bitwarden CLI, are checked before anything else:
  valt offers to install a missing one (with Homebrew or Nix, as valt was installed), or says where to get it.
- **Questions first.** Every source asks its questions, logs in and checks what it needs before anything is written,
  and your passphrase is asked for once, so a backup is never left waiting halfway for an answer.
- **Source settings**, such as which vault item holds the 2FAS export password, are asked for the first time and
  saved as settings too. They are never secrets.
- **Exports made by hand.** Some data can only be exported from its app. For 2FAS, export a backup with a password
  (Settings → 2FAS Backup → Export), keep the password in your vault, and copy the export to your Downloads folder.
  The next backup offers to take it: it keeps it encrypted to your key in `~/valt-sources/`, deletes it from Downloads,
  and uses the kept copy in later backups (the 2 before it are kept there too, but not backed up), warning once it is more than 90 days old (`valt config snapshotMaxAge DAYS`
  changes that). Export again when you add tokens. In a backup made for others too (`-R THEIR.pub`), they can open it as
  well.
- **Restoring** puts each source back: a Bitwarden vault into an empty vault, and a 2FAS export, still encrypted, into
  `BACKUP-restored/`. Then it says how to finish, e.g. how to open the export, and where the restored vault keeps its
  password.
- **Sources are code** that runs inside valt while it holds your key's passphrase, so only install projects whose
  sources you trust.

### Bitwarden

The `bitwarden` source exports your own vault, attachments included, with the
[Bitwarden CLI](https://bitwarden.com/help/cli/) (`bw`), and restores it into an empty vault. (It was
[wardn](https://github.com/phoggy/wardn)'s, which is now part of valt: backups made with wardn 0.3 or later restore with
`valt restore`, and older ones with `nix run github:phoggy/wardn/v0.3.2#restore -- restore BACKUP -i KEY`.)

- **Is it safe?** See [what valt can see](https://rayvn.ink/valt/safety/) of your account and vault, and how to
  [try it](https://rayvn.ink/valt/safety/try/) with a throwaway account.
- **The Bitwarden CLI** is needed only for this source, so it is not installed with valt: the first backup offers to
  install it (`brew install bitwarden-cli`, or on Linux `nix profile add nixpkgs#bitwarden-cli`).
- **The server** is asked for once, as a setting: choose Bitwarden's US cloud (`https://vault.bitwarden.com`), its EU
  cloud (`https://vault.bitwarden.eu`), or type your own server's address.
  A backup records it, and a restore uses it: set `VALT_BITWARDEN_SERVER` to restore to another.
- **What is left out:** Bitwarden's export has only your own vault, so items shared through an organization (e.g. a
  family plan), and those in the trash, are not backed up. The backup's summary says how many there are.
- **Attachments** are all backed up, or there is no backup: if one still cannot be downloaded after a few tries, the
  backup stops, and says which.
- **Logging in** is done by Bitwarden's own CLI, so it is `bw`, not valt, that asks for your email address and master
  password: valt never sees that password. With a
  [personal API key](https://bitwarden.com/help/personal-api-key/), only your master password is asked for. Set it in
  your environment, with your account's email address, which the key does not include:

  ```bash
  export BW_CLIENTID=user.xxxxxxxx BW_CLIENTSECRET=xxxxxxxx VALT_BITWARDEN_EMAIL=alex@example.com
  ```

  Unset them to log in with your email address and master password instead.
- **The unencrypted export** is kept only in memory-backed storage while valt works, never on disk, unless none is
  available and you agree (see [RAM-backed Temp Storage](#optional-ram-backed-temp-storage)).
- **Restoring with only Nix**, on Linux:

  ```bash
  nix shell nixpkgs#bitwarden-cli github:phoggy/valt/release -c valt restore BACKUP_FILE -i KEY_FILE
  ```

  On macOS, Nix cannot build the Bitwarden CLI: install it with Homebrew, then run
  `nix run github:phoggy/valt/release -- restore BACKUP_FILE -i KEY_FILE`.

### Adding Sources

valt's sources are not a fixed set. Anything whose data matters for recovery can be one: another password manager,
another authenticator app, notes, documents or settings. A source is a small bash library of functions, called
*hooks*: one gets its data, another puts it back, and the others describe it and ask its questions. valt does the
rest. It asks every question first, encrypts and signs, records the source in the backup's manifest, and runs the
restore. [valt/source](https://rayvn.ink/valt/api/valt-source) describes the hooks.

There are two ways to add a source:

- **In a project of your own.** Create a [rayvn](https://rayvn.ink/rayvn) project with `rayvn new project NAME`, add
  valt to the dependencies in its `flake.nix`, and run `rayvn new backup-source NAME` in it. That creates
  `lib/source-NAME.sh` and a test. As created, the source is a working *snapshot source*, for data exported by hand
  (as 2FAS is), and the template documents each step. Once the project's command is on the PATH, valt finds its
  sources, whether you installed the project with Homebrew or Nix, or use a checkout. `valt sources` lists them as
  `PROJECT/NAME`, and `valt backup NAME` backs one up. Publish the project as you would any rayvn project, so that
  others can install it too. To restore a backup that holds the source's data, the project must be installed: if it
  isn't, the restore says so before restoring anything.
- **In valt itself, by pull request.** For data that many people would back up, propose the source for valt: open an
  issue or a pull request at [github.com/phoggy/valt](https://github.com/phoggy/valt). Make it the same way, with
  `rayvn new backup-source NAME` in a checkout of valt, which creates `lib/source-NAME.sh` and
  `test/test-source-NAME.sh`. valt's own sources are installed with valt, so restoring one needs nothing more, and they
  are named without a project, e.g. `bitwarden`.

Either way, a source runs inside valt while it holds your key's passphrase. Only install projects whose sources you
trust, and expect a source proposed for valt to be reviewed with that in mind.

### Why Backups Aren't Unattended

valt makes a backup only while you are there to answer it, never on a schedule or with no one present. This is
deliberate. A backup needs secrets that only you hold:

- **Your key's passphrase.** Every backup is signed with your private key, which only the passphrase unlocks.
  (Encrypting needs only your public key.)
- **Your Bitwarden master password**, to unlock the vault for its export. An API key skips the login, but not the
  unlock.
- **You, for 2FAS**, whose exports can only be made in the app.

To back up with no one present, those secrets would have to be stored where a scheduled job could read them. That
place would be the same computer that holds your key file and, most likely, your backups. Anything else running as you
could then read them too: malware, a compromised tool or plugin, or someone at your unlocked computer. All three of the
things that keep your files private (see [Best Practices](#best-practices)) would then be on one computer, readable
without you. Whoever got them would have:

- **your key and its passphrase**, which decrypt *every* backup you have made, including the copies already in cloud
  storage or on a NAS;
- **your vault's master password**;
- **the means to sign backups as you**, so a forged backup would pass as genuine.

A backup made while you are there doesn't have this weakness. The passphrase and master password are typed, used and
never stored, so a lost or stolen computer, or a copy of its disk, can't open your backups. So valt asks you each time.
Backing up by hand, say monthly, and whenever you change something important, keeps every backup as safe as your
passphrase.

## Settings

valt keeps its settings in `~/.config/valt/valt.conf`: the default key, which sources to back up, where backups go,
and each source's settings. `valt config` lists them, with what each is for, its value and where that comes from:

```bash
valt config                          # list the settings
valt config backupDir ~/backups      # change one
valt config backupSources bitwarden 2fas
valt config --unset backupDir        # remove one, so that its default (or question) applies
valt config --edit                   # or edit the file: comments you add are kept
```

An environment variable overrides a setting, e.g. `VALT_BACKUP_DIR` for `backupDir`: `valt --help`, `valt backup
--help` and `valt restore --help` list them. Settings are never secrets.

## Recovery

*Recovery* is what someone else does to get at your files when you can't: typically an heir, an executor or a person
helping them, using your paper key (or your private key file) and its passphrase to decrypt a file or extract an archive
you left. They don't need valt installed, and shouldn't have to learn it. With [Nix](https://nixos.org/download/), one
command does it:

```bash
nix run github:phoggy/valt#recover -- decrypt FILE -i KEY_FILE
```

The first run downloads what it needs, which takes about 2 GB of disk space and can take several minutes; later runs start at once.

We suggest this for recovery, rather than installing valt, because:

- **It doesn't depend on what the computer has.** Nix runs valt with exactly the versions of age and its other tools
  that this repository pins and has tested together, whatever Homebrew or a system ships by then.
- **It installs nothing.** It is fetched, run and done: nothing to set up beforehand, or clean up after.
- **It does only what recovery needs:** decrypting files and extracting archives (and decoding the paper key's QR code),
  without valt's prompts about the owner's own paper key.

The paper key ([sample](https://rayvn.ink/valt/assets/sample-paper-key.pdf)) explains all of this step by step, how to rebuild the key file from its QR code or printed text, and how
to recover without Nix, using `age` and `tar` directly.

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
- **Keep Bitwarden's two-step login recovery code in your vault,** as a secure note, so that every backup of it has the
  code. If you lose your two-step login device, `valt decrypt BACKUP --extract` gives it, in the vault's export. That
  writes your whole vault, unencrypted, to the current directory: do it on a computer you trust, and delete the files as
  soon as you have the code.
- **Practice a restore, too:** restore a backup into a separate Bitwarden account made for the purpose, using only your
  paper key and its passphrase, as you would after losing everything.

## Install with Homebrew

If you don't have Homebrew yet, install it first (see [Installing Homebrew](#installing-homebrew)), then:

```bash
brew tap rayvn-central/tap
brew trust --tap rayvn-central/tap
brew install valt
```

Homebrew installs formulae from taps other than its own only once you trust them, hence `brew trust`. The tap also has
two of valt's dependencies, [mrld](https://github.com/phoggy/mrld) (used for password strength estimation) and
[phraze](https://github.com/sts10/phraze) (used to generate passphrases); Homebrew installs the rest of valt's
dependencies with it.

To upgrade to the latest version:

```bash
brew upgrade valt
```

Keys made by valt 0.5 or earlier sign with Ed25519 keys, which are not post-quantum. They keep working, but
`valt keys --update-signing` gives such a key a post-quantum signing key, keeping everything else (see
`valt keys --help`).

### Installing Homebrew

**Mac and Linux:**

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

On a Mac, this also installs Apple's Command Line Tools if they are missing; or download and run the `.pkg` installer
from [Homebrew's latest release](https://github.com/Homebrew/brew/releases/latest) instead. On Linux, first install the
tools it needs, e.g. on Debian or Ubuntu: `sudo apt-get install build-essential procps curl file git`.

**Windows:** Homebrew runs in Windows' own Linux environment, WSL. In PowerShell as administrator, run `wsl --install`,
restart, open Ubuntu from the Start menu, and follow the Linux step above inside it (see
[Install WSL](https://learn.microsoft.com/windows/wsl/install)). Windows files are under `/mnt/c` there.

When it finishes, the installer shows **Next steps**: run the commands it gives to add `brew` to your PATH, then open a
new terminal before continuing.

To remove Homebrew later, see [How do I uninstall Homebrew?](https://docs.brew.sh/FAQ#how-do-i-uninstall-homebrew).

## Install with Nix

If you don't have Nix yet, install it first (see [Installing Nix](#installing-nix)), then:

```bash
nix profile add github:phoggy/valt/release
```

This installs the latest release: `release` is a branch that each release moves. (Without `/release`, Nix installs
whatever is on the main branch, released or not.) To install a specific version instead, remove any other first:

```bash
nix profile remove valt
nix profile add github:phoggy/valt/v0.10.0
```

To upgrade to the latest version:

```bash
nix profile upgrade valt
```

To run without installing:

```bash
nix run github:phoggy/valt/release
```

All dependencies are declared in the `flake.nix` file in the `runtimeDeps` list. New dependencies must be added there.

### Installing Nix

**Mac with Apple silicon:** Download and run the [Determinate Nix installer](https://dtr.mn/determinate-nix).

**Mac x86:**

```bash
curl -L https://nixos.org/nix/install | sh
```

**Linux:**

```bash
curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix | sh -s -- install
```

**Windows:** Nix runs in Windows' own Linux environment, WSL. In PowerShell as administrator, run `wsl --install`,
restart, open Ubuntu from the Start menu, and follow the Linux step above inside it (see
[Install WSL](https://learn.microsoft.com/windows/wsl/install)). Windows files are under `/mnt/c` there.

All installers create a `/nix` volume and take a few minutes to complete. Answer yes to any prompts and allow any
system dialogs that pop up. Once complete, open a new terminal before continuing.

If you used the Mac x86 installer, enable flakes:

```bash
mkdir -p ~/.config/nix
echo 'experimental-features = nix-command flakes' >> ~/.config/nix/nix.conf
```

To remove Nix later: after the Determinate installer, run `/nix/nix-installer uninstall`; after the Mac x86 one, see
[Uninstalling Nix](https://nix.dev/manual/nix/latest/installation/uninstall).

## Tab Completion

In bash and zsh, the tab key can complete valt's commands and options. This needs a line or two in your shell's start-up
files, so the first time you run valt in a terminal, it may offer to add them. It shows you the exact lines, changes
nothing unless you say yes, and asks only once. They are marked "added by rayvn": that is the library valt is built with, which
makes the offer. To undo it, delete those lines.

There is no offer if you have the lines already, or if your shell has no start-up file yet. To add them yourself:

- **zsh** (the default on macOS): in `~/.zshrc`

  ```bash
  autoload -Uz compinit && compinit
  ```

  If you installed valt with Nix, put this line before it:

  ```bash
  fpath=(~/.nix-profile/share/zsh/site-functions $fpath)
  ```

- **bash** 4.2 or later (macOS's own is older): set up [bash-completion](https://github.com/scop/bash-completion), as its
  instructions say. Homebrew installs it with valt; with Nix, install it with your package manager.

Then open a new terminal. To be asked again, delete `~/.config/rayvn/.completions-offered`.

## Going Back or Uninstalling

To go back to an earlier version with Nix, see [Install with Nix](#install-with-nix); Homebrew has only the latest one.

To uninstall, on a Mac first run `rayvn-tmp uninstall` if you installed that, then `brew uninstall valt` or
`nix profile remove valt`.

**Your keys stay,** as does everything you encrypted. Uninstalling does not touch `~/.config/valt` (your keys, paper key,
key info and settings), `~/valt-sources` (the encrypted 2FAS exports) or your backups. Installing valt again uses the same
key at once. Before you delete any of it, remember that whatever is encrypted to a key can be opened only with that
key, or its paper key, and its passphrase. Without valt, the paper key's instructions still work.

Also left are rayvn's settings, in `~/.config/rayvn` and `~/.cache/rayvn`, and, if you backed up a Bitwarden vault, the
Bitwarden CLI and its own settings. If you let it add lines for [tab completion](#tab-completion), delete those from your
shell's start-up files.

## Reporting a Problem

Please open an issue at [github.com/phoggy/valt/issues](https://github.com/phoggy/valt/issues), saying:

- what `valt --version` shows, and whether you installed it with Homebrew or Nix;
- the system and its version, and the terminal you use;
- the command you ran, and all of its output.

**Never include** a passphrase, a private key, a paper key, a vault or a real backup. The output can show your user name,
and the names of your files and keys: read it before you post it, above all with `--debug`.

**A security problem** should not be in a public issue: see [SECURITY.md](SECURITY.md) for how to report it privately.

## Optional: RAM-backed Temp Storage

valt keeps unencrypted data, such as the files going into an archive, the data a backup collects or a decrypted
passphrase, only in RAM-backed temporary storage, so that nothing it deletes can be recovered from the disk:

- **Linux:** `/dev/shm` is used automatically: nothing to configure, except in Docker, which gives a container only 64 MB
  of it, too little for an archive or backup: start the container with more, e.g. `docker run --shm-size 1g ...`. An
  archive needs twice the size of its files, plus 64 MB.
- **macOS 10.15+:** a RAM disk is created each time one is needed, which takes about half a second. You need do nothing,
  but `rayvn-tmp install` (installed with valt, by Homebrew) is worth running if you use valt often. It sets aside storage
  in memory whenever your Mac starts, so there is no wait, and no RAM disk that might fail to be made just when it is
  needed, which would leave only the disk. (That is for up to 1 GB: what needs more still uses a RAM disk.) It needs an administrator's password, as it adds a small system service:

```bash
rayvn-tmp status     # show current strategy and instructions
rayvn-tmp install    # install a LaunchDaemon to mount it at boot (requires sudo)
rayvn-tmp uninstall  # remove the LaunchDaemon (requires sudo)
```

If none is available, valt asks before it uses the disk instead to make an archive or a backup, or to open or check one. It only
warns you when what would be there is your key info, or a paper key being made.

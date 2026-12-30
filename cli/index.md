---
layout: default
title: CLI Reference
nav_order: 2
---

# valt CLI

valt is a single command with subcommands for creating keys and paper keys, encrypting and decrypting files, and
working with secure archives.

## Commands

| | |
|---|---|
| [**keys**](#valt-keys) | Create a key pair with an encrypted private key and a paper key as backup. |
| [**paper**](#valt-paper) | Create or regenerate the paper key for an existing key pair. |
| [**key-info**](#valt-key-info) | Fill in the paper key's personal information in a web page. |
| [**encrypt**](#valt-encrypt) | Encrypt and sign a single file. |
| [**decrypt**](#valt-decrypt) | Decrypt a file, or verify and extract a secure archive. |
| [**archive**](#valt-archive-create) | Create, verify or extract a signed, encrypted archive of files and directories. |
| [**backup**](#valt-backup) | Back up sources, e.g. a Bitwarden vault and 2FAS tokens, into one secure archive. |
| [**restore**](#valt-restore) | Restore a backup made with 'valt backup'. |
| [**sources**](#valt-sources) | List the backup sources. |
| [**verify**](#valt-verify) | Verify a key pair, and optionally files encrypted or archived with it. |
| [**public-key**](#valt-public-key) | Recreate a public key file (.pub) from its private key. |
| [**default-key**](#valt-default-key) | Show or set the default private key file, used when no key is given. |
| [**config**](#valt-config) | Show or change valt's settings: the default key, backup preferences and more. |
| [**passphrase**](#valt-passphrase) | Generate random passphrases. |
| [**password**](#valt-password) | Generate random passwords. |
| [**pass-check**](#valt-pass-check) | Check a password or passphrase: its strength, and whether it is in a known breach. |
| [**setup**](#valt-setup) | Get started: the guide to keys and passphrases, then your key pair and its paper key. |
| [**guide**](#valt-guide) | Open the guide to keys, passphrases and the paper key in your web browser. |
{: .list-table}

## Usage

```
Public key encryption and signing for files, archives and backups, using age and minisign.
Collects your Bitwarden vault, your 2FAS export and more into one backup: see valt sources.

Usage: valt COMMAND [OPTIONS]

Commands

    setup        Get started: the guide to keys and passphrases, then your key pair and its paper key.
    guide        Open the guide to keys, passphrases and the paper key in your web browser.
    keys         Create a key pair with an encrypted private key and a paper key as backup.
    paper        Create or regenerate the paper key for an existing key pair.
    key-info     Fill in the paper key's personal information in a web page.
    encrypt      Encrypt and sign a single file.
    decrypt      Decrypt a file, or verify and extract a secure archive.
    archive      Create, verify or extract a signed, encrypted archive of files and directories.
    backup       Back up sources, e.g. a Bitwarden vault and 2FAS tokens, into one secure archive.
    restore      Restore a backup made with 'valt backup'.
    sources      List the backup sources.
    verify       Verify a key pair, and optionally files encrypted or archived with it.
    public-key   Recreate a public key file (.pub) from its private key.
    default-key  Show or set the default private key file, used when no key is given.
    config       Show or change valt's settings: the default key, backup preferences and more.
    passphrase   Generate random passphrases to choose from.
    password     Generate a random password.
    pass-check   Check a password or passphrase: its strength, and whether it is in a known breach.

Use COMMAND --help for additional details.

Options

    -v               Print the version.
    --version        Print the version and release date.
    -h, --help       Print this help message.

Debug Options

    --debug          Enable debug, write output to log file and show on exit.
    --debug-new      Enable debug, clear log file, write output to log file and show on exit.
    --debug-out      Enable debug, write output to the current terminal.
    --debug-tty TTY  Enable debug, write output to the specified TTY (e.g., /dev/ttys001).
    --debug-tty .    Enable debug, write output to the TTY path read from the '~/.debug.tty' file.

Environment Variables

    VALT_KEY_FILE                The private key file used when no key is given (see 'valt
                                 default-key'). Overrides 'valt config defaultKeyFile'.
    VALT_NO_PAPER_KEY_REMINDERS  When set, valt does not remind you to print and store your paper
                                 key, whatever the 'paperKeyReminders' setting.
    RAYVN_PROMPT_TIMEOUT         Seconds a prompt waits for a key press before it gives up.
                                 Overrides 'rayvn config promptTimeout'.
```

## Shell Completions

Bash and zsh completions for all commands, subcommands and options are included. Homebrew and Nix installs activate
them automatically once completion is configured in your shell.

## Keys

### valt keys

```
Create a key pair, and a paper key (a PDF to print) as its backup. The private key is encrypted with
a passphrase. A strong passphrase is highly encouraged; advice and an opportunity to generate one
will be offered.

Usage: valt keys [-d | --no-default] [--allow-weak-passphrase] [-f] [-k KEY-INFO] [-n NAME]
                 [--no-advice] [--no-pdf] [--no-verify] [-o OUTPUT-DIR] [-q] [-c STYLE]
                 [-t TEMPLATE] [--update-signing]

    -n, --name NAME              Name for the key files, e.g. bob -> bob.pub, bob.key (default: your
                                 user name, so that shared public keys say whose they are; asked for
                                 if it is too generic, e.g. root).
    -o, --output-dir OUTPUT-DIR  Directory for the key files (default: the valt config directory).
    -f, --force                  Replace existing key files, once the new ones have been created
                                 (asking first, at a terminal). The old ones are kept, renamed
                                 NAME-replaced-TIMESTAMP, with their paper key, since files
                                 encrypted to the old key need it.
    --allow-weak-passphrase      Accept a passphrase that fails the strength and breach check. Not
                                 recommended: the passphrase is all that protects the private key.
    -d, --default                Make the new key the default key (see 'valt default-key') without
                                 asking. Otherwise the first key becomes the default, and you are
                                 asked about later ones.
    --no-default                 Do not make the new key the default key, and do not ask.
    --no-verify                  Do not verify keys.
    --update-signing             Update an existing key instead, made by valt 0.5 or earlier, to
                                 sign with a post-quantum key (see Updating a Key, below). The key
                                 is the default key, or the one given by --name and --output-dir.
    --no-advice                  Do not show passphrase advice.
    -q, --quick                  Same as --no-advice --no-verify, and the default key is not offered
                                 (--default still applies).
    --no-pdf                     Do not generate the paper key PDF.
    -k, --key-info KEY-INFO      Key info file to use for PDF generation, instead of the key's own
                                 or the shared one (see 'valt key-info').
    -t, --template TEMPLATE      Typst template file to use instead of the default for PDF
                                 generation.
    -c, --style STYLE            Typst file with style overrides to apply for PDF generation.
    -h, --help                   Print this help message.

The PDF contains your keys, also in encrypted form, to serve as a backup for you and/or your
successors, along with detailed usage instructions. Keys are represented as a QR code and again in
a text format (often called "paper keys"). Content is personalized from your key info (see 'valt
key-info'); until that is complete, the PDF is skipped and can be generated later with 'valt paper'.

The PDF is opened when done, so that you can check and print it. Please ensure that you print at
least one copy, then either write your passphrase on the last page or, more securely, say in the
Notes section where to find it, and store copies in secure locations, e.g. safe deposit box/fire
safe and/or with trusted people!

Updating a Key

Keys made by valt 0.5 and earlier sign with Ed25519 keys, which are not post-quantum. --update-signing
gives such a key a post-quantum (SLH-DSA) signing key, which needs minisign 2.0 or later, and keeps
everything else: files encrypted to it still decrypt, its public key still encrypts to it, and
signatures made with it still verify. You will be asked for its passphrase, which stays the same. Before
the key files are replaced, all of that is checked by using the updated key with the previous one, and
also that new signatures are post-quantum and that only the private Ed25519 key is gone. The previous
key files are kept, renamed NAME-before-update-TIMESTAMP, until you are sure of the new ones. Share the
new public key with anyone who checks your signatures, replace your backups of the private key, and
print the new paper key, which is generated as when making a key.

Document Customization

The PDF is typeset by typst (https://typst.app). The template can be replaced, and style overrides
applied, with typst files: the default template (key-doc-template.typ) and an example style file
(key-doc-style.typ) are in the valt 'etc' directory. Every value in the key info file is available
to the template as data.NAME (e.g. data.author; each of data.contacts has a name and ways, each with
a type and value); data.generated holds values set by valt.
```

### valt paper

```
Generate the paper key PDF for an existing key pair, personalized from your key info. The PDF is
written next to the key and replaces any existing one, so this can be re-run whenever your key info
changes. The passphrase is not required, since the private key is included in its encrypted form.

Usage: valt paper [KEY_FILE] [-k KEY-INFO] [-n NAME] [-c STYLE] [-t TEMPLATE]

    KEY_FILE                 The private key file (default: the default key; see 'valt
                             default-key').
    -n, --name NAME          Use the NAME.key file in the valt config directory, e.g. bob ->
                             bob.key.
    -k, --key-info KEY-INFO  Key info file to use instead of the key's own or the shared one (see
                             'valt key-info').
    -t, --template TEMPLATE  Typst template file to use instead of the default.
    -c, --style STYLE        Typst file with style overrides to apply.
    -h, --help               Print this help message.

The PDF is opened when done, so that you can check and print it. Please ensure that you print at
least one copy, then either write your passphrase on the last page or, more securely, say in the
Notes section where to find it. See 'valt keys --help' for document
customization details.
```

### valt key-info

```
Fill in the paper key's personal information (your key info) in a web page. This is a letter, who
can help, and notes. The page opens in your browser with the current values; when you save it, valt
imports it into the key info file and offers to regenerate the paper key.

Usage: valt key-info [KEY_FILE] [-d DOWNLOADS] [-e] [-k KEY-INFO] [-n NAME] [--own] [-t TIMEOUT]

    KEY_FILE                   The private key whose key info to fill in (default: the shared key
                               info; see Key Info for Each Key, below).
    -n, --name NAME            Use the NAME.key file in the valt config directory, e.g. bob ->
                               bob.key.
    --own                      For a key without its own key info, make it some, starting from a
                               copy of the shared key info, without asking.
    -k, --key-info KEY-INFO    Key info file to write instead.
    -d, --downloads DOWNLOADS  Your browser's downloads directory (default: ~/Downloads, or on Linux
                               your XDG_DOWNLOAD_DIR).
    -t, --timeout TIMEOUT      How many minutes to wait for the page; the page expires then too.
                               (default: 60)
    -e, --edit                 Edit the key info file in your editor ($VISUAL or $EDITOR) instead of
                               the page.
    -h, --help                 Print this help message.

The page works offline and sends nothing anywhere: Save downloads valt-key-info-ID.json,
encrypted with a one-time key, which valt imports and then deletes. Cancel leaves the key info
file unchanged. Without a browser to show the page on, e.g. over ssh, the file is edited in your
editor instead, as with --edit: $VISUAL or $EDITOR, run by the shell as git does. valt adds the
wait option of editors known to open their own window (e.g. idea, code); for others, it asks you
to say when you have saved the file.

Key Info for Each Key

Your keys share one key info file, key-info.json in the valt config directory, since most of it is about
you: a change to it reaches every key that uses it. A key can have its own instead, NAME.key-info.json
next to NAME.key, e.g. a key made for someone else, or one whose passphrase is kept elsewhere. Given a
key without its own, valt asks which to fill in: the shared key info, or some just for that key,
starting from a copy of the shared one (--own chooses that; without a terminal, the shared one is used).
A key with its own key info file always uses it, for its paper key too.
```

### valt verify

```
Verify a key pair, and optionally files encrypted or archived with it. You will be prompted for the
passphrase that protects the private key, once.

Usage: valt verify [FILE...] [--from FROM] [-i IDENTITY]

    FILE...                  Public keys (.pub) to check against the private key, and encrypted
                             files (e.g. .age) and secure archives (.valt) to verify.
    -i, --identity IDENTITY  The private key file (default: the default key; see 'valt
                             default-key').
    --from FROM              If someone else made the encrypted files and archives, their public key
                             file (.pub), to check their signatures with.
    -h, --help               Print this help message.

The private key must decrypt with its passphrase. Each public key must match it: the keys it
contains must be the private key's, a file encrypted to it must decrypt with the private key,
and a signature made with the private key must verify. With no public key given, the .pub
file next to the private key is used, if there is one.

Each encrypted file must decrypt with the private key (nothing is written), and its signature
(FILE.minisig2 or FILE.minisig) must verify if it has one; a warning is shown if it does not.
Each secure archive must have both of its signatures verify, as with 'valt archive verify'.
```

### valt public-key

```
Recreate the public key file (.pub) for a private key, e.g. if it was lost. The private key contains
everything in the public key file, so the result is identical to the one made with the key. You will
be asked for the private key's passphrase.

Usage: valt public-key [KEY_FILE] [-f] [-o OUTPUT]

    KEY_FILE             The private key file (default: the default key; see 'valt default-key').
    -o, --output OUTPUT  The public key file to write (default: next to the private key, with a .pub
                         suffix).
    -f, --force          Replace an existing public key file.
    -h, --help           Print this help message.
```

### valt default-key

```
Show or set the default private key file, used by any command when no key is given.

Usage: valt default-key [KEY_FILE] [--clear]

    KEY_FILE    The valt private key file to use by default.
    --clear     Remove the setting, so that the built-in default is used.
    -h, --help  Print this help message.

With no arguments, shows the default key and where it comes from. The default is, in order:
the VALT_KEY_FILE environment variable, the setting made here (the defaultKeyFile setting, see
'valt config'), or NAME.key in the valt config directory, NAME being your user name.
```

## Files

### valt encrypt

```
Encrypt a single file to FILE.age and sign it with your private key (FILE.age.minisig2). Your own
public key is always a recipient unless --no-self is given. Use 'valt archive create' for
directories or multiple files.

Usage: valt encrypt FILE [-a] [--delete] [-f] [-i IDENTITY] [--no-self] [--no-sign] [-o OUTPUT]
                    [-r RECIPIENT]... [-R RECIPIENT-FILE]... [--verify]

    FILE                                 The file to encrypt.
    -i, --identity IDENTITY              Your private key file, used to sign and to find your public
                                         key (the .pub file next to it); default: the default key
                                         (see 'valt default-key').
    -r, --recipient RECIPIENT            Also encrypt to this recipient (an age public key). Can be
                                         repeated.
    -R, --recipient-file RECIPIENT-FILE  Also encrypt to the recipient(s) in this file, e.g. a valt
                                         .pub file. Can be repeated.
    --no-self                            Do not include your own public key as a recipient.
    --no-sign                            Do not sign the encrypted file.
    -a, --armor                          Write PEM encoded (text) output.
    -o, --output OUTPUT                  The output file ('-' for standard output, which requires
                                         --no-sign); default: FILE.age.
    -f, --force                          Overwrite an existing output file.
    --verify                             Decrypt the result with your private key and confirm it
                                         matches FILE.
    --delete                             Delete FILE after a successful --verify. This is an
                                         ordinary delete, not a secure erase.
    -h, --help                           Print this help message.
```

### valt decrypt

```
Decrypt an encrypted file, or verify and extract a secure archive (.valt). You will be prompted for
the passphrase that protects the private key.

Usage: valt decrypt FILE [--extract] [-f] [--from FROM] [-i IDENTITY] [-o OUTPUT]

    FILE                     The encrypted file (.age) or secure archive (.valt).
    -i, --identity IDENTITY  The private key file (default: the default key; see 'valt
                             default-key').
    --from FROM              If someone else made it, their public key file (.pub), to check their
                             signature with (default: it must be signed with your own key).
    -o, --output OUTPUT      For a file, the output file ('-' for standard output; default: FILE
                             without .age). For an archive, the existing directory to extract into
                             (default: the current directory).
    -f, --force              Overwrite an existing output file or, for an archive, files that
                             already exist in the directory.
    --extract                For an archive made by another program that says how to restore it,
                             extract its files instead of restoring it.
    -h, --help               Print this help message.

If a signature file (FILE.minisig2, or FILE.minisig from a key made by valt 0.5 or earlier) is
present, it is verified before decrypting and decryption stops if it does not match. A warning
is shown if there is no signature, or if minisign is too old to check it; with --from, it stops then
too. Archives always contain signatures, which are verified before extracting. An archive made by
another program can say what it is and how to restore it: valt then offers to restore it with that
program (installed, or with Nix or Homebrew), rather than extracting its files.
```

## Archives

A secure archive (`.valt`) holds any number of files and directories. It is signed both inside and outside the
encryption, so that the contents can still be verified if the outer signature is lost. A public companion
(`.valt.pub`) containing the outer signature, public keys and README, but no encrypted data, is created alongside it.

### valt archive create

```
Create a signed, encrypted secure archive (.valt) from files and directories. Its public companion
(.valt.pub) is created with it. Your own public key is always a recipient unless --no-self is given.
You will be prompted for the passphrase that protects your private key.

Usage: valt archive create [INPUT...] [-f] [-i IDENTITY] [-n NAME] [--no-mac-metadata] [--no-self]
                           [-o OUTPUT-DIR] [-r RECIPIENT]... [-R RECIPIENT-FILE]... [-u USER-TEXT]
                           [-z ZONE]

    INPUT...                             Files and directories to add. '-C DIR' changes to DIR
                                         before processing the inputs that follow it; an '@'
                                         prefixed path is a tar archive whose contents are added.
                                         After '--', every INPUT is just a name, e.g. 'valt archive
                                         create -- *'.
    -i, --identity IDENTITY              Your private key file, used to sign and to find your public
                                         key (the .pub file next to it); default: the default key
                                         (see 'valt default-key').
    -r, --recipient RECIPIENT            Also encrypt to this recipient (an age public key). Can be
                                         repeated.
    -R, --recipient-file RECIPIENT-FILE  Also encrypt to the recipient(s) in this file, e.g. a valt
                                         .pub file. Can be repeated.
    --no-self                            Do not include your own public key as a recipient.
    -n, --name NAME                      The archive file name prefix (default: your user name).
    -z, --zone ZONE                      The time zone for the timestamp in the archive name:
                                         'local' (the system time zone), 'UTC', or a name such as
                                         'America/Los_Angeles' (default: local).
    -u, --user-text USER-TEXT            Text to include in the archive's README. Can contain '\n'.
    -o, --output-dir OUTPUT-DIR          The directory to write the archive to (default: the current
                                         directory).
    -f, --force                          Overwrite an existing archive.
    --no-mac-metadata                    Do not keep the macOS metadata (extended attributes such as
                                         Finder tags, ACLs and file flags) of the files added. It is
                                         kept by default, but only macOS tar restores it; other
                                         tars, e.g. on Linux, may warn about it.
    -h, --help                           Print this help message.

The public companion holds no secrets, only the archive's signature, public keys and README, so it
is safe to share. With it, anyone can confirm that a copy of the archive is authentic and
unchanged, without a key. Keep it apart from the archive (e.g. with your paper key), so that an
archive replaced by one signed with another key would not match it.
```

### valt archive verify

```
Verify both signatures of a secure archive (.valt) without extracting it. The inner signature is
checked after decrypting, so you will be prompted for the passphrase that protects your private key.

Usage: valt archive verify ARCHIVE [--from FROM] [-i IDENTITY]

    ARCHIVE                  The secure archive (.valt).
    -i, --identity IDENTITY  Your private key file (default: the default key; see 'valt
                             default-key').
    --from FROM              If someone else made it, their public key file (.pub), to check their
                             signatures with.
    -h, --help               Print this help message.
```

### valt archive extract

```
Verify and extract a secure archive (.valt). Same as 'valt decrypt ARCHIVE'.

Usage: valt archive extract ARCHIVE [--extract] [-f] [--from FROM] [-i IDENTITY] [-o OUTPUT-DIR]

    ARCHIVE                      The secure archive (.valt).
    -i, --identity IDENTITY      Your private key file (default: the default key; see 'valt
                                 default-key').
    --from FROM                  If someone else made it, their public key file (.pub), to check
                                 their signatures with.
    -o, --output-dir OUTPUT-DIR  The existing directory to extract into (default: the current
                                 directory).
    -f, --force                  Overwrite files that already exist in the directory.
    --extract                    For an archive made by another program that says how to restore it,
                                 extract its files instead of restoring it.
    -h, --help                   Print this help message.
```

## Backups

A backup (`.valt`) is a secure archive of one or more *sources*, each a kind of data that matters for recovery, such
as a Bitwarden vault or 2FAS authenticator tokens. Every source asks its questions, logs in and
checks what it needs before anything is written, and the passphrase is asked for once. See
[Backups](/valt/#backups).

### valt backup

```
Back up one or more sources into one signed, encrypted secure archive, asking every question first.

Usage: valt backup [SOURCE...] [-f] [-i IDENTITY] [-n NAME] [--no-self] [-o OUTPUT-DIR]
                   [-r RECIPIENT]... [-R RECIPIENT-FILE]... [-y] [-z ZONE]

    SOURCE...                            The sources to back up: just NAME (e.g. bitwarden or 2fas)
                                         when valt has it, or only one source has it, or else
                                         PROJECT/NAME; default: the backupSources setting (see 'valt
                                         config'), asked for the first time. See 'valt sources'.
    -i, --identity IDENTITY              Your private key file, used to sign and to find your public
                                         key (the .pub file next to it); default: the default key
                                         (see 'valt default-key').
    -r, --recipient RECIPIENT            Also encrypt to this recipient (an age public key). Can be
                                         repeated.
    -R, --recipient-file RECIPIENT-FILE  Also encrypt to the recipient(s) in this file, e.g. a valt
                                         .pub file. Can be repeated.
    --no-self                            Do not include your own public key as a recipient.
    -n, --name NAME                      The backup file name prefix (default: the backupName
                                         setting, else backup).
    -z, --zone ZONE                      The time zone for the timestamp in the backup's name:
                                         'local' (the system time zone), 'UTC', or a name such as
                                         'America/Los_Angeles' (default: local).
    -o, --output-dir OUTPUT-DIR          The directory to write the backup to (default: the
                                         backupDir setting, asked for the first time).
    -f, --force                          Overwrite an existing backup.
    -y, --yes                            Answer yes to the sources' questions, e.g. whether to take
                                         a new export.
    -h, --help                           Print this help message.

Each source is asked for its settings, then opened (logins, checks), before anything is written;
then each one's data is collected into secure temp storage, and the backup is made. Restore it with
'valt restore', which 'valt decrypt' offers.

Environment Variables

    VALT_BACKUP_SOURCES      The sources 'valt backup' backs up when none are named (see 'valt
                             sources'). Overrides 'valt config backupSources'.
    VALT_BACKUP_DIR          The directory 'valt backup' writes backups to when -o is not given.
                             Overrides 'valt config backupDir'.
    VALT_BACKUP_NAME         The backup file name prefix 'valt backup' uses when -n is not given.
                             Overrides 'valt config backupName'.
    VALT_SNAPSHOT_MAX_AGE    The age in days after which a backup warns that a kept export, e.g. of
                             2FAS tokens, is old. Overrides 'valt config snapshotMaxAge'.
    BW_CLIENTID              A Bitwarden personal API key's client_id: with it, only the master
                             password is asked for.
    BW_CLIENTSECRET          That API key's client_secret.
    VALT_BITWARDEN_EMAIL     The email address of the Bitwarden account an API key (BW_CLIENTID) is
                             for (required with it).
```

### valt restore

```
Restore a backup made with 'valt backup': every source in it, or those named.

Usage: valt restore ARCHIVE [SOURCE...] [--from FROM] [-i IDENTITY] [-o OUTPUT-DIR]

    ARCHIVE                      The backup (.valt).
    SOURCE...                    The sources to restore, PROJECT/NAME or just NAME (default: all of
                                 them).
    -i, --identity IDENTITY      Your private key file (default: the default key; see 'valt
                                 default-key').
    --from FROM                  If someone else made it, their public key file (.pub), to check
                                 their signature with.
    -o, --output-dir OUTPUT-DIR  The existing directory to put restored files in, one directory per
                                 source (default: ARCHIVE-restored next to the backup, or
                                 ARCHIVE-restored-2 and so on if that exists).
    -h, --help                   Print this help message.

Environment Variables

    VALT_BITWARDEN_SERVER    The Bitwarden server to restore a vault to, instead of the one the
                             backup was made from.
    BW_CLIENTID              A Bitwarden personal API key's client_id: with it, only the master
                             password is asked for.
    BW_CLIENTSECRET          That API key's client_secret.
    VALT_BITWARDEN_EMAIL     The email address of the Bitwarden account an API key (BW_CLIENTID) is
                             for (required with it).
```

### valt sources

```
List the backup sources of rayvn projects, with what each backs up.

Usage: valt sources [PROJECT...]

    PROJECT...  The projects (default: every rayvn project found from the PATH, checked out or
                installed).
    -h, --help  Print this help message.
```

## Settings

### valt config

```
Show valt's settings, or change one. The settings are the default key, backup preferences, and the
backup sources' settings (e.g. bitwarden:server), kept in valt.conf in the valt config directory. An
environment variable named for a setting overrides it. Backups ask for the settings they need the
first time.

Usage: valt config [ARGS...] [--edit] [--path] [--unset]

    ARGS...     A setting's NAME, to output its value, or NAME VALUE... to save it (several, for a
                list; an empty VALUE removes it). Put '--' first if a VALUE starts with '-'.
    --unset     Remove the value of the setting NAME, so that its default applies.
    --path      Output the config file's path.
    --edit      Open the config file in your editor ($VISUAL, else $EDITOR, else vi), adding a
                comment describing each setting that has none.
    -h, --help  Print this help message.
```

## Passwords

valt rates strength with [mrld](https://github.com/phoggy/mrld), and checks for breaches with the
[HaveIBeenPwned](https://haveibeenpwned.com/Passwords) database.

### valt passphrase

```
Generate random passphrases to choose from. Passphrases are made of words chosen at random from a
list of 17,576, so they are much easier to remember than random passwords of similar strength. The
list is cleared once you have recorded one, and is never in the terminal's scrollback. If output is
piped or redirected, one passphrase is written instead.

Usage: valt passphrase [-s SEPARATOR] [-w WORDS]

    -w, --words WORDS          The number of words in each passphrase. (default: 5)
    -s, --separator SEPARATOR  The text between words, '' for none (default: a space).
    -h, --help                 Print this help message.
```

### valt password

```
Generate a random password, with at least one lowercase letter, capital, digit and symbol. It is
cleared once you have recorded it, and is never in the terminal's scrollback. If output is piped or
redirected, it is just written.

Usage: valt password [-l LENGTH] [-s SYMBOLS]

    -l, --length LENGTH    The number of characters. (default: 20)
    -s, --symbols SYMBOLS  The symbols that may be used, '' for none (default: '!@#$%^&*').
    -h, --help             Print this help message.
```

### valt pass-check

```
Check how strong a password or passphrase is, and whether it is in a known data breach. Breaches are
looked up in the HaveIBeenPwned database. You will be prompted for the password; it is read from
standard input if that is not a terminal.

Usage: valt pass-check [-b] [-t THREAT-LEVEL] [-u account|file]

    -u, --use-case account|file      What it protects: 'account' (an online account, whose password
                                     hashes could be stolen and attacked quickly) or 'file' (an
                                     encrypted file or private key, such as a valt key, protected by
                                     age's deliberately slow hashing). (default: account)
    -t, --threat-level THREAT-LEVEL  How capable an attacker to judge strength against. One of:
                                     casual, motivated, professional, nation-state. (default:
                                     professional)
    -b, --breach-only                Only look it up in the breach database; do not rate its
                                     strength.
    -h, --help                       Print this help message.

The exit status is 0 if it appears safe to use, 1 if not, or 2 if it is strong enough but known
breaches could not be checked (e.g. when offline). With --breach-only it is 0 if it was not
found and 1 if it was.

Only the first 5 characters of a SHA-1 hash of it are sent, so neither it nor its full hash
leaves this computer (see https://haveibeenpwned.com/API/v3#PwnedPasswords).
```

## Other Commands

### valt setup

```
Get started with valt: read the guide, then create your key pair and its paper key. The key becomes
your default key. The commands that need your own key (keys, encrypt, decrypt, archive, backup,
restore, verify and paper) do this first while you have no key, unless one is given with --identity;
this runs it at any time. With a default key already, it offers the guide and shows how to create
another key: it never replaces a key.

Usage: valt setup

    -h, --help  Print this help message.
```

### valt guide

```
Open the guide to keys, passphrases and the paper key, installed with valt, in your web browser.
Where there is no browser to open it in (e.g. over ssh), shows where to read it instead: on this
computer, or online.

Usage: valt guide

    -h, --help  Print this help message.
```

## Recovery

The `recover` package contains only what is needed to decrypt files and extract archives, and can be run without
installing anything other than [Nix](https://nixos.org/download/):

```bash
nix run github:phoggy/valt#recover -- decrypt FILE -i KEY_FILE
```

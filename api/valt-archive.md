---
layout: default
title: "valt/archive"
parent: "Encryption"
grand_parent: API Reference
nav_order: 5
---

# valt/archive

Signed, encrypted secure archives of files and directories.

See [Secure Archives](#secure-archives) below for details.

## Functions

| | |
|---|---|
| [**newSecureArchive**](#newsecurearchive) | Create an encrypted, signed archive from one or more files, directories and archives. |
| [**verifySecureArchive**](#verifysecurearchive) | Verify the signatures of a secure archive. |
| [**extractSecureArchive**](#extractsecurearchive) | Verify and extract the contents of a secure archive into a directory. |
| [**extractPublicArchive**](#extractpublicarchive) | Extracts the public portion of a secure archive, writing ARCHIVE.pub (e.g. |
| [**archiveRestorePathways**](#archiverestorepathways) | Set the named array to the ways an archive's manifest offers to restore it that are available here, in order of preference. |
| [**runArchiveRestore**](#runarchiverestore) | Restore an archive the way its manifest says, by one of the ways archiveRestorePathways lists. |
| [**showArchiveRestoreCommands**](#showarchiverestorecommands) | Output the commands to restore an archive the way its manifest says, one way per paragraph (with the program installed, with Nix, with Homebrew), whether or not each is available here. |
| [**showArchiveRestoreCommand**](#showarchiverestorecommand) | Output the command, or commands, that runArchiveRestore runs for one way to restore an archive, one per line. |
| [**showIncludedFiles**](#showincludedfiles) | Show the files an archive includes (see Included files), extracted to a directory. |
{: .list-table}

### newSecureArchive()

Create an encrypted, signed archive from one or more files, directories and archives. The archive file path is written to
standard output. Also creates the public version of the archive (same path plus ".pub" suffix) unless --no-public. If
there is no RAM-backed storage to work in, asks whether to use the disk, and fails if not. See Secure Archives below
for details.


*usage*

`newSecureArchive ([-C DIR] INPUT...) -i PATH (-r RECIPIENT | -R PATH)... [-f] [-n NAME] [-z ZONE] [-u TEXT] [-o DIR]`
{: .usage-signature}

| | |
|---|---|
| `-i, --identity PATH` | The valt private key file used to sign the archive. |
| `-r, --recipient RECIPIENT` | Encrypt to the specified RECIPIENT. See the recipient() function in 'valt/keys'. |
| `-R, --recipient-file PATH` | Encrypt to one or more recipients. PATH can be a valt key or contain a list of recipients (see the newRecipientsFile() function in 'valt/keys'). Valt private key files require passphrase input for decryption. Can be repeated. |
| `-f, --force` | Overwrite any existing output file (default: fail). |
| `-n, --name NAME` | The start of the archive's file name, before the timestamp (default: your user name). |
| `-z, --zone ZONE` | The time zone for the timestamp in the name: 'local' (the system time zone), 'UTC', or a zone name such as 'America/Los_Angeles' (default: local). |
| `-u, --user-text TEXT` | User text to include in readme. Can contain '\n'. |
| `-o, --output-dir DIR` | Specify the archive destination directory path (default: ${PWD}). |
| `-m, --manifest PATH` | A manifest (JSON) saying what the archive is and how to restore it, for an archive made by another program (default: one saying that it is a valt secure archive). See Manifests below. |
| `--no-mac-metadata` | Do not keep the macOS metadata (extended attributes such as Finder tags, ACLs and file flags) of the INPUT files. It is kept by default, but only macOS tar restores it; other tars may warn about it. Metadata is never kept for the archive's own files. |
| `--no-public` | Do not create the public companion (ARCHIVE.pub). |
| `-C DIR` | Change to the specified directory before processing the remaining relative INPUT paths. |
| `INPUT...` | File, directory or @<archive> paths to add. An '@' prefixed file path is treated as a tar archive whose contents should be extracted and added. |
{: .usage-table}

*example*

```bash
newSecureArchive project/ -i my.key -R bob.pub                          # USER-TIMESTAMP.valt in ${PWD}
newSecureArchive project/ -i my.key -R bob.pub -n backup -o ~/backups   # backup-TIMESTAMP.valt in ~/backups
newSecureArchive -C ~/dev projectX foo.txt -i my.key -R bob.pub         # both inputs are in ~/dev
newSecureArchive -C ~/dev projectX -C ~/docs notes.txt -i my.key -R bob.pub   # each -C applies to the inputs after it
```

### verifySecureArchive()

Verify the signatures of a secure archive. Checks both the outer encrypted archive signature
and the inner payload signature (requires decryption with the private key), and the manifest's, if any. If there is
no RAM-backed storage to decrypt it in, asks whether to use the disk, and fails if not.


*usage*

`verifySecureArchive ARCHIVE -i PATH [--from PATH] [--manifest-handler FN]`
{: .usage-signature}

| | |
|---|---|
| `ARCHIVE` | Path to the .valt archive file. |
| `-i, --identity PATH` | The valt private key file used to decrypt, and to verify signatures. |
| `--from PATH` | The public key file (.pub) of whoever made the archive, if not you, to verify signatures with. |
| `--manifest-handler FN` | A function to call with the path of the archive's verified manifest, if it has one. |
{: .usage-table}

### extractSecureArchive()

Verify and extract the contents of a secure archive into a directory.
Checks both the outer and inner signatures before decrypting and extracting the payload. Files get the permissions
they were archived with; directories that already exist keep theirs. If anything to be extracted already exists, fails
before extracting, unless --force. If there is no RAM-backed storage to decrypt it in, asks whether to use the disk,
and fails if not.


*usage*

`extractSecureArchive -i PATH [--from PATH] [-o DIR] [-f] [--manifest-handler FN] ARCHIVE`
{: .usage-signature}

| | |
|---|---|
| `ARCHIVE` *(file)* | The secure archive file to extract. |
| `-i, --identity PATH` *(file)* | The valt key file used to decrypt, and to verify signatures. |
| `--from PATH` *(file)* | The public key file (.pub) of whoever made the archive, if not you, to verify signatures with. |
| `-o, --output-dir DIR` *(dir)* | Directory to extract contents into (default: ${PWD}). |
| `-f, --force` | Replace files that already exist in the output directory. |
| `--manifest-handler FN` | A function to call with the path of the archive's verified manifest, if it has one (see Manifests below), before extracting: extracting goes ahead only if it succeeds. |
{: .usage-table}

### extractPublicArchive()

Extracts the public portion of a secure archive, writing ARCHIVE.pub (e.g. NAME.valt.pub) alongside it. It holds
the signature, public keys and README but not the encrypted payload, so is safe to share publicly. Useful when the
.pub file was not kept from creation.


*args*

| | |
|---|---|
| `archive` *(file)* | Path to the secure archive (.valt) file. |
{: .args-table}

### archiveRestorePathways()

Set the named array to the ways an archive's manifest offers to restore it that are available here, in order of
preference: 'installed' (its program is on the PATH), 'nix' (with Nix, running the program's pinned release without
installing it) and 'brew' (with Homebrew, installing the program first). Empty if it offers none, or none of them is
available.


*args*

| | |
|---|---|
| `manifestFile` *(file)* | The archive's manifest (see Manifests in the notes). |
| `pathwaysRef` *(arrayRef)* | Name of the array to set. |
{: .args-table}

*env vars*

| | |
|---|---|
| `rayvnTest_ArchiveCommands` | Test hook: the commands to treat as available, separated by spaces, instead of looking them up on the PATH. |
{: .args-table}

### runArchiveRestore()

Restore an archive the way its manifest says, by one of the ways archiveRestorePathways lists. Returns the
restoring program's status.


*args*

| | |
|---|---|
| `manifestFile` *(file)* | The archive's manifest. |
| `pathway` *(string)* | 'installed', 'nix' or 'brew' (for a formula from a third-party tap, taps and trusts the tap first). |
| `archiveFile` *(file)* | The archive to restore. |
| `keyFile` *(file)* | The private key file to restore it with. |
| `[signerFile]` *(file)* | The public key file of whoever made the archive, if given, to pass on to valt (`--from`). |
{: .args-table}

### showArchiveRestoreCommands()

Output the commands to restore an archive the way its manifest says, one way per paragraph (with the program
installed, with Nix, with Homebrew), whether or not each is available here. For a formula from a third-party tap,
the Homebrew commands tap and trust it first.


*args*

| | |
|---|---|
| `manifestFile` *(file)* | The archive's manifest. |
| `archive` *(string)* | The archive's path or name, as shown in the commands. |
| `keyFile` *(string)* | The private key file's path, or a placeholder such as '<private-key-file>'. |
| `[indent]` *(int)* | Spaces to indent by (default: 0). |
| `[signerFile]` *(string)* | The public key file of whoever made the archive, if given, to pass on to valt (`--from`). |
{: .args-table}

### showArchiveRestoreCommand()

Output the command, or commands, that runArchiveRestore runs for one way to restore an archive, one per line. What
the manifest chose is quoted where a shell needs it, so that a command means the same if it is copied.


*args*

| | |
|---|---|
| `manifestFile` *(file)* | The archive's manifest. |
| `pathway` *(string)* | 'installed', 'nix' or 'brew'. |
| `archive` *(string)* | The archive's path or name, as shown in the commands. |
| `keyFile` *(string)* | The private key file's path, or a placeholder such as '<private-key-file>'. |
| `[indent]` *(int)* | Spaces to indent by (default: 0). |
| `[signerFile]` *(string)* | The public key file of whoever made the archive, if given. |
{: .args-table}

### showIncludedFiles()

Show the files an archive includes (see Included files), extracted to a directory: a header, then the given
intro (e.g. where they are), then, in name order, each one's name, followed by its note, or, if it has none, how to
open it. Shows nothing if the directory has no included files.


*args*

| | |
|---|---|
| `dir` *(dir)* | The directory holding the included files, e.g. an extracted archive's included/. |
| `[intro]` *(string)* | Text to show after the header, e.g. where the files are. |
| `[keyFile]` *(file)* | The private key file that opened the archive, for the commands that open them. |
| `[signerFile]` *(file)* | The public key file of whoever made the archive, if someone else. |
{: .args-table}

## Secure Archives

A secure archive (a `.valt` file) holds any number of files and directories, encrypted with age to one or more
recipients and signed with minisign. Encryption keeps the contents private; the signatures prove who made it and that
nothing has changed since. So an archive can be stored somewhere less trusted, such as cloud storage or a shared NAS;
corruption or tampering is detected with confidence; and it gives a provenance chain, e.g. for legal or financial
documents.

It is a tar file. The files are packed in a payload, which is signed, then encrypted together with the signature, a
signed manifest (see Manifests below), the public keys and a README; the encrypted file is signed again, and kept next
to its signature, the public keys and a README with instructions for anyone opening it:

    backup-2026-05-28_23.14_PDT.valt
    │
    ├── encrypted.tar.xz.age
    │   ├── payload.tar
    │   ├── payload.tar.minisig2
    │   ├── manifest.json
    │   ├── manifest.json.minisig2
    │   ├── minisign2.pub
    │   ├── age.pub
    │   └── README.txt
    ├── encrypted.tar.xz.age.minisig2
    ├── minisign2.pub
    ├── age.pub
    └── README.txt

The signature inside the encryption means there is always a valid payload signature to check, even if the outer one is
missing or has been tampered with.

The signature files and public signing key are named as minisign names them, so that the commands in the README
work as they are: as above for a post-quantum (SLH-DSA) key, which needs minisign 2.0 or later, and with `.minisig`
and `minisign.pub` for a key made by valt 0.5 or earlier, which signs with an Ed25519 key, as its archives do.

The unencrypted parts can be shared publicly, as a separate *public companion* (`.valt.pub`), which shows who made the
archive and lets anyone check its outer signature without being able to open it:

    backup-2026-05-28_23.14_PDT.valt.pub
    │
    ├── encrypted.tar.xz.age.minisig2
    ├── minisign2.pub
    ├── age.pub
    └── README.txt

`valt archive create` makes both; a missing public companion can be recreated from the archive (extractPublicArchive).

Opening an archive needs only tar, age and minisign, as its README explains; `valt decrypt` (or `valt archive
extract`) verifies both signatures and extracts it in one step, and `valt archive verify` checks it without
extracting.

### Manifests

Every archive has a manifest (`manifest.json`, inside the encryption and signed) saying what it is, with the valt and
archive format versions it was made with; by default, a valt secure archive:

    { "kind": "valt secure archive", "tool": "valt", "version": "0.3.0", "valtVersion": "0.3.0", "archiveVersion": "1.0" }

An archive made by another program can give its own, saying what it is and how to restore it (valt adds the
versions), e.g. a backup that is restored by importing it into a service, not by extracting its unencrypted export.
For example, from a program named notekeeper:

    {
      "kind": "notekeeper backup",
      "tool": "notekeeper",
      "version": "1.2.0",
      "extract": "discouraged",
      "restore": {
        "args": ["restore", "{archive}", "-i", "{identity}"],
        "nix": "github:alex/notekeeper/v1.2.0#restore",
        "brew": "alex/tap/notekeeper"
      }
    }

Before extracting, `valt decrypt` says what the archive is and offers to restore it with the program, in whichever
ways this computer can: the program if it is installed, Nix (running the pinned release without installing it), or
Homebrew (installing it first). It extracts the files only if asked to (`--extract`), and warns when the manifest
discourages it. Like the rest of the archive, a manifest is only accepted when signed by the key that decrypts it, or
the one given with `--from`. The manifest chooses the program and its arguments, so the command is always shown before it
is run, and, for an archive someone else made, only run if the user then says yes. The archive's README gives the same
commands. So that what is shown is what is run, the tool, args, nix and brew must be printable ASCII.

### Included files

Archives made with valt 0.3.6's `archive create --include` can include other encrypted files, still encrypted
(`.valt` archives, and `.age` files with their signatures), under `included/` in the payload, each perhaps with a
note beside it (`FILE.note`) saying how to recover from it. valt no longer makes them: back such files up with
`valt backup` and a backup source instead (see Backup sources in valt/source). When it extracts one, `valt decrypt`
still shows the included files and their notes (see showIncludedFiles).

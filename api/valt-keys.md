---
layout: default
title: "valt/keys"
parent: "Encryption"
grand_parent: API Reference
nav_order: 1
---

# valt/keys

Key pair generation, verification and recipients.

See [Design Notes](#design-notes) below for details.

## Functions

| | |
|---|---|
| [**newValtKeys**](#newvaltkeys) | Create new valt keys, encrypting the private key with a passphrase. |
| [**verifyValtKeys**](#verifyvaltkeys) | Verifies a valt key pair by encrypting sample text with the public key, then decrypting with the private key and comparing results. |
| [**keyType**](#keytype) | Outputs the key type suffix for a valt key file, either "pub" or "key". |
| [**recipient**](#recipient) | Extracts the public encryption key from a valt key file and writes it to standard output. |
| [**useOwnRecipient**](#useownrecipient) | In recipient args, replaces a private key's own public key file (NAME.pub, next to NAME.key) with the public encryption key taken from the private key itself, so that what is encrypted can be read with it whatever the file holds. |
| [**writeValtPublicKey**](#writevaltpublickey) | Writes the public key file (.pub) for a valt private key, recreating it from the private key, which contains everything in it. |
| [**updateValtSigningKey**](#updatevaltsigningkey) | Writes a copy of a valt private key that signs with an Ed25519 key, as keys made by valt 0.5 and earlier do, with a new post-quantum (SLH-DSA) signing key in its place, and the copy's public key. |
| [**verifyUpdatedValtKey**](#verifyupdatedvaltkey) | Verifies a key updated by updateValtSigningKey against the key it was made from, by using both, as a person would after the update. |
| [**signingKeyId**](#signingkeyid) | Outputs the ID of a key file's public signing key, from its untrusted comment, followed by its algorithm (see minisignAlgorithm), e.g. 'DC0E47FA730A43C0 ed25519'. |
| [**newRecipientsFile**](#newrecipientsfile) | Convert one or more valt key files into a recipients file. |
| [**publicSigningKeyToTempFile**](#publicsigningkeytotempfile) | Extracts the public signing key from a valt key file into a temp file. |
| [**signingKeyToTempFile**](#signingkeytotempfile) | Extracts the signing key from a valt private key file into a temp file. |
| [**armorKeyFile**](#armorkeyfile) | Outputs an ASCII-armored PEM-style encoding of a key file to stdout, in age's armor format. |
| [**assertCompatibleRecipients**](#assertcompatiblerecipients) | Fail if the recipients mix post-quantum (age1pq1...) and classic age keys, which age refuses to encrypt to (the file would be open to quantum computers). |
| [**valtReleaseTag**](#valtreleasetag) | Outputs the tag of the valt release current when this valt was built (e.g. v0.1.1), for recovery commands pinned to it (nix run github:phoggy/valt/TAG#recover ...). |
| [**valtCommand**](#valtcommand) | Output the command that runs valt here, for instructions. |
| [**valtDecryptCommand**](#valtdecryptcommand) | Output the command that decrypts a file, for instructions, as typed in a shell, wherever it is run. |
| [**defaultValtKeyFile**](#defaultvaltkeyfile) | Output the path of the default valt private key file, used when no key is specified. |
| [**isDefaultValtKey**](#isdefaultvaltkey) | Succeeds if keyFile is the default valt private key (see defaultValtKeyFile), by whatever path either is given. |
| [**defaultValtKeyFileSource**](#defaultvaltkeyfilesource) | Output where the default valt private key file comes from (see defaultValtKeyFile). |
| [**setDefaultValtKeyFile**](#setdefaultvaltkeyfile) | Set the default valt private key file, the defaultKeyFile setting in valt.conf in the valt config directory (see 'valt config'), or remove the setting. |
| [**prepareValtKey**](#preparevaltkey) | Ask for the passphrase of a valt private key, unless already known, so that what uses the key next does not ask again. |
| [**readNewKeyPassphraseFirst**](#readnewkeypassphrasefirst) | Read the passphrase for the next key newValtKeys makes, before it is made, so that other questions (e.g. the key's name) can come after it. |
{: .list-table}

### newValtKeys()

Create new valt keys, encrypting the private key with a passphrase: the one readNewKeyPassphraseFirst read, if it
was called, else asked for here, when it may show passphrase advice and offer to generate passphrases. Needs
minisign 2.0 or later, for post-quantum (SLH-DSA) signing keys. Produces keys that combine age and minisign keys:

NAME.pub: age public key + minisign public key
NAME.key: age public key + minisign public key + age secret key + minisign secret key


*usage*

`newValtKeys [keyName] [keyDir] [valtPubFileResultVar] [valtKeyFileResultVar]`
{: .usage-signature}

| | |
|---|---|
| `A` | '-' may be passed for any arg to enable passing a subsequent value. |
| `keyName` *(string)* | Optional name for the key files, e.g. 'test' -> test.key & test.pub (default: the user name, see defaultValtKeyName, else 'valt'). |
| `keyDir` *(string)* | Optional directory path where key files will be written (default: ~/.config/valt). |
| `valtPubFileResultVar` *(stringRef)* | Optional var name to assign the public key file. |
| `valtKeyFileResultVar` *(stringRef)* | Optional var name to assign the private key file. |
{: .usage-table}

*example*

```bash
newValtKeys                      # creates USER.pub and USER.key files in the ~/.config/valt/ directory.
newValtKeys - - pubFile keyFile  # same as above but assigns key paths to pubFile keyFile vars.
newValtKeys frodo                # creates frodo.pub and frodo.key in the ~/.config/valt/ directory.
```

*env vars*

| | |
|---|---|
| `allowWeakKeyPassphrase` | When set and non-zero, accepts a passphrase that fails the strength and breach check (default: the passphrase is rejected, since it is all that protects the private key). |
| `skipKeyPassphraseAdvice` | When set and non-zero, skips the passphrase advice. |
{: .args-table}

### verifyValtKeys()

Verifies a valt key pair by encrypting sample text with the public key, then decrypting
with the private key and comparing results. Fails if they do not match. Also signs encrypted
file and verifies the signature.


*usage*

`verifyValtKeys valtPubFile valtKeyFile`
{: .usage-signature}

| | |
|---|---|
| `valtPubFile` *(string)* | Path to the valt public key file. |
| `valtKeyFile` *(string)* | Path to the valt private key file. |
{: .usage-table}

### keyType()

Outputs the key type suffix for a valt key file, either "pub" or "key".


*usage*

`keyType keyFile`
{: .usage-signature}

| | |
|---|---|
| `keyFile` *(string)* | Path to a valt .pub or .key file. |
{: .usage-table}

### recipient()

Extracts the public encryption key from a valt key file and writes it to standard output.
Will accept a private key that will require passphrase input to decrypt.


*usage*

`recipient keyFile`
{: .usage-signature}

| | |
|---|---|
| `keyFile` *(string)* | Path to the key file. |
{: .usage-table}

### useOwnRecipient()

In recipient args, replaces a private key's own public key file (NAME.pub, next to NAME.key) with the public
encryption key taken from the private key itself, so that what is encrypted can be read with it whatever the file
holds. Fails if the file has another: someone may have changed it, to be able to read what is encrypted to it. Other
recipients are left as they are. Requires the private key's passphrase if there is one to replace.


*usage*

`useOwnRecipient keyFile argsRef`
{: .usage-signature}

| | |
|---|---|
| `keyFile` *(file)* | Path to the valt private key file. |
| `argsRef` *(arrayRef)* | Recipient args: any of `-R` PATH, `--recipient-file` PATH, `-r` RECIPIENT and `--recipient` RECIPIENT. |
{: .usage-table}

### writeValtPublicKey()

Writes the public key file (.pub) for a valt private key, recreating it from the private key, which contains
everything in it: the created line, the public signing key and the public encryption key. The result is identical
to the .pub file made with the key. Requires the private key's passphrase.


*usage*

`writeValtPublicKey keyFile pubFile`
{: .usage-signature}

| | |
|---|---|
| `keyFile` *(file)* | Path to the valt private key file. |
| `pubFile` *(string)* | Path to the public key file to write; it is replaced if it exists. |
{: .usage-table}

### updateValtSigningKey()

Writes a copy of a valt private key that signs with an Ed25519 key, as keys made by valt 0.5 and earlier do, with a
new post-quantum (SLH-DSA) signing key in its place, and the copy's public key. Everything else is kept: the age
key, so that files encrypted to the key still decrypt and its public key still encrypts to it; and the public
Ed25519 key, so that signatures made with it still verify. Only the private Ed25519 key is dropped. The copy is
encrypted with the same passphrase, which is asked for unless already known. Needs minisign 2.0 or later.


*usage*

`updateValtSigningKey keyFile newKeyFile newPubFile`
{: .usage-signature}

| | |
|---|---|
| `keyFile` *(file)* | Path to the valt private key file to update; it is not changed. |
| `newKeyFile` *(string)* | Path to write the updated private key file to; it must not exist. |
| `newPubFile` *(string)* | Path to write the updated public key file to; it must not exist. |
{: .usage-table}

### verifyUpdatedValtKey()

Verifies a key updated by updateValtSigningKey against the key it was made from, by using both, as a person would
after the update. The updated pair must pass verifyValtKeys; a file encrypted to the previous key must decrypt with
the updated one, with the same passphrase; a signature made with the previous key must verify with the updated
private and public keys; a signature made with the updated key must be post-quantum (SLH-DSA), and verify; and the
updated key must not have the previous private Ed25519 key. Fails, saying which, if any does not hold. The
passphrase is asked for unless already known.


*usage*

`verifyUpdatedValtKey keyFile newKeyFile newPubFile`
{: .usage-signature}

| | |
|---|---|
| `keyFile` *(file)* | Path to the valt private key file before the update. |
| `newKeyFile` *(file)* | Path to the updated private key file. |
| `newPubFile` *(file)* | Path to the updated public key file. |
{: .usage-table}

### signingKeyId()

Outputs the ID of a key file's public signing key, from its untrusted comment, followed by its algorithm (see
minisignAlgorithm), e.g. 'DC0E47FA730A43C0 ed25519'. Accepts a valt .pub or .key file; algorithm picks one of a key
that has both kinds (default: the SLH-DSA one).


*usage*

`signingKeyId keyFile [algorithm]`
{: .usage-signature}

| | |
|---|---|
| `keyFile` *(file)* | Path to a valt .pub or .key file. |
| `algorithm` *(string)* | Optional: slh-dsa or ed25519. |
{: .usage-table}

### newRecipientsFile()

Convert one or more valt key files into a recipients file. Will accept private keys; each will require passphrase input to
decrypt.


*usage*

`newRecipientsFile recipientsFile keyFile...`
{: .usage-signature}

| | |
|---|---|
| `recipientsFile` *(string)* | Path to the recipients file to create. |
| `keyFile` | (string)...   One or more valt .pub or .key file paths. |
{: .usage-table}

### publicSigningKeyToTempFile()

Extracts the public signing key from a valt key file into a temp file: the post-quantum (SLH-DSA) one, or the
Ed25519 one of a key made by valt 0.5 or earlier.


*usage*

`publicSigningKeyToTempFile valtKeyFile resultFileRef`
{: .usage-signature}

| | |
|---|---|
| `valtKeyFile` *(string)* | Path to a valt .pub or .key file. |
| `resultFileRef` *(stringRef)* | Name of the variable to receive the path to the temp public signing key file. |
{: .usage-table}

### signingKeyToTempFile()

Extracts the signing key from a valt private key file into a temp file: the post-quantum (SLH-DSA) one, or the
Ed25519 one of a key made by valt 0.5 or earlier. The key in it is not encrypted, so it is in secure temp storage,
with a warning if that is not RAM backed; remove it when done. To sign, use signFile, which needs no file.


*usage*

`signingKeyToTempFile valtKeyFile resultFileRef`
{: .usage-signature}

| | |
|---|---|
| `valtKeyFile` *(string)* | Path to the valt private key file. |
| `resultFileRef` *(stringRef)* | Name of the variable to receive the path to the temp private signing key file. |
{: .usage-table}

### armorKeyFile()

Outputs an ASCII-armored PEM-style encoding of a key file to stdout, in age's armor format: base64 in lines of
exactly 64 characters (but the last), which age requires.


*usage*

`armorKeyFile keyFile`
{: .usage-signature}

| | |
|---|---|
| `keyFile` *(string)* | Path to the key file to armor. |
{: .usage-table}

### assertCompatibleRecipients()

Fail if the recipients mix post-quantum (age1pq1...) and classic age keys, which age refuses to encrypt to (the
file would be open to quantum computers). Recipient files are read for their recipients; others are ignored.


*usage*

`assertCompatibleRecipients (-r RECIPIENT | -R PATH)...`
{: .usage-signature}

| | |
|---|---|
| `-r RECIPIENT` | A recipient (age public key). |
| `-R PATH` | A file of recipients, e.g. a valt .pub file. |
{: .usage-table}

### valtReleaseTag()

Outputs the tag of the valt release current when this valt was built (e.g. v0.1.1), for recovery commands pinned to
it (nix run github:phoggy/valt/TAG#recover ...): this version, if it is a release, or for a development version
(e.g. 0.1.1+, as rayvn's release process marks the versions after a release) the release before it, since its own
commit may not be published. Outputs nothing if the version is neither.


*args*

| | |
|---|---|
| `[pkgFile]` *(file)* | The rayvn.pkg to read the version from (default: valt's own). |
{: .args-table}

### valtCommand()

Output the command that runs valt here, for instructions: 'valt', or, when Nix is running it without it being
installed (e.g. the recovery tool), the 'nix run' command that does so again.


*args*

| | |
|---|---|
| `[pkgFile]` *(file)* | valt's rayvn.pkg file, in which a Nix build puts what runs it (default: that of the running valt). |
{: .args-table}

### valtDecryptCommand()

Output the command that decrypts a file, for instructions, as typed in a shell, wherever it is run: with the valt
that is running, even if that is not installed (see valtCommand).


*args*

| | |
|---|---|
| `file` *(file)* | The encrypted file. |
| `[keyFile]` *(string)* | The private key file, left out if it is the default one, or a placeholder such as KEY_FILE. |
| `[signerFile]` *(file)* | The public key file of whoever made it, if not the key's owner. |
{: .args-table}

### defaultValtKeyFile()

Output the path of the default valt private key file, used when no key is specified: the defaultKeyFile setting
(see 'valt config'): VALT_KEY_FILE if set, else defaultKeyFile in valt.conf in the valt config directory (see
setDefaultValtKeyFile), else NAME.key in the valt config directory, NAME being the default key name (see
defaultValtKeyName in valt/settings), or valt if there is none.

### isDefaultValtKey()

Succeeds if keyFile is the default valt private key (see defaultValtKeyFile), by whatever path either is given:
e.g. through a symlink, as on macOS, where /var is /private/var.


*args*

| | |
|---|---|
| `keyFile` *(file)* | The valt private key file. |
{: .args-table}

### defaultValtKeyFileSource()

Output where the default valt private key file comes from (see defaultValtKeyFile): 'VALT_KEY_FILE', the path of
the valt.conf file that sets it, or 'built-in'.

### setDefaultValtKeyFile()

Set the default valt private key file, the defaultKeyFile setting in valt.conf in the valt config directory (see
'valt config'), or remove the setting. Fails if the file is not a valt private key.


*args*

| | |
|---|---|
| `[keyFile]` *(file)* | The valt private key file to use by default; omit to remove the setting. |
{: .args-table}

### prepareValtKey()

Ask for the passphrase of a valt private key, unless already known, so that what uses the key next does not ask
again: the passphrase is kept in rayvnTest_ValtKeyPassphrase, which the caller must declare local, so that it is
forgotten when the caller returns. It is tried on the key at once, and asked for again if wrong, up to 3 times.


*args*

| | |
|---|---|
| `keyFile` *(file)* | The valt private key file. |
{: .args-table}

*example*

```bash
local rayvnTest_ValtKeyPassphrase="${rayvnTest_ValtKeyPassphrase}"
prepareValtKey "${keyFile}"   # asks once, for all of what follows
newSecureArchive -i "${keyFile}" ...
```

### readNewKeyPassphraseFirst()

Read the passphrase for the next key newValtKeys makes, before it is made, so that other questions (e.g. the key's
name) can come after it: newValtKeys then uses it rather than asking. It is asked for as newValtKeys would (the
advice, the question whether you already have a strong passphrase, generated ones to choose from, and the strength
check), but with brief, only the question, not the advice: for when the guide has been shown.


*args*

| | |
|---|---|
| `brief` *(bool)* | Optional: 1 to leave out the advice (default: 0). |
| `timeout` *(int)* | Optional seconds each question waits for a key press (default: the prompts' own). |
{: .args-table}

## Design Notes

valt uses the [age](https://github.com/FiloSottile/age) file encryption system and
[minisign](https://github.com/jedisct1/minisign) digital signatures.

### Post-Quantum Encryption and Signatures

valt keys are always post-quantum age keys (made with `age-keygen -pq`, their public keys starting with `age1pq1`):
a hybrid of ML-KEM-768 and X25519, so that files are protected against future quantum computers, which could break
keys based on elliptic curves alone, the current best practice. This matters for encryption today, since encrypted
files can be recorded now and attacked later. The cost is much larger public keys: about 2,000 characters, where
classic ones have 62. age will not encrypt to both post-quantum and classic keys at once, since the result would be
only as strong as the classic key, so neither does valt.

Signatures are post-quantum too: valt keys sign with minisign's SLH-DSA keys, which need minisign 2.0 or later. A
signature only needs to resist forgery when it is checked, but archives and backups are kept for years, and a
signature checked then should still mean something. SLH-DSA relies only on hash functions, so it is the most
conservative choice; the cost is signatures of about 10 KB, where Ed25519's are under 300 bytes.

Keys made by valt 0.5 and earlier sign with Ed25519 keys instead. They keep working, with any version of minisign,
and their signature files are named `FILE.minisig`, where SLH-DSA ones are `FILE.minisig2` (see 'valt/sign'). An
older minisign cannot check an SLH-DSA signature: valt says so, rather than reporting it as not verifying.

`valt keys --update-signing` gives such a key a post-quantum signing key (see updateValtSigningKey), keeping the rest:
the age key and passphrase, so that files encrypted to it still decrypt, and the public Ed25519 key, so that the
signatures made with it still verify. Only its public key changes for others: those who check its signatures need the
new one for files signed after the update. Before the key files are replaced, verifyUpdatedValtKey checks all of this
by using the updated key with the previous one.

### Key Files

Keys are named after the user name by default, e.g. `alex.key` and `alex.pub` for user `alex`, so that public keys,
which are shared, say whose they are. A valt private key (`NAME.key`) is encrypted with a passphrase, and holds the
age private key, with both minisign keys and the age public key as comments. A valt public key (`NAME.pub`) is plain
text: the age public key, with the minisign public key as comments. Since the private key holds every key,
signature verification and encryption also accept it. The minisign keys are tagged as minisign names their files:
`[minisign2.pub]` and `[minisign2.key]` for SLH-DSA keys, and `[minisign.pub]` and `[minisign.key]` for the Ed25519
keys of keys made by valt 0.5 and earlier.

An example public key, `bob.pub`:

    # created: 2026-04-08T15:20:15-07:00
    #
    # [minisign2.pub] untrusted comment: minisign2 public key 1E4EF3692D1105D4
    # [minisign2.pub] U0zUBREtafNOHlkgAntbSl/WXmufFlxpgUyENAHGKh71EXZrZq3ocWdc
    #
    age1pq1m43p0m52f544e868gyh09rx0wrr6jg8thvcr5cekpdkhzapwa7jjdgh54zlnjp0wny04tcae7h3k5x0s25l3znxpvvq  [ ... ]

A private key, `bob.key`, before it is encrypted (never stored like this):

    # created: 2026-03-10T16:57:47-07:00
    #
    # [minisign2.pub] untrusted comment: minisign2 public key 1E4EF3692D1105D4
    # [minisign2.pub] U0zUBREtafNOHlkgAntbSl/WXmufFlxpgUyENAHGKh71EXZrZq3ocWdc
    #
    # [minisign2.key] untrusted comment: minisign2 encrypted secret key
    # [minisign2.key] U0wAAEIyAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA  [ ... ]
    # public key: age1pq1m43p0m52f544e868gyh09rx0wrr6jg8thvcr5cekpdkhzapwa7jjdgh54zlnjp0wny04tcae7h3k5x0s25l3znxpvvq  [ ... ]
    AGE-SECRET-KEY-PQ-1KVCTA4K9RSW85YHCSE62L9XJ2ULTPG9ZVRF7K6KGGALCGYUDFHGQY2SYX7

And as stored, encrypted with the passphrase:

    age-encryption.org/v1
    -> scrypt WzB5/xdYAB/DggwzorWYPg 18
    tdtd2Ew1tyQU2b34sGgI6o2YajyADGt/0D+eW2GN3bk
    --- VX6tiDvvH5VCkb44Ifnca1R9eUQuk9RauYKrZ9U2Cto
    [... 1565 bytes binary data ...]

### Which Key Each Operation Needs

- Encrypting and signing: the private key, for the private signing key and the public age key.
- Decrypting: the private key, for the private age key.
- Verifying a signature: the public key, for the public signing key.
- Full verification (decrypting too): the private key, for the public signing keys and the private age key.
- Extracting an archive: the private key.

### Storing Keys

Keep backup copies of the private key: being encrypted, it is safe in a password manager, on a USB drive or in
cloud storage, and the paper key is a printed copy. The public key can be shared anywhere, e.g. on GitHub.

`valt keys --force` replaces a key, but keeps the old one, renamed `NAME-replaced-TIMESTAMP.key` (with its public
key and paper key), since only it can decrypt the files encrypted to it.

### Passphrases

When making a key, valt shows advice on strong, memorable passphrases, then asks whether the user needs a new one or
already has one; if new, it offers generated ones to choose from. After the second key, the advice is no longer shown.

---
layout: default
title: "valt/sign"
parent: "Encryption"
grand_parent: API Reference
nav_order: 4
---

# valt/sign

File signing and verification with valt keys.

See [Signature Files](#signature-files) below for details.

## Functions

| | |
|---|---|
| [**signFile**](#signfile) | Sign a file using a valt private key, creating a detached signature file. |
| [**verifyFileSignature**](#verifyfilesignature) | Verify the signature of a file using a valt key. |
| [**isSignedWithKey**](#issignedwithkey) | Succeeds if a signature was made with a valt key, public or private, going by the key's id in it. |
| [**assertSignedWithKey**](#assertsignedwithkey) | Fails, saying what to do, unless a signature was made with a valt key, going by the key's id in it (see isSignedWithKey). |
| [**assertSignerFile**](#assertsignerfile) | Fails unless a file can be given as a signer (the --from option): a valt public key file, with a signing key. |
| [**findSignatureFile**](#findsignaturefile) | Outputs the path of a file's signature file, FILE.minisig2 or FILE.minisig, preferring the first if both exist. |
| [**removeSignatureFiles**](#removesignaturefiles) | Removes a file's signature files, of either kind, if any. |
| [**minisignAlgorithm**](#minisignalgorithm) | Outputs the algorithm of a minisign public key, secret key or signature file. |
| [**minisignVersion**](#minisignversion) | Outputs the version of the installed minisign, e.g. 2.0.0, or nothing if it is not installed. |
| [**minisignSupports**](#minisignsupports) | Succeeds if the installed minisign supports an algorithm (see minisignAlgorithm): SLH-DSA needs minisign 2.0 or later. |
| [**assertMinisignSupports**](#assertminisignsupports) | Fails unless the installed minisign supports an algorithm (see minisignSupports), saying what needed it. |
{: .list-table}

### signFile()

Sign a file using a valt private key, creating a detached signature file.


*usage*

`signFile keyFile targetFile [signatureFile]`
{: .usage-signature}

| | |
|---|---|
| `keyFile` *(string)* | Path to the valt private key file. |
| `targetFile` *(string)* | Path to the file to sign. |
| `signatureFile` *(string)* | Optional path for the signature output file (default: targetFile.minisig2, or targetFile.minisig for an Ed25519 key). |
{: .usage-table}

### verifyFileSignature()

Verify the signature of a file using a valt key. Accepts either a public or private key. Fails, saying why, if the
signature was made with another key, or the file has changed since.


*usage*

`verifyFileSignature keyFile targetFile [signatureFile] [shownFile]`
{: .usage-signature}

| | |
|---|---|
| `keyFile` *(string)* | Path to a valt .pub or .key file. |
| `targetFile` *(string)* | Path to the file to verify. |
| `signatureFile` *(string)* | Optional path to the signature file (default: the one findSignatureFile finds). |
| `shownFile` *(string)* | Optional path to show in messages, if targetFile is a copy (default: targetFile). |
{: .usage-table}

### isSignedWithKey()

Succeeds if a signature was made with a valt key, public or private, going by the key's id in it. This does not verify
the signature: see verifyFileSignature.


*usage*

`isSignedWithKey keyFile signatureFile`
{: .usage-signature}

| | |
|---|---|
| `keyFile` *(string)* | Path to a valt .pub or .key file. |
| `signatureFile` *(string)* | Path to the signature file. |
{: .usage-table}

### assertSignedWithKey()

Fails, saying what to do, unless a signature was made with a valt key, going by the key's id in it (see
isSignedWithKey): someone else may have made the file, whose public key is then needed (the --from option).


*usage*

`assertSignedWithKey keyFile signatureFile file [signerGiven]`
{: .usage-signature}

| | |
|---|---|
| `keyFile` *(string)* | Path to a valt .pub or .key file. |
| `signatureFile` *(string)* | Path to the signature file. |
| `file` *(string)* | Path to the signed file or archive, as it should be shown. |
| `signerGiven` *(int)* | 1 if keyFile is a signer's public key that the user gave with `--from` (default: 0). |
{: .usage-table}

### assertSignerFile()

Fails unless a file can be given as a signer (the --from option): a valt public key file, with a signing key.


*args*

| | |
|---|---|
| `file` *(file)* | The file to check. |
{: .args-table}

### findSignatureFile()

Outputs the path of a file's signature file, FILE.minisig2 or FILE.minisig, preferring the first if both exist.
Returns 1 if there is neither.


*usage*

`findSignatureFile file`
{: .usage-signature}

| | |
|---|---|
| `file` *(string)* | Path to the signed file. |
{: .usage-table}

### removeSignatureFiles()

Removes a file's signature files, of either kind, if any.


*usage*

`removeSignatureFiles file`
{: .usage-signature}

| | |
|---|---|
| `file` *(string)* | Path to the signed file. |
{: .usage-table}

### minisignAlgorithm()

Outputs the algorithm of a minisign public key, secret key or signature file: slh-dsa (post-quantum, made by
minisign 2.0 or later) or ed25519. Fails if the file is neither.


*usage*

`minisignAlgorithm file`
{: .usage-signature}

| | |
|---|---|
| `file` *(string)* | Path to a minisign key or signature file. |
{: .usage-table}

### minisignVersion()

Outputs the version of the installed minisign, e.g. 2.0.0, or nothing if it is not installed.

### minisignSupports()

Succeeds if the installed minisign supports an algorithm (see minisignAlgorithm): SLH-DSA needs minisign 2.0 or
later.


*usage*

`minisignSupports algorithm`
{: .usage-signature}

| | |
|---|---|
| `algorithm` *(string)* | slh-dsa or ed25519. |
{: .usage-table}

### assertMinisignSupports()

Fails unless the installed minisign supports an algorithm (see minisignSupports), saying what needed it.


*usage*

`assertMinisignSupports algorithm what...`
{: .usage-signature}

| | |
|---|---|
| `algorithm` *(string)* | slh-dsa or ed25519. |
| `what` | (string)...    What needs it, as args for show(), e.g. "Signing with" path FILE. |
{: .usage-table}

## Signature Files

A signature is kept next to the file it signs, named after the file and the kind of signing key that made it, as
minisign itself names them: `FILE.minisig2` for a post-quantum (SLH-DSA) key, which needs minisign 2.0 or later, and
`FILE.minisig` for an Ed25519 key, as made by valt 0.5 and earlier. Both are checked, with the matching public key.

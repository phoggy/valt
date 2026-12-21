---
layout: default
title: "valt/paper-keys"
parent: "Paper Keys"
grand_parent: API Reference
nav_order: 8
---

# valt/paper-keys

Paper key PDF generation from your key info, and reminders to keep it current.

See [Key Info for Each Key](#key-info-for-each-key) below for details.

## Functions

| | |
|---|---|
| [**keyInfoFileFor**](#keyinfofilefor) | Outputs the key info file a private key's paper key is made from. |
| [**ownKeyInfoFile**](#ownkeyinfofile) | Outputs the path of a private key's own key info file, NAME.key-info.json next to NAME.key, whether or not it exists. |
| [**sharedKeyInfoFile**](#sharedkeyinfofile) | Outputs the path of the shared key info file, key-info.json in the valt config directory, used by keys without their own (see keyInfoFileFor). |
| [**preparePaperKey**](#preparepaperkey) | Checks that the key info file is complete, so that a paper key PDF can be made from it, exiting with what it still needs if not (see keyInfoProblems). |
| [**remindPaperKey**](#remindpaperkey) | Warns if a valt private key has no paper key, or if its paper key is older than the key or the key info file. |
| [**paperKeyCommand**](#paperkeycommand) | Outputs the paper command for a private key file, omitting the path if it is the default key. |
| [**newPaperKey**](#newpaperkey) | Generates a paper key PDF from a private key file, storing the output path in a result variable. |
| [**showPaperKeyNextSteps**](#showpaperkeynextsteps) | Shows the steps to take after a paper key is generated, as a numbered list, and that valt will ask about them later (see remindPaperKey). |
| [**showKeyBackupAdvice**](#showkeybackupadvice) | Shows why and how to back up a private key file. |
{: .list-table}

### keyInfoFileFor()

Outputs the key info file a private key's paper key is made from: its own (see ownKeyInfoFile) if it has one,
otherwise the shared one (see sharedKeyInfoFile).


*args*

| | |
|---|---|
| `keyFile` *(string)* | Path to a private key file. |
{: .args-table}

### ownKeyInfoFile()

Outputs the path of a private key's own key info file, NAME.key-info.json next to NAME.key, whether or not it exists.


*args*

| | |
|---|---|
| `keyFile` *(string)* | Path to a private key file. |
{: .args-table}

### sharedKeyInfoFile()

Outputs the path of the shared key info file, key-info.json in the valt config directory, used by keys without their
own (see keyInfoFileFor).

### preparePaperKey()

Checks that the key info file is complete, so that a paper key PDF can be made from it, exiting with what it still
needs if not (see keyInfoProblems).


*args*

| | |
|---|---|
| `[keyInfoFile]` *(string)* | Path to the key info file (default: ${valtConfigDir}/key-info.json) |
{: .args-table}

### remindPaperKey()

Warns if a valt private key has no paper key, or if its paper key is older than the key or
the key info file. Otherwise, when at a terminal, asks whether the paper key has been printed
and its copies stored securely. Then, whatever the paper key's state, asks whether the private
key file has been backed up. Each question offers to be reminded in a number of days or to stop
asking. The answers are kept per paper key and per key file, so a regenerated paper key, or a
replaced key, is asked about again. Does nothing for files that are not valt private keys.


*args*

| | |
|---|---|
| `keyFile` *(string)* | Path to a private key file. |
| `[keyInfoFile]` *(string)* | Path to the key info file (default: the key's, see keyInfoFileFor) |
{: .args-table}

*env vars*

| | |
|---|---|
| `rayvnTest_PaperKeyAnswers` | Test hook: answers to use instead of prompting, in order, separated by spaces: 'yes', 'stop', 'remind:DAYS' or 'timeout'. |
{: .args-table}

### paperKeyCommand()

Outputs the paper command for a private key file, omitting the path if it is the default key.


*args*

| | |
|---|---|
| `keyFile` *(file)* | Path to a private key file. |
{: .args-table}

### newPaperKey()

Generates a paper key PDF from a private key file, storing the output path in a result variable.


*args*

| | |
|---|---|
| `privateKeyFile` *(string)* | Path to the private key file. |
| `resultVarRef` *(string)* | Name of the variable to receive the output paper key file path. |
| `[keyInfoFile]` *(string)* | Path to the key info file (default: the key's, see keyInfoFileFor). |
| `[styleFile]` *(string)* | Path to an optional typst style override file (see etc/key-doc-style.typ). |
| `[templateFile]` *(string)* | Path to a typst template file (default: ${valtHome}/etc/key-doc-template.typ). |
{: .args-table}

### showPaperKeyNextSteps()

Shows the steps to take after a paper key is generated, as a numbered list, and that valt will ask about them
later (see remindPaperKey).


*args*

| | |
|---|---|
| `keyFile` *(string)* | Path to the private key file the paper key was made from, for the step to back it up. |
| `[replacing]` *(bool)* | 1 if the paper key replaced an earlier one, adding a step to destroy its printed copies (default: 0). |
{: .args-table}

### showKeyBackupAdvice()

Shows why and how to back up a private key file: copies are safe to keep, since it is encrypted with its
passphrase, and without one, losing the computer leaves only the paper key (if any) to recover files with. Says
that valt will ask whether it has been backed up until confirmed (see remindPaperKey).


*args*

| | |
|---|---|
| `keyFile` *(string)* | Path to the private key file. |
{: .args-table}

## Key Info for Each Key

A paper key is personalized from key info (see 'valt/key-info'). Most of it is about the person whose keys they are,
so the keys share one key info file, key-info.json in the valt config directory. A key can instead have its own,
NAME.key-info.json next to NAME.key, e.g. a key made for someone else, or one whose passphrase is kept elsewhere;
'valt key-info KEY' makes one, starting from a copy of the shared one. A key uses its own key info file if it has
one, otherwise the shared one (see keyInfoFileFor), so that a change to the shared one reaches every key that uses it.

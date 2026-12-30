---
layout: default
title: "valt/password"
parent: "Passwords"
grand_parent: API Reference
nav_order: 10
---

# valt/password

Password and passphrase generation, secure input and strength estimates.

## Functions

| | |
|---|---|
| [**generatePassword**](#generatepassword) | Generates a random password of letters, digits and symbols, with at least one lowercase letter, capital, digit and symbol. |
| [**generatePassphrase**](#generatepassphrase) | Generates a random passphrase using the Orchard Street Long word list (17,576 words) via phraze. |
| [**choosePassphrase**](#choosepassphrase) | Shows random passphrases on the terminal for the user to choose one of and record, then asks whether they have. |
| [**showNewPassword**](#shownewpassword) | Shows a random password on the terminal for the user to record, then asks whether they have. |
| [**readConfirmedPassword**](#readconfirmedpassword) | Interactively prompts for a password twice and stores the confirmed result in resultVarRef. |
| [**readPassword**](#readpassword) | Interactively prompts for a password, storing the result in resultVarRef. |
| [**passwordStrength**](#passwordstrength) | Evaluates password strength and breach status, populating a formatted report array. |
{: .list-table}

### generatePassword()

Generates a random password of letters, digits and symbols, with at least one lowercase letter, capital, digit and
symbol. Fails if it is too short for that.


*args*

| | |
|---|---|
| `resultVarName` *(stringRef)* | Name of the variable to receive the password. |
| `[length]` *(int)* | Password length (default: 20). |
| `[symbols]` *(string)* | The symbols that may be used, '' for none (default: '!@#$%^&*'). |
{: .args-table}

### generatePassphrase()

Generates a random passphrase using the Orchard Street Long word list (17,576 words) via phraze.


*args*

| | |
|---|---|
| `resultVarName` *(stringRef)* | Name of the variable to receive the passphrase. |
| `[wordCount]` *(int)* | Number of words in the passphrase (default: 5). |
| `[separator]` *(string)* | String placed between words, '' for none (default: ' '). |
{: .args-table}

### choosePassphrase()

Shows random passphrases on the terminal for the user to choose one of and record, then asks whether they have. The
list is on the terminal's alternate screen, so that it never goes into the scrollback, and is gone once answered.
As many as fit are shown, up to 32, in columns. "Show me different ones" and "Cancel" are added to the choices.
Fails unless interactive, or if the window is too small: nothing else keeps the list out of the scrollback.


*args*

| | |
|---|---|
| `choicesVar` *(arrayRef)* | Name of the array var containing the answers that mean one was recorded. |
| `resultVar` *(stringRef)* | Name of the variable to receive the index of the answer given. |
| `[afterwards]` *(string)* | What happens once the list is cleared, to end "This list is then cleared," (default: ''). |
| `[reason]` *(string)* | Text to show first, e.g. why one that was entered was rejected (default: ''). |
| `[wordCount]` *(int)* | Number of words in each passphrase (default: 5). |
| `[separator]` *(string)* | String placed between words, '' for none (default: ' '). |
{: .args-table}

*returns*

| | |
|---|---|
| `0` | the user recorded one |
| `124` | no answer in 5 minutes (time to record one) |
| `130` | cancelled |
{: .args-table}

### showNewPassword()

Shows a random password on the terminal for the user to record, then asks whether they have. Like the list shown by
choosePassphrase, it is on the terminal's alternate screen, so that it never goes into the scrollback, and is gone
once answered. Fails unless interactive, or if the window is too small.


*args*

| | |
|---|---|
| `[length]` *(int)* | Password length (default: 20). |
| `[symbols]` *(string)* | The symbols that may be used, '' for none (default: '!@#$%^&*'). |
{: .args-table}

*returns*

| | |
|---|---|
| `0` | the user recorded it |
| `124` | no answer in 5 minutes (time to record it) |
| `130` | cancelled |
{: .args-table}

### readConfirmedPassword()

Interactively prompts for a password twice and stores the confirmed result in resultVarRef.
Fails if the first entry is empty or the two entries do not match. Returns 1 if the strength test (when requested)
finds the first entry unsafe, after showing why.


*args*

| | |
|---|---|
| `prompt` *(string)* | Label displayed before the first entry; 'Confirm' is shown, aligned, before the second. |
| `resultVarRef` *(stringRef)* | Name of the variable to receive the confirmed password. |
| `[testUseCase]` *('account'\|'file')* | Test the first entry's strength and breach status if provided (default: ''). |
| `[testThreatLevel]` *('casual'\|'motivated'\|'professional'\|'nation-state')* | How much guessing power to judge strength against (default: 'professional'). |
| `[timeout]` *(int)* | Seconds to wait for each entry (default: as readPassword). |
{: .args-table}

### readPassword()

Interactively prompts for a password, storing the result in resultVarRef.


*args*

| | |
|---|---|
| `prompt` *(string)* | Label displayed before the input field. |
| `resultVarRef` *(stringRef)* | Name of the variable to receive the entered password. |
| `[strengthUseCase]` *(string)* | If provided, estimates password strength and breach status; either 'account' (online/offline attacks against a service whose password hashing you don't control) or 'file' (offline attacks against an Age-encrypted file or private key, at Age's default scrypt work factor). |
| `[threatLevel]` *(string)* | Guessing power to judge the strength verdict against: 'casual', 'motivated', 'professional', or 'nation-state' (default: 'professional'). |
| `[timeout]` *(int)* | Seconds to wait for a key press (default: the rayvn promptTimeout setting, if set, else 300: a passphrase may have to be fetched, e.g. from a password manager). The setting is also used if it is longer than the timeout given. |
{: .args-table}

*env vars*

| | |
|---|---|
| `passwordVisibility` | Controls input display: 'none' hides input, 'hide' masks it, 'show' reveals it (default: 'none'). [R/W] |
| `skipReadPasswordStrength` | When set and non-zero, disables strength checking. |
{: .args-table}

*returns*

| | |
|---|---|
| `0` | password accepted (with a warning shown if known breaches could not be checked) |
| `1` | password is unsafe: too weak, or found in a known breach |
| `124,` | 130  when input is hidden: nothing was entered in time, or cancelled (ESC, or nothing entered) |
{: .args-table}

### passwordStrength()

Evaluates password strength and breach status, populating a formatted report array: element 0 is a summary, and
later elements give more detail.


*args*

| | |
|---|---|
| `passVar` *(stringRef)* | Name of the variable holding the password to check. |
| `useCase` *(string)* | 'account' (online/offline attacks against a service whose password hashing you don't control) or 'file' (offline attacks against an Age-encrypted file or private key, at Age's default scrypt work factor). |
| `threatLevel` *(string)* | Guessing power to judge the strength verdict against: 'casual', 'motivated', 'professional', or 'nation-state' (default: 'professional'). |
| `scoreRef` *(intRef)* | Name of the variable to receive the 1-4 strength score. |
| `resultArrayRef` *(arrayRef)* | Name of the array variable to populate with the formatted strength report. |
{: .args-table}

*returns*

| | |
|---|---|
| `0` | Password appears safe to use. |
| `1` | Password is unsafe: present in a known breach, or strength score is below 3. |
| `2` | Password is strong enough but breach status could not be checked (e.g. offline). |
{: .args-table}

*notes*


Fails if the strength could not be checked, i.e. mrld failed or its report is not as expected.

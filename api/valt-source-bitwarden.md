---
layout: default
title: "valt/source-bitwarden"
parent: "Internals"
grand_parent: API Reference
nav_order: 14
---

# valt/source-bitwarden

The bitwarden backup source: a Bitwarden vault, with its attachments.

> **Internal:** this library is part of valt's own implementation. Its functions are not meant to be called from your scripts, and may change in any release.

## Functions

| | |
|---|---|
| [**sourceBitwardenRequires**](#sourcebitwardenrequires) | The bitwarden source's Requires hook: the Bitwarden CLI, which Nix can build only on Linux. |
| [**sourceBitwardenDescribe**](#sourcebitwardendescribe) | The bitwarden source's Describe hook: what it backs up. |
| [**sourceBitwardenSettings**](#sourcebitwardensettings) | The bitwarden source's Settings hook: the server, e.g. https://vault.bitwarden.com. |
| [**sourceBitwardenOpen**](#sourcebitwardenopen) | The bitwarden source's Open hook. |
| [**sourceBitwardenSize**](#sourcebitwardensize) | The bitwarden source's Size hook: the megabytes the vault's export needs. |
| [**sourceBitwardenCollect**](#sourcebitwardencollect) | The bitwarden source's Collect hook. |
| [**sourceBitwardenRestore**](#sourcebitwardenrestore) | The bitwarden source's Restore hook. |
| [**sourceBitwardenNote**](#sourcebitwardennote) | The bitwarden source's Note hook: where the restore's note is, and that logging in again may be needed. |
| [**sourceBitwardenLookup**](#sourcebitwardenlookup) | The bitwarden source's Lookup hook: for a vault-item, where the item of that name is in the restored vault. |
| [**sourceBitwardenClose**](#sourcebitwardenclose) | The bitwarden source's Close hook. |
{: .list-table}

### sourceBitwardenRequires()

The bitwarden source's Requires hook: the Bitwarden CLI, which Nix can build only on Linux.

### sourceBitwardenDescribe()

The bitwarden source's Describe hook: what it backs up.

### sourceBitwardenSettings()

The bitwarden source's Settings hook: the server, e.g. https://vault.bitwarden.com.

### sourceBitwardenOpen()

The bitwarden source's Open hook: logs in to and unlocks the vault; on restore, on the server the backup came from,
and checks that the vault is empty. If someone else made the backup, asks before logging in to a server that it names.
Then says which vault it will export, or restore into: by its account's email address, if known (see vaultEmail).


*args*

| | |
|---|---|
| `mode` *(string)* | backup or restore. |
| `[part]` *(dir)* | Its part of the backup, on restore. |
{: .args-table}

### sourceBitwardenSize()

The bitwarden source's Size hook: the megabytes the vault's export needs.

### sourceBitwardenCollect()

The bitwarden source's Collect hook: exports the vault and its attachments, showing each step and how far it has
got (see sourceProgress), and records how many and the server.


*args*

| | |
|---|---|
| `dir` *(dir)* | Where to put its data. |
{: .args-table}

### sourceBitwardenRestore()

The bitwarden source's Restore hook: imports the vault's items and folders, and uploads its attachments, showing
each step and how far it has got (see sourceProgress).


*args*

| | |
|---|---|
| `part` *(dir)* | Its part of the backup. |
{: .args-table}

### sourceBitwardenNote()

The bitwarden source's Note hook: where the restore's note is, and that logging in again may be needed.


*args*

| | |
|---|---|
| `part` *(dir)* | Its part of the backup. |
{: .args-table}

### sourceBitwardenLookup()

The bitwarden source's Lookup hook: for a vault-item, where the item of that name is in the restored vault.


*args*

| | |
|---|---|
| `kind` *(string)* | What is looked up, e.g. vault-item. |
| `value` *(string)* | Its name. |
{: .args-table}

### sourceBitwardenClose()

The bitwarden source's Close hook: logs out of the vault, unless it used a parent session; after a restore that did
not finish, first says that the vault must be emptied.


*args*

| | |
|---|---|
| `mode` *(string)* | backup or restore. |
| `[exiting]` *(string)* | 'exiting' if valt is exiting early, when no spinner can be shown. |
{: .args-table}

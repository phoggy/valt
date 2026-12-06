---
layout: default
title: API Reference
nav_order: 2
has_children: true
---

# API Reference

Documentation for all public functions in valt's libraries.

### Encryption

| Library | Description |
|---|---|
| [valt/keys](/valt/api/valt-keys) | Key pair generation, verification and recipients. |
| [valt/encrypt](/valt/api/valt-encrypt) | Encryption with public keys or a passphrase. |
| [valt/decrypt](/valt/api/valt-decrypt) | Decryption with a private key or a passphrase. |
| [valt/sign](/valt/api/valt-sign) | File signing and verification with valt keys. |
| [valt/archive](/valt/api/valt-archive) | Signed, encrypted secure archives of files and directories. |

### Writing Backup Sources

For a project that adds its own backup source, as [wardn](/wardn) adds `bitwarden` (see [Backups](/valt/#backups)).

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

These libraries are part of valt's own implementation, such as its `2fas` backup source: their functions are not meant to be called from your scripts, and may change in any release.

| Library | Description |
|---|---|
| [valt/source-2fas](/valt/api/valt-source-2fas) | The 2fas backup source: 2FAS authenticator tokens. |

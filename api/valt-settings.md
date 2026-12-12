---
layout: default
title: "valt/settings"
parent: "Internals"
grand_parent: API Reference
nav_order: 15
---

# valt/settings

valt's settings, kept in valt.conf in the valt config directory and shown and changed with 'valt config' (see defineSetting in rayvn/config): the default key, the backup preferences, and the backup sources' settings.

> **Internal:** this library is part of valt's own implementation. Its functions are not meant to be called from your scripts, and may change in any release.

## Functions

| | |
|---|---|
| [**defaultValtKeyName**](#defaultvaltkeyname) | Output the name for a new key when none is given. |
| [**valtSourceSettingName**](#valtsourcesettingname) | Outputs the name of a backup source's setting (see 'valt config'). |
| [**migrateValtSourceSettings**](#migratevaltsourcesettings) | Moves the backup sources' settings from sources.json, where valt 0.6 kept them, into valt.conf (see valtSourceSettingName), once, then removes sources.json. |
{: .list-table}

### defaultValtKeyName()

Output the name for a new key when none is given: the user name, so that keys (above all public keys, which are
shared) are told apart by whose they are, e.g. alex.key and alex.pub. Outputs nothing, and fails, if the user
name is a generic one, such as root, admin or ubuntu, or not usable as a file name.

### valtSourceSettingName()

Outputs the name of a backup source's setting (see 'valt config'): NAME:KEY for one of valt's sources, e.g.
bitwarden:server, else PROJECT/NAME:KEY, as sources are named (see sourceFullName in valt/source). In valt.conf,
they are kept in the sources array, e.g. declare -A sources=([bitwarden:server]=...).


*args*

| | |
|---|---|
| `source` *(string)* | The source's full name, PROJECT/NAME, e.g. valt/bitwarden. |
| `key` *(string)* | The setting's key, e.g. server. |
{: .args-table}

### migrateValtSourceSettings()

Moves the backup sources' settings from sources.json, where valt 0.6 kept them, into valt.conf (see
valtSourceSettingName), once, then removes sources.json; and renames those saved in valt.conf by an older valt,
e.g. valt/2fas.passwordItem or wardn/bitwarden.server. Does nothing if there are none.

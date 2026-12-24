---
layout: default
title: "valt/source-2fas"
parent: "Internals"
grand_parent: API Reference
nav_order: 13
---

# valt/source-2fas

The 2fas backup source: 2FAS authenticator tokens.

> **Internal:** this library is part of valt's own implementation. Its functions are not meant to be called from your scripts, and may change in any release.

## Functions

| | |
|---|---|
| [**source2FASRequires**](#source2fasrequires) | The 2fas source's Requires hook: nothing beyond valt. |
| [**source2FASDescribe**](#source2fasdescribe) | The 2fas source's Describe hook: what it backs up. |
| [**source2FASSettings**](#source2fassettings) | The 2fas source's Settings hook: the password manager item that holds the export password. |
| [**source2FASFind**](#source2fasfind) | The 2fas source's Find hook (see Snapshot sources in valt/snapshot). |
| [**source2FASOpen**](#source2fasopen) | The 2fas source's Open hook (see snapshotOpen), saying how to make an export. |
| [**source2FASSize**](#source2fassize) | The 2fas source's Size hook (see snapshotSize). |
| [**source2FASCollect**](#source2fascollect) | The 2fas source's Collect hook (see snapshotCollect). |
| [**source2FASRestore**](#source2fasrestore) | The 2fas source's Restore hook (see snapshotRestore). |
| [**source2FASNote**](#source2fasnote) | The 2fas source's Note hook: how to open the restored export, and import it into 2FAS on a phone. |
| [**source2FASClose**](#source2fasclose) | The 2fas source's Close hook (see snapshotClose). |
{: .list-table}

### source2FASRequires()

The 2fas source's Requires hook: nothing beyond valt.

### source2FASDescribe()

The 2fas source's Describe hook: what it backs up.

### source2FASSettings()

The 2fas source's Settings hook: the password manager item that holds the export password.

### source2FASFind()

The 2fas source's Find hook (see Snapshot sources in valt/snapshot): the 2FAS exports in your downloads directory
(see downloadsDir), each with the time in its name, also if a browser or Finder added to it, e.g. ' (1)' or ' 2'.
Fails if that directory cannot be read, since a new export in it would be missed.

### source2FASOpen()

The 2fas source's Open hook (see snapshotOpen), saying how to make an export.


*args*

| | |
|---|---|
| `mode` *(string)* | backup or restore. |
| `[part]` *(dir)* | Its part of the backup, on restore. |
{: .args-table}

### source2FASSize()

The 2fas source's Size hook (see snapshotSize).

### source2FASCollect()

The 2fas source's Collect hook (see snapshotCollect).


*args*

| | |
|---|---|
| `dir` *(dir)* | Where to put its data. |
{: .args-table}

### source2FASRestore()

The 2fas source's Restore hook (see snapshotRestore).


*args*

| | |
|---|---|
| `part` *(dir)* | Its part of the backup. |
{: .args-table}

### source2FASNote()

The 2fas source's Note hook: how to open the restored export, and import it into 2FAS on a phone.


*args*

| | |
|---|---|
| `part` *(dir)* | Its part of the backup. |
{: .args-table}

### source2FASClose()

The 2fas source's Close hook (see snapshotClose).


*args*

| | |
|---|---|
| `mode` *(string)* | backup or restore. |
{: .args-table}

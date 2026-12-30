---
layout: default
title: "valt/snapshot"
parent: "Writing Backup Sources"
grand_parent: API Reference
nav_order: 7
---

# valt/snapshot

Snapshot sources: data exported by hand, kept encrypted between backups.

See [Snapshot sources](#snapshot-sources) below for details.

> **For writing backup sources:** these are all a source of data exported by hand needs.

## Functions

| | |
|---|---|
| [**snapshotOpen**](#snapshotopen) | A snapshot source's Open hook (see Snapshot sources). |
| [**snapshotSize**](#snapshotsize) | A snapshot source's Size hook (see Snapshot sources). |
| [**snapshotCollect**](#snapshotcollect) | A snapshot source's Collect hook (see Snapshot sources). |
| [**snapshotRestore**](#snapshotrestore) | A snapshot source's Restore hook (see Snapshot sources). |
| [**snapshotClose**](#snapshotclose) | A snapshot source's Close hook (see Snapshot sources): nothing to do. |
| [**snapshotRestoredFile**](#snapshotrestoredfile) | Outputs the path a snapshot source's export is restored to (see snapshotRestore), for its note. |
| [**snapshotKeyHint**](#snapshotkeyhint) | For a snapshot source's note. |
| [**snapshotOpenCommand**](#snapshotopencommand) | For a snapshot source's note. |
| [**compactTimeEpoch**](#compacttimeepoch) | For a snapshot source's Find hook. |
| [**snapshotTransferHint**](#snapshottransferhint) | For a snapshot source's how-to text and note. |
{: .list-table}

### snapshotOpen()

A snapshot source's Open hook (see Snapshot sources): on backup, finds a new export and asks whether to take it,
then fails if there is neither that nor a stored copy, saying how to make one; on restore, checks that the backup
has its copy. It does not use your key, whose passphrase is asked for after every source's Open.


*usage*

`snapshotOpen [-h HOW] mode [part]`
{: .usage-signature}

| | |
|---|---|
| `-h HOW` *(string)* | How to make an export and where to put it, so that Find finds it: shown on lines of its own when there is none, or the stored one is old. It may have several lines, e.g. numbered steps. |
| `mode` *(string)* | backup or restore. |
| `[part]` *(dir)* | Its part of the backup, on restore. |
{: .usage-table}

### snapshotSize()

A snapshot source's Size hook (see Snapshot sources): outputs the megabytes its export needs: the one its Open
took, else the stored one.

### snapshotCollect()

A snapshot source's Collect hook (see Snapshot sources): stores the export its Open took, if any (see Snapshot
sources); then, after checking the stored export's signature, copies both into the backup, or, if that has other
recipients, encrypts the export again for them all and signs it. Records the file, when it was exported, and whether
it is shared.


*args*

| | |
|---|---|
| `dir` *(dir)* | Where to put them. |
{: .args-table}

### snapshotRestore()

A snapshot source's Restore hook (see Snapshot sources): saves its export, still encrypted, with its signature,
into the restore's directory for the source, after checking that whoever made the backup signed it (see
sourceSignerFile in valt/source).


*args*

| | |
|---|---|
| `part` *(dir)* | Its part of the backup. |
{: .args-table}

### snapshotClose()

A snapshot source's Close hook (see Snapshot sources): nothing to do.


*args*

| | |
|---|---|
| `mode` *(string)* | backup or restore. |
{: .args-table}

### snapshotRestoredFile()

Outputs the path a snapshot source's export is restored to (see snapshotRestore), for its note.

### snapshotKeyHint()

For a snapshot source's note: outputs which key opens the restored export, to follow 'Open it with': that of the
backup, but for one that someone else made with valt 0.10 or earlier, which encrypted it only to their own key.

### snapshotOpenCommand()

For a snapshot source's note: outputs the command that opens the restored export, wherever it is run: with the valt
that is running, even if that is not installed (see valtCommand), and with the key, unless it is the default one.

### compactTimeEpoch()

For a snapshot source's Find hook: outputs the epoch seconds of a compact local time, YYYYMMDDHHMMSS, as some apps
put in the names of their exports (e.g. 2fas-backup-20261119130716.2fas). Fails if it is not one.


*args*

| | |
|---|---|
| `compactTime` *(string)* | The time, e.g. 20261119130716. |
{: .args-table}

### snapshotTransferHint()

For a snapshot source's how-to text and note: outputs a short suggestion of how to copy a file between a phone and
this computer, e.g. 'e.g. with AirDrop' on macOS.

## Snapshot sources

Some data can only be exported by hand, e.g. an authenticator app's tokens, exported with a password from its
settings and copied to the computer. A snapshot source keeps the newest export (and the 2 before it) encrypted to
your key, signed, in a store between backups, `~/valt-sources/PROJECT/NAME/`, which holds only encrypted, signed files:

- On backup, snapshotOpen calls the source's one extra hook, `Find`, which outputs a line for each new export it
  finds: its path, or, when the export's name holds a better time than its file's, that time (epoch seconds), a tab,
  then its path; it returns 1 if it cannot look, which fails the backup. For the newest one, it asks whether to take
  it, and delete all it found once it is stored; if that is no newer than the stored copy, it asks instead whether to
  delete what it found. With valt backup --yes, neither is asked: the newest is taken if it is newer, and only exports
  identical to the stored copy are deleted; any other is left, saying so. Either way snapshotCollect deletes them,
  once it has checked that the stored copy is signed by your key and decrypts. It fails if there is neither an export
  taken nor a copy in the store, saying how to make one (the source gives snapshotOpen that text), and warns about a
  copy older than snapshotMaxAge days (a setting, 90 if not set; see 'valt config'). Then, once your key's passphrase
  has been asked for, snapshotCollect encrypts a taken export to your key, signs it, checks that it decrypts to the
  export, deletes the exports found (see above) and all but the last 3 copies in the store, and adds the new copy to
  the backup: if that has other recipients, encrypted again to them all, so that whoever can open the backup can open
  it. The others are only kept in case the new one is not really newer (its name says when it was made, but
  not in which time zone), or is no good: to go back to one, delete those after it, with their signatures.
- The stored copy's name holds the time of its export, which is the time used: a file's own time is lost when the store
  is copied to another computer, say. Times are compared as written, since those in exports' names have no zone.
- On restore, snapshotRestore saves it, still encrypted, into the restore's directory for the source (see
  sourceRestoreDir), with its signature checked: the source's note says how to open it, with `valt decrypt`.

A snapshot source's hooks are then one line each, except Describe, Find and Note (see the 2fas source, valt/source-2fas):

    sourceNameOpen()    { snapshotOpen -h "In the app, use Settings → Export, then copy the file to ${ downloadsDir; }." "$@"; }
    sourceNameSize()    { snapshotSize; }
    sourceNameCollect() { snapshotCollect "$@"; }
    sourceNameRestore() { snapshotRestore "$@"; }
    sourceNameClose()   { snapshotClose "$@"; }
    sourceNameLookup()  { return 1; }

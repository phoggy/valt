---
layout: default
title: "valt/source"
parent: "Writing Backup Sources"
grand_parent: API Reference
nav_order: 6
---

# valt/source

Backup sources, the helpers their hooks use, and making and restoring backups of them.

See [Backup sources](#backup-sources) below for details.

> **For writing backup sources:** the hooks a source defines, and the functions they call.

## Functions

| | |
|---|---|
| [**sourceFullName**](#sourcefullname) | Outputs a source's full name, PROJECT/NAME (see Backup sources), from a name as given: PROJECT/NAME, or just NAME. |
| [**loadSource**](#loadsource) | Load a source (see Backup sources), checking that it has every hook. |
| [**callSourceHook**](#callsourcehook) | Call one of a source's hooks (see Backup sources), with the helpers acting on that source. |
| [**defineSourceSettings**](#definesourcesettings) | Declares the settings of the sources found (valt's, and those of the rayvn projects found from the PATH) as valt settings, e.g. bitwarden:server (see valtSourceSettingName and defineSetting in rayvn/config), each described by its question, under a heading of what its source backs up, so that 'valt config' lists them before they are set. |
| [**listSources**](#listsources) | Set the named array to the full names of the sources in the given rayvn projects, in name order. |
| [**sourceProjectInstalled**](#sourceprojectinstalled) | Returns 0 if a rayvn project is installed, found as rayvn finds one, from its command on the PATH; else 1. |
| [**sourceProjectVersion**](#sourceprojectversion) | Outputs the version of the project a loaded source is in, from its rayvn.pkg. |
| [**sourceRequirement**](#sourcerequirement) | For a source's Requires hook. |
| [**sourceSetting**](#sourcesetting) | For a source's Settings hook: declares a setting (see Backup sources), which valt asks for once and remembers. |
| [**sourceSettingValue**](#sourcesettingvalue) | Outputs the value of one of the running source's settings (see sourceSetting). |
| [**sourceEntry**](#sourceentry) | For a source's Collect hook: adds a value to its manifest entry. valt quotes it, so a source never writes JSON by hand. |
| [**sourceSummary**](#sourcesummary) | For a source's Collect or Restore hook: sets the one line valt shows for it, e.g. "312 items, 4 attachments". |
| [**sourceProgress**](#sourceprogress) | For a source's Collect or Restore hook. |
| [**sourceEntryValue**](#sourceentryvalue) | Outputs a value from the running source's manifest entry (see sourceEntry). |
| [**sourceRestoreDir**](#sourcerestoredir) | For a source's Restore and Note hooks. |
| [**sourceKeyFile**](#sourcekeyfile) | For a source's hooks. |
| [**sourceSignerFile**](#sourcesignerfile) | For a source's Restore hook. |
| [**sourceRecipientArgs**](#sourcerecipientargs) | For a source's Collect hook. |
| [**sourceAssumeYes**](#sourceassumeyes) | For a source's hooks: returns 0 if the run was told to answer yes to its questions (valt backup --yes), else 1. |
| [**sourceName**](#sourcename) | For a source's hooks, and the library functions they call: outputs the running source's full name, PROJECT/NAME. |
| [**sourceBackupName**](#sourcebackupname) | For a source's Restore and Note hooks. |
| [**newSourceBackup**](#newsourcebackup) | Back up one or more sources (see Backups) into a new secure archive, setting a variable to its path. |
| [**restoreSourceBackup**](#restoresourcebackup) | Restore a backup (see Backups): every source in it, or those named. |
{: .list-table}

### sourceFullName()

Outputs a source's full name, PROJECT/NAME (see Backup sources), from a name as given: PROJECT/NAME, or just NAME.
A NAME is one of valt's own if valt has it, else the one source of that NAME in the rayvn projects found from the
PATH (see listRayvnProjects), or, if given, among the candidates (e.g. the sources in a backup being restored).
Fails if it is not a source name, or if a NAME matches no source, or several. Case does not matter. A source's old
name, from before it moved to valt (e.g. wardn/bitwarden), gives its name now (valt/bitwarden), with a warning.


*usage*

`sourceFullName name [candidates...]`
{: .usage-signature}

| | |
|---|---|
| `name` *(string)* | The name, in any case, e.g. 2fas, 2FAS, bitwarden or wardn/bitwarden. |
| `[candidates...]` *(string)* | The full names to look in for a NAME, instead of valt's and the installed projects'. |
{: .usage-table}

### loadSource()

Load a source (see Backup sources), checking that it has every hook. Fails if its project is not installed, if it
is unknown, or if it lacks a hook.


*args*

| | |
|---|---|
| `name` *(string)* | The source's full name, PROJECT/NAME. |
{: .args-table}

### callSourceHook()

Call one of a source's hooks (see Backup sources), with the helpers acting on that source. Returns the hook's status.


*args*

| | |
|---|---|
| `name` *(string)* | The source's full name, PROJECT/NAME. It must be loaded (see loadSource). |
| `hook` *(string)* | The hook, e.g. Open. |
| `args...` | The hook's arguments. |
{: .args-table}

### defineSourceSettings()

Declares the settings of the sources found (valt's, and those of the rayvn projects found from the PATH) as valt
settings, e.g. bitwarden:server (see valtSourceSettingName and defineSetting in rayvn/config), each described by its
question, under a heading of what its source backs up, so that 'valt config' lists them before they are set. A
source that cannot be loaded is left out.

### listSources()

Set the named array to the full names of the sources in the given rayvn projects, in name order.


*args*

| | |
|---|---|
| `namesRef` *(arrayRef)* | The array to set. |
| `projects...` | The projects, e.g. valt and another with sources. One that is not installed is left out. |
{: .args-table}

### sourceProjectInstalled()

Returns 0 if a rayvn project is installed, found as rayvn finds one, from its command on the PATH; else 1.


*args*

| | |
|---|---|
| `project` *(string)* | The project, e.g. valt. |
{: .args-table}

### sourceProjectVersion()

Outputs the version of the project a loaded source is in, from its rayvn.pkg.


*args*

| | |
|---|---|
| `name` *(string)* | The source's full name, PROJECT/NAME. |
{: .args-table}

### sourceRequirement()

For a source's Requires hook: declares a command it needs that valt does not install (see requireCommand in
rayvn/dependencies, which takes the same arguments), e.g. the Bitwarden CLI. valt checks every source's before
anything else, offering to install any that are missing.


*args*

| | |
|---|---|
| `command` *(string)* | The command, as it is found on the PATH, e.g. bw. |
| `description` *(string)* | What it is, e.g. 'the Bitwarden CLI'. |
{: .args-table}

*options*

--brew FORMULA  The Homebrew formula that installs it.
--nix PACKAGE   The nixpkgs package that installs it.
--nix-os OS     The one OS the nixpkgs package works on: linux or macos (default: both).
--url URL       Where to get it by hand.

### sourceSetting()

For a source's Settings hook: declares a setting (see Backup sources), which valt asks for once and remembers.
Settings name things, and must never be secrets. With choices, it is asked for with a menu of them, e.g.

    sourceSetting server text "Which Bitwarden server is your vault on?" \
        --choice https://vault.bitwarden.com 'Bitwarden cloud, US' \
        --choice https://vault.bitwarden.eu 'Bitwarden cloud, EU' --other 'Your own server'

Any value can still be set with 'valt config'.


*usage*

`sourceSetting key kind question [--choice VALUE DESCRIPTION]... [--other LABEL]`
{: .usage-signature}

| | |
|---|---|
| `key` *(string)* | The setting's key: letters and digits, starting with a letter, e.g. passwordItem. |
| `kind` *(string)* | 'text', or what it names for another source to look up (see Lookup), e.g. 'vault-item'. |
| `question` *(string)* | The question to ask for it. |
{: .usage-table}

*options*

--choice VALUE DESCRIPTION  A value to choose from, and what it is. Can be repeated.
--other LABEL               With choices, a last item, e.g. 'Your own server', that asks for a value of your own.

### sourceSettingValue()

Outputs the value of one of the running source's settings (see sourceSetting). Fails if it has none.


*args*

| | |
|---|---|
| `key` *(string)* | The setting's key. |
{: .args-table}

### sourceEntry()

For a source's Collect hook: adds a value to its manifest entry. valt quotes it, so a source never writes JSON by
hand. The keys valt sets itself (name, projectVersion, settings) fail.


*usage*

`sourceEntry [-n | -b | -j] KEY VALUE`
{: .usage-signature}

| | |
|---|---|
| `-n` | VALUE is a number. |
| `-b` | VALUE is a boolean: true or false. |
| `-j` | VALUE is JSON. |
| `KEY` | The key: letters and digits, starting with a letter. |
| `VALUE` | The value: a string, unless `-n`, `-b` or `-j` is given. |
{: .usage-table}

### sourceSummary()

For a source's Collect or Restore hook: sets the one line valt shows for it, e.g. "312 items, 4 attachments".


*args*

| | |
|---|---|
| `text` *(string)* | The summary. |
{: .args-table}

### sourceProgress()

For a source's Collect or Restore hook: shows how far it has got after its spinner's label, replacing the last
progress shown, e.g. "Restoring Bitwarden vault: uploading attachments 12 of 40". Shown only while it runs, and only
in a terminal; it is not held back, so it never appears below the summary. Keep it short enough for one line.


*args*

| | |
|---|---|
| `text` *(string)* | How far it has got; empty to show the label alone. |
{: .args-table}

### sourceEntryValue()

Outputs a value from the running source's manifest entry (see sourceEntry): a number or boolean as text, JSON as
compact JSON. Fails if it has none.


*args*

| | |
|---|---|
| `key` *(string)* | The key. |
{: .args-table}

### sourceRestoreDir()

For a source's Restore and Note hooks: outputs the directory its restored files go in, making it if needed:
SOURCE (PROJECT/NAME) in the restore's directory (valt restore's -o DIR, else ARCHIVE-restored next to the archive).

### sourceKeyFile()

For a source's hooks: outputs the private key file the backup or restore uses, to sign with, verify with, or (with
its .pub) encrypt to. In a backup, its passphrase is asked for after every source's Open, so only Collect and later
may sign or decrypt with it; in a restore, before anything else.

### sourceSignerFile()

For a source's Restore hook: outputs the key file, public or private, to verify the backup's signatures with: the
public key of whoever made the backup, if given (valt restore --from), else the private key (see sourceKeyFile).

### sourceRecipientArgs()

For a source's Collect hook: sets the named array to the encrypt function's options for the backup's recipients
(see valt/encrypt), for data that a source encrypts itself. Returns 1 if the only one is the key it is made with.


*args*

| | |
|---|---|
| `argsRef` *(arrayRef)* | Name of the array to set. |
{: .args-table}

### sourceAssumeYes()

For a source's hooks: returns 0 if the run was told to answer yes to its questions (valt backup --yes), else 1.

### sourceName()

For a source's hooks, and the library functions they call: outputs the running source's full name, PROJECT/NAME.

### sourceBackupName()

For a source's Restore and Note hooks: outputs the file name of the backup being restored, e.g. for a note saying
where something came from.

### newSourceBackup()

Back up one or more sources (see Backups) into a new secure archive, setting a variable to its path. What it and
the sources show goes to the terminal, so call it directly, not in a command substitution.


*usage*

`newSourceBackup -b VAR -i KEY (-r RECIPIENT | -R PATH)... [-o DIR] [-n NAME] [-z ZONE] [-f] [-y] SOURCE...`
{: .usage-signature}

| | |
|---|---|
| `-b, --backup VAR` *(stringRef)* | The variable to set to the new backup's path. |
| `-i, --identity KEY` *(file)* | Your valt private key file, to sign with. |
| `-r, --recipient RECIPIENT` | Encrypt to RECIPIENT. Can be repeated. |
| `-R, --recipient-file PATH` | Encrypt to the recipients in PATH, e.g. a valt .pub file. Can be repeated. |
| `-o, --output-dir DIR` *(dir)* | Where to write the archive (default: the current directory). |
| `-n, --name NAME` | The archive's name, before its time stamp (default: backup). |
| `-z, --zone ZONE` | The time zone for the time stamp (default: local). |
| `-f, --force` | Overwrite an existing archive. |
| `-y, --yes` | Answer yes to the sources' questions (see sourceAssumeYes). |
| `SOURCE...` | The sources: PROJECT/NAME, or just NAME (see sourceFullName). |
{: .usage-table}

### restoreSourceBackup()

Restore a backup (see Backups): every source in it, or those named. A source that has moved to valt since the backup
was made (e.g. wardn/bitwarden, now valt/bitwarden) is restored by valt's. The commands the sources need are
checked first, offering to install any that are missing (see the Requires hook).


*usage*

`restoreSourceBackup ARCHIVE -i KEY [--from PUBLIC_KEY] [-o DIR] [SOURCE...]`
{: .usage-signature}

| | |
|---|---|
| `ARCHIVE` *(file)* | The backup. |
| `-i, --identity KEY` *(file)* | The private key that opens it. |
| `--from PUBLIC_KEY` *(file)* | The public key (.pub) of whoever made it, if not you, to verify its signatures with. |
| `-o, --output-dir DIR` *(dir)* | Where restored files go, in a directory per source (default: ARCHIVE-restored, next to the archive, or ARCHIVE-restored-2 (-3, ...) if that exists). |
| `SOURCE...` | The sources to restore, PROJECT/NAME or just NAME (default: all of them). |
{: .usage-table}

## Backup sources

A backup (`valt backup`) holds everything needed to recover, from one or more sources, in one signed, encrypted
archive. A source knows only how to get its own data and how to put it back; valt runs the backup and the restore,
asking every question early, so that nothing waits on you halfway through.

A source is named with its project, as a library is in `require`: `PROJECT/NAME` (e.g. `valt/bitwarden`) is the
library `PROJECT/source-NAME`, found as rayvn finds any project, from its command on the PATH. valt's own sources
need no project: `2fas` is `valt/2fas`. A source that moved to valt keeps working under its old name, e.g.
`wardn/bitwarden`, in the backupSources setting and in the backups made with it. NAME is lowercase letters and digits.
The set of sources is not fixed: make one with `rayvn new backup-source NAME`, in a rayvn project that depends on
valt (in its flake.nix), or in valt itself, to propose it by pull request (see Adding Sources in the README).

A source is a set of bash functions, loaded into valt, named `sourceNameHook`, where Name is NAME in whatever case
reads best (e.g. `source2FASOpen`): valt matches it to NAME ignoring case. Every hook is required: one with nothing to
do says so (`:`, or `return 1` for Lookup), and one that does what valt already knows how to do calls a library
function (see Snapshot sources in valt/snapshot).

    Requires            Declares the commands it needs that valt does not install, with sourceRequirement (e.g. the
                        Bitwarden CLI), or does nothing (`:`). valt checks them all before anything else, offering
                        to install any that are missing (see requireCommand in rayvn/dependencies).
    Describe            Outputs one line: what it backs up, e.g. 'Bitwarden vault'.
    Settings            Declares its settings with sourceSetting. valt asks for any it does not know yet, before
                        anything else, and saves them in valt.conf, as NAME:KEY, e.g. bitwarden:server (see 'valt config').
                        They must never be secrets.
    Open MODE [PART]    MODE is backup or restore; PART is its part of the backup, on restore. Logs in, checks and
                        asks; fails to stop the run before anything is written or changed. In a backup, it
                        runs before the key's passphrase is asked for, so it must not sign or decrypt.
    Size                Outputs the megabytes of secure (RAM backed) temp storage its Collect needs.
    Collect DIR         Writes its data into DIR, and records its manifest entry with sourceEntry and a one-line
                        summary with sourceSummary. Never asks (Open does): see below.
    Restore PART        Puts its data back from PART: into a service, or files into sourceRestoreDir. Reads its
                        manifest entry with sourceEntryValue. Never asks (Open does): see below.
    Note PART           Outputs what is left to do by hand, shown once everything is restored (or nothing).
    Lookup KIND VALUE   Outputs where something another source's setting names is, e.g. which folder vault item
                        VALUE is in (a setting of kind vault-item); or returns 1 if it does not know.
    Close MODE [exiting]  Logs out and cleans up. Must be safe to call after a failed or partial Open. With 'exiting',
                        valt is exiting early (e.g. after a ctrl-c, or a failure), and it must not use a spinner.

Hooks tell valt things only with these helpers, never with output for valt to parse: sourceRequirement,
sourceSetting, sourceSettingValue, sourceEntry, sourceSummary, sourceProgress, sourceEntryValue, sourceRestoreDir,
sourceKeyFile, sourceRecipientArgs, sourceSignerFile and sourceAssumeYes. Everything else a hook outputs is shown.

Collect and Restore run with a spinner after "Collecting" or "Restoring" and what the source backs up, with what they
output (warnings too) held back; then the line becomes the source's summary and a check mark (or a cross if it
failed), with what they output shown below it as bullets. So they must never ask a question (one would fail, rather
than wait unseen), nor show a spinner or move the cursor: they output plain lines only, and show how far they have
got with sourceProgress, which updates the spinner's line. Every question belongs in Settings or Open, which may use
spinners.

Sources run inside valt while it holds your key's passphrase, so only install projects you trust.

## Backups

A backup runs in phases, so that every question is asked early and a failure leaves nothing half done:

1. Each source declares the commands it needs, and valt checks them, offering to install any that are missing; then
   each declares its settings.
2. **open**, for every source in turn, under a header of its own: valt asks for any of its settings it does not know
   yet, then opens it: logins, checks and questions. Nothing is written yet, and the key is not used.
3. The key's passphrase is asked for, once, now that every source can be backed up.
4. **collect**, for every source: each writes its data into its own directory in secure (RAM backed) temp storage,
   sized from the sources' Size, and records its manifest entry. If one fails, the backup fails.
5. valt writes the manifest and creates one secure archive (see Secure Archives in valt/archive) of them.
6. **close**, for every source opened, always, also after a failure.

In the archive, each source's data is under `sources/PROJECT/NAME/`. The manifest says that it is a valt backup, to
be restored with `valt restore` (so `valt decrypt` offers that), and lists each source:

    {
      "kind": "valt backup", "tool": "valt", "version": "0.4.0", "backupVersion": "1.0",
      "restore": {"args": ["restore", "{archive}", "-i", "{identity}"], ...},
      "sources": [
        {"name": "valt/2fas", "projectVersion": "0.4.0", "file": "2fas-2026-11-19_13.07.16_PST.2fas.age", ...,
         "settings": {"passwordItem": {"kind": "vault-item", "value": "2FAS export password"}}}
      ]
    }

A restore verifies and decrypts the archive into secure temp storage first, since a source's open may need its part;
then opens, restores and closes each source (every one in the backup, or those named), shows each one's note, and
looks up what their settings name in the restored sources (e.g. which folder of a restored vault holds an export's
password). A source whose project is not installed fails the restore before anything is restored.

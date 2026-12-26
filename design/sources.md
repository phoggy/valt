# Sources: backup and restore in valt

Status: agreed 2026-11-27; step 4 (valt) written, see Staging. Replaces the unreleased include types (`valt/include`, `valt include ...`), and makes
wardn a source.

Update 2026-12-10: wardn's `bitwarden` source has since moved into valt, as `valt/bitwarden`, and wardn is retired.
`wardn/bitwarden` still names it, in `VALT_BACKUP_SOURCES` and in backups made with wardn. Sources also gained a
Requires hook, declaring the commands they need that valt does not install (such as the Bitwarden CLI), which valt
offers to install. Below, wardn is as it was when this was written.

## Why

A backup made for recovery should hold everything needed to recover, in one signed archive, with every prompt (key
passphrase, logins, questions) asked early and together, so that a distraction cannot cause a timeout halfway through.
Today wardn does this by hand for one source, a Bitwarden vault, and include types bolt a second kind of data (an
authenticator export) onto it. A source is the general form of both: valt runs the backup and restore, and each source
knows only how to get its own data and put it back.

## Commands

    valt backup [SOURCE...] [-i KEY] [-r RECIPIENT | -R FILE]... [-o DIR] [-n NAME] [-z ZONE]
    valt restore ARCHIVE [SOURCE...] [-i KEY] [-o DIR]
    valt sources [PROJECT...]

- A SOURCE is named with its project, as a library is in `require`: `PROJECT/NAME`, e.g. `wardn/bitwarden`, is the
  library `wardn/source-bitwarden`. Just NAME will do when it is valt's own (`2fas` is `valt/2fas`), or else the
  only source of that NAME in the installed projects (`bitwarden` is `wardn/bitwarden`); on restore, the only one in
  the backup.
- `valt backup` needs at least one source: those named, or else those in the `backupSources` setting (see `valt
  config`; `VALT_BACKUP_SOURCES` overrides it), e.g. `bitwarden 2fas`. With neither, it asks once and saves the answer,
  or without a terminal fails and says how to name them. Naming sources replaces the list rather than adding to it.
- `valt restore` restores every source in the archive, or only those named. A source whose project is not installed
  fails before anything is restored, saying which project to install.
- `valt sources` shows the sources of the projects named, or else of every rayvn project found from the PATH
  (see Finding sources), with what each backs up (its Describe).
- A new source is made with `rayvn new backup-source NAME`, in a rayvn project (see Making a source).
- `valt decrypt` recognizes a sources archive and offers `valt restore`, as it offers wardn today.

The options common to all sources (key, recipients, output dir, name, time zone) are valt's. A source's own options,
e.g. Bitwarden's server URL, are its settings (see Settings). To change one for a single run, a wrapper maps its own
options to them (e.g. `wardn -u URL`); a general option such as `--set NAME.KEY=VALUE` waits until a second source
needs it.

`valt restore` writes to `-o DIR` if given, else next to the archive: `ARCHIVE-restored/SOURCE/` (as wardn saves
included files today, `BACKUP-included/`). A source that restores into a service, e.g. a Bitwarden vault, ignores it.

## Phases

Backup:

1. **open**, for every source: logins, unlocking, checks, questions. Nothing is written yet, so a failure here leaves
   nothing behind.
2. valt asks for the key passphrase, once, now that every source can be backed up.
3. **collect**, for every source: each writes its data into its own directory in secure (RAM backed) temp storage,
   sized from the sources' estimates, and outputs a JSON summary for the manifest. If any source's collect fails, the
   backup fails: a recovery backup silently missing a source is worse than none.
4. valt writes the manifest and creates one signed, encrypted archive.
5. **close**, for every source opened, always, including after a failure: logout and cleanup.

Restore:

1. valt asks for the key passphrase, verifies both signatures and decrypts the archive into secure temp storage. This
   comes first, because a source's open may need its part, e.g. which Bitwarden server the backup came from.
2. **open**, for every source being restored, with its part: logins and checks, e.g. that the target vault is empty.
   Nothing is changed yet.
3. **restore**, for every source: e.g. import the vault, or save the 2FAS export.
4. **close**, for every source opened, always.
5. valt shows each source's note, then checks the references between sources (see Lookups).

## Interface

A source is a set of bash functions, loaded into valt (in process), named `sourceNameHook`. Name is the source's
NAME in whatever case reads best, e.g. `source2FASOpen` and `sourceBitwardenOpen`: valt matches it to NAME ignoring
case, and fails if two functions match. NAME itself, as typed in `valt backup 2fas`, is lower case.

Every hook is required: valt has no hidden defaults, and fails, naming the hook, for a source that lacks one. So the
source's file shows all it does. Where a source does what valt already knows how to do, its hook is one call to a
library function (see Snapshot sources); a hook with nothing to do says so (`:`, or `return 1` for Lookup).

| Hook | Called | Does |
|---|---|---|
| `Describe` | any time | One line: what it backs up, e.g. "Bitwarden vault". |
| `Settings` | before open | Declares its settings, with `sourceSetting` (see Helpers). None: `:`. |
| `Open MODE [PART]` | open | MODE is `backup` or `restore`; PART is its part's directory on restore. Prompts, logs in, checks. Fails to stop the run before anything is written or changed. |
| `Size` | after open, backup | Megabytes of secure temp storage its collect needs. |
| `Collect DIR` | collect | Writes its data into DIR, and records its manifest entry and a summary with `sourceEntry` and `sourceSummary`. |
| `Restore PART` | restore | Puts its data back from PART, reading its manifest entry with `sourceEntryValue`. |
| `Note PART` | after restore | What to do by hand to finish, shown once everything is restored. None: `:`. |
| `Lookup KIND VALUE` | after restore | Answers another source's reference (see Lookups), e.g. where vault item VALUE is. None: `return 1`. |
| `Close MODE [exiting]` | close | Logout, cleanup. Must be safe to call after a failed or partial open. With `exiting`, valt is exiting early, and it must not use a spinner. |

No hook outputs anything for valt to parse: what a hook tells valt, it tells with a helper, so its output (progress,
the tools it runs, a stray `echo`) goes to the user and can never corrupt the manifest. The exceptions are the hooks
whose output is the point: `Describe`, `Size`, `Note`, `Lookup`, and `Find` (see Snapshot sources).

### Helpers

Each acts on the source whose hook is running; valt keeps track of which.

| Helper | In | Does |
|---|---|---|
| `sourceSetting KEY KIND QUESTION` | `Settings` | Declares a setting. KIND is e.g. `text` or `vault-item` (see Lookups). valt asks QUESTION the first time, and saves the answer in valt.conf, as `NAME:KEY`, or `PROJECT/NAME:KEY` for another project's source, e.g. `bitwarden:server` (see `valt config`). |
| `sourceSettingValue KEY` | any hook after `Settings` | Outputs a setting's value. |
| `sourceEntry [-n \| -b \| -j] KEY VALUE` | `Collect` | Adds KEY to its manifest entry: a string, or with `-n` a number, `-b` a boolean (`true` or `false`), `-j` JSON. Each is checked, and valt quotes them (`jq --arg`), so a source never writes JSON by hand. Keys that valt sets (`name`, `projectVersion`, `settings`) fail. |
| `sourceSummary TEXT` | `Collect` | One line to show for it, e.g. "312 items, 4 attachments". |
| `sourceEntryValue KEY` | `Restore`, `Note`, `Lookup` | Outputs a value from its manifest entry (a number or boolean as text, JSON as compact JSON), or fails if there is none. |

Types are always explicit, never guessed from the value (`007` is a string unless given with `-n`). The snapshot
functions use the same helpers, e.g. `snapshotCollect` records the export's file name and when it was made.

For example:

```bash
sourceBitwardenSettings() {
    sourceSetting server text "Which Bitwarden server? (default: https://vault.bitwarden.com)"
}

sourceBitwardenCollect() {
    local dir="$1"
    ...export into ${dir}...
    sourceEntry -n items "${itemCount}"
    sourceEntry -n attachments "${attachmentCount}"
    sourceEntry server "${ sourceSettingValue server; }"
    sourceSummary "${itemCount} items, ${attachmentCount} attachments"
}
```

Sources also get valt's other helpers: secure temp storage, the key (encrypt to it, sign with it, verify), and the
prompts.

## Making a source

A source is code, so it lives in a rayvn project, as a library: `lib/source-NAME.sh`, with its tests, doc comments,
`rayvn lint`, git history and releases. A source of your own goes in a project of your own (`rayvn new project`).

`rayvn new backup-source NAME` makes one, as `rayvn new library` does, without rayvn knowing about sources: `rayvn new`
also looks for templates in the `etc/templates/` of the rayvn projects the current project depends on (the `valtPkg` and
similar in its `flake.nix`, which `rayvn/dependencies` already reads), so valt's `etc/templates/backup-source-template.sh`
adds the `backup-source` kind, named from the template file, to any project that uses valt. No list of installed
projects is needed. (Not just `source`: in rayvn, that is a valt term out of context, and bash's own command.) A kind
that two of those projects offer, or that is one of rayvn's own (project, library, script, test), fails, naming the
projects.

It writes `lib/source-NAME.sh` in the current project with every hook, each calling the snapshot functions, since a new
source is most often an app's export: fill in `Describe`, `Find` and `Note`, and replace any call to do that step
differently. A test template (`etc/templates/backup-source-test-template.sh`) gives it a test too. The template is also the
interface's documentation.

## Archive layout

    sources/
        wardn/bitwarden/    the wardn/bitwarden source's part
            vault.json
            attachments/...
        valt/2fas/
            2fas-2026-11-19_13.07.16_PST.2fas.age
            2fas-2026-11-19_13.07.16_PST.2fas.age.minisig
    manifest.json

The manifest lists each source: its name (`PROJECT/NAME`), its project's version, its settings, and what its collect
recorded with `sourceEntry`:

    {
      "kind": "valt backup", "tool": "valt", "version": "0.4.0", "archiveVersion": "2.0",
      "sources": [
        {"name": "wardn/bitwarden", "projectVersion": "0.3.0", "items": 312, "attachments": 4,
         "server": "https://vault.bitwarden.com"},
        {"name": "valt/2fas", "projectVersion": "0.4.0",
         "settings": {"passwordItem": {"kind": "vault-item", "value": "2FAS export password"}}}
      ]
    }

The name always includes the project, so that a restore on another computer can say what to install (as the
manifest's `restore` does for wardn today).

## Snapshot sources

valt has no kinds of source, only hooks; but most sources are one of two shapes:

- **Live**: the data can be read whenever a backup runs, e.g. a Bitwarden vault. It writes its own hooks: collect
  exports the data.
- **Snapshot**: the data only exists when you make an export by hand, e.g. 2FAS. Its hooks call valt's snapshot
  functions, which keep the newest export encrypted to your key, signed, in a store between backups
  (`~/valt-sources/PROJECT/NAME/`, where you can see it: it holds only encrypted, signed files), and collect copies it from
  there. `snapshotOpen` calls back the source's one extra hook, `Find`, which outputs the newest export's path (or
  nothing), so it can use any logic, e.g. checking the file's contents. It asks whether to take a new export, and
  fails, saying how to make one, if there is none to back up; collect then encrypts, signs and verifies a taken one
  into the store (after the passphrase), and deletes the export and all but the last 3 copies. It warns about a
  stored export older than 90 days. On restore it is saved still encrypted to the key, with its signature
  checked, and the note says how to open it with `valt decrypt`.

For example, the 2FAS source:

```bash
source2FASDescribe() { echo "2FAS authenticator tokens"; }
source2FASSettings() { sourceSetting passwordItem vault-item "Which vault item holds the export password?"; }
source2FASFind()     { newestFile "${ downloadsDir; }"/'*.2fas'; } # where new exports appear
source2FASOpen()     { snapshotOpen 2fas "$@"; }              # calls source2FASFind, asks, stores
source2FASSize()     { snapshotSize 2fas; }
source2FASCollect()  { snapshotCollect 2fas "$@"; }
source2FASRestore()  { snapshotRestore 2fas "$@"; }
source2FASNote()     { echo "To restore the tokens to a phone: ..."; }
source2FASLookup()   { return 1; }
source2FASClose()    { snapshotClose 2fas "$@"; }
```

A later **files** source would back up a fixed set of files or directories, e.g. SSH keys; it would also cover
`--include` for a backup.

## Lookups

A setting of kind `vault-item` (the 2FAS export password's item) names something another source restores. After the
restore, valt asks each restored source's `Lookup` about it, and shows the answer with the note, e.g.
"✔ 2FAS export password is in the restored vault, in the folder Recovery", or that no source found it. This is wardn's
check today, made general. A lookup never shows a secret, only where to find it.

## Sources in this plan

| Source | Provider | Kind | Notes |
|---|---|---|---|
| `bitwarden` | wardn (`lib/source-bitwarden.sh`) | live | Today's wardn backup and restore, split into the hooks; Lookup `vault-item`. |
| `2fas` | valt (`lib/source-2fas.sh`) | snapshot | From the dropped 2fas include type (see the patch), with the snapshot functions. |
| `files` | valt | files | Later. |

## Finding sources

- Source `PROJECT/NAME` is `lib/source-NAME.sh` in rayvn project PROJECT, loaded with `require 'PROJECT/source-NAME'`,
  and nowhere else. rayvn.up already finds a project by name, from its executable on PATH, so neither rayvn nor valt
  keeps a list of installed projects. The Homebrew formula and Nix flake install `lib/*.sh`, so no packaging changes
  are needed.
- To list sources without being told the projects, rayvn's `listRayvnProjects` (rayvn/core) finds every rayvn project
  from the PATH, without resolving each executable: for each PATH directory DIR, a checkout has `DIR/../rayvn.pkg`,
  and an installed project `DIR/../share/NAME/rayvn.pkg` (Homebrew links each formula's `share` into its prefix, as a
  Nix profile does). The first found of a name wins, as the PATH would find its command. The Claude guide's project
  table uses it too, for checkouts only (`-c`).
- A project that has only sources still needs an executable named after it on PATH, as every rayvn project does, e.g.
  one that runs its sources' checks.
- Two projects can each have a source of the same NAME. But their hook functions would have the same names, so
  using both in one run fails (rayvn's functions are readonly), naming both.
- Settings: in `~/.config/valt/valt.conf`, in the `sources` array, as `NAME:KEY` for valt's sources, else `PROJECT/NAME:KEY` (valt 0.6 kept them in `sources.json`, moved
  there when first needed). Never secrets.

Sources are bash code run inside valt, while it holds the key's passphrase, so only install projects you trust. The
docs should say so.

## wardn

- `wardn backup` becomes `valt backup wardn/bitwarden` plus the sources in `VALT_BACKUP_SOURCES`, mapping its options (`-u`,
  `--login`, `-p`, `-b`) to valt's options and the Bitwarden source's settings.
- `wardn restore` becomes `valt restore`.
- Existing backups keep restoring: valt restore recognizes a `wardn vault backup` manifest (vault.json at the top,
  `included/`) and hands it to the Bitwarden source with the old layout; wardn keeps restoring legacy age tar backups.
- Whether the `wardn` command stays for good, or later goes away in favor of `valt backup`, can wait.

## What replaces what

- `valt/include`, `valt include list|new|collect`, include types → `valt/source`, `valt/backup`, `valt source
  list`, `rayvn new backup-source`, sources.
- `FILE.include.json` → the manifest's source entry.
- `VALT_INCLUDE_PATH`, `VALT_INCLUDE_MAX_AGE_DAYS`, `~/valt-includes`, `--include-default` → the snapshot source's store,
  `~/valt-sources/PROJECT/NAME/` (and an age warning per snapshot source).
- `valt archive create --include` (released in valt 0.3.6) is removed, as sources do its job; `valt decrypt` and
  `wardn restore` still show the `included/` files of archives made with it.

None of the include work has been released, so nothing needs a migration, except the files already in your own
include directory (move the newest into the 2fas store). The uncommitted include work was dropped when this design was
agreed; a patch of it is kept for reference outside the repo.

## Staging

1. ~~Release the fixes found along the way: rayvn's `request` overwriting a caller's `key`.~~ Done: rayvn 0.5.6.
2. ~~Agree this design.~~ Done 2026-11-27.
3. rayvn: `rayvn new` finds templates in the `etc/templates/` of the projects the current project depends on (see Making a
   source), and suggested values in `rayvn/args` so that `rayvn new TYPE` still completes. Done 2026-11-27; released
   with valt and wardn (step 7), not before.
4. `valt/source` and `valt/backup`, `valt backup`, `valt restore` and `valt sources`, the source templates, and the
   `2fas` source. Tests use a test source. Written 2026-11-27; see Implementation notes.
5. The Bitwarden source in wardn, `wardn backup` and `wardn restore` as wrappers, and restoring existing backups. Written
   2026-11-27, tested offline with a stand-in bw; see Implementation notes.
   Test with the dev account in `~/dev/profiles/wardn.profile`.
6. Docs: valt and wardn READMEs, sites, and help.
7. Release rayvn, then valt, then wardn.

## Decisions

Made 2026-11-27, and described above:

1. **Which sources**: at least one is required, named or from `VALT_BACKUP_SOURCES` (see Commands).
2. **Changing a setting for one run**: left to the wrappers' options, e.g. `wardn -u`; no general option yet.
3. **The snapshot store**: `~/valt-sources/PROJECT/NAME/`, where you would look, not in valt's data directory.
4. **Restore destination**: `-o DIR`, else `ARCHIVE-restored/SOURCE/` next to the archive.
5. **Partial failure**: any source's collect failing fails the backup; close still runs for every source opened.
6. **In process**: sources are bash functions loaded into valt, not separate programs.
7. **Every hook required**: no hidden defaults; a snapshot source's hooks each call a snapshot function, and
   `snapshotOpen` calls the source's `Find`.
8. **Sources are code in rayvn projects**: made with `rayvn new backup-source NAME` from valt's template; no
   `valt source new`, and no sources in `~/.config/valt`.
9. **Hooks tell valt things through helpers**, not output to parse: `sourceSetting`, `sourceEntry` (explicit types),
   `sourceSummary`, and `sourceSettingValue` and `sourceEntryValue` to read them back.
10. **Sources are named with their project**, `PROJECT/NAME` (valt's own without it), as libraries are in `require`:
    valt finds them as rayvn.up finds any project, so there is no list of installed projects; `rayvn new` finds
    templates through the current project's dependencies.

## Implementation notes

Where step 4's code differs from, or adds to, the design above:

- **One library**: `valt/backup` is part of `valt/source`, since the phases and the hook helpers share their state.
  `newSourceBackup -b VAR ...` sets VAR to the backup's path (rather than outputting it), so that what it and the
  sources show reaches the terminal; `restoreSourceBackup` restores.
- **Snapshot functions take no name**: `snapshotOpen "$@"`, not `snapshotOpen 2fas "$@"`: they act on the running
  source, as the helpers do. They are in `valt/snapshot`.
- **Find's output**: a line per export found, its path; or, when its name holds a better time than its file's (as
  2FAS's does), that time in epoch seconds, a tab, then its path. The exports found are deleted once the newest
  is stored, if you agreed to that; with `--yes`, only those identical to it. The time of the stored copy is the one in
  its name: its file's time is lost when the store is copied.
- **More helpers**: `sourceRestoreDir` (a source's directory for restored files, `DIR/PROJECT/NAME`), `sourceKeyFile`,
  `sourceSignerFile` (whose public key to verify a restored file with), `sourceRecipientArgs` (the backup's recipients, for data that a source encrypts itself),
  `sourceAssumeYes` (`valt backup --yes`, which takes new exports without asking), `sourceName`,
  `sourceProjectInstalled`, `snapshotRestoredFile`, `snapshotKeyHint` and
  `snapshotOpenCommand` (for a note) and `compactTimeEpoch` (for Find).
- **Manifest**: `backupVersion: "1.0"` (the archive's own `archiveVersion` is still the secure archive format's), with
  `restore` naming `valt restore` (so `valt decrypt` offers it, as for wardn) and `extract: "discouraged"`.
- **Bitwarden's server** is not a setting (that would ask everyone for it): it is `https://vault.bitwarden.com`, or
  `WARDN_SERVER_URL` (which `wardn -u` sets); a restore uses the server the backup records, unless that is set.
- **Old wardn backups** (`wardn vault backup` manifests and legacy age tar files) are restored by `wardn restore` as
  before, not by `valt restore`, which says it is not a valt backup; `valt decrypt` still offers wardn for them, as
  their manifests say. `wardn restore` tells them apart by the manifest's kind.
- **Lookup after Close**: the vault is logged out before the lookups, so the Bitwarden source remembers each restored
  item's folder by name during Restore, and answers from that (names only, never a secret).
- **wardn's code**: the Bitwarden CLI code moved from `bin/wardn` to `wardn/vault`, which the `wardn/bitwarden` source
  (`lib/source-bitwarden.sh`) calls. `--include`, `--no-include`, `WARDN_INCLUDE_PATH` and
  `WARDN_INCLUDE_MAX_AGE_DAYS` say they are no longer used, and point to `VALT_BACKUP_SOURCES`.
- **Review fixes (step 5)**: without RAM backed storage, a backup or restore asks before putting unencrypted data on
  disk (as wardn always did), and stops unless told to; a restore goes into `ARCHIVE-restored`, or `-restored-2` (and
  so on) if that exists, so a backup can be restored again; `sourceBackupName` gives a restore's hooks the backup's
  file name (for the vault's restore note); the Bitwarden source checks the CLI's version (with its 14 day soak) in
  its Open, so `valt backup wardn/bitwarden` does too.
- **`valt sources`** shows every rayvn project's sources by default, found with `listRayvnProjects` (see Finding
  sources), rather than only valt's and those of the projects in `VALT_BACKUP_SOURCES`, so that a source can be found
  without knowing its project. This adds a rayvn function, released with the rest in step 7.
- **`valt sources`**, not `valt source list`: list was its only subcommand.
- **The passphrase after open**: a backup asks for the key's passphrase once every source has opened, not first, so
  that a source that cannot be backed up (e.g. no 2FAS export yet) fails before it is asked for. A snapshot source's
  open now only finds and asks about a new export; its collect stores it, since that signs. `snapshotOpen -h HOW`
  takes the source's text on how to make an export, shown when there is none or the stored one is old; the 2fas
  source's names the app's menus, the password item and the downloads directory. A restore still asks first, as it
  must decrypt the archive to see what is in it.
- **The downloads directory**: snapshot sources look in rayvn's `downloadsDir` rather than `~/Downloads`: on Linux
  that is `XDG_DOWNLOAD_DIR` (from the environment, or read from `~/.config/user-dirs.dirs`, whose folder names
  desktops translate), else `~/Downloads`. `snapshotTransferHint` suggests AirDrop on macOS and a USB cable or KDE
  Connect elsewhere, for how-to text and notes. `valt key-info --downloads` defaults to it too.
- **`archive create --include` removed**: it was made so that a wardn backup could carry a 2FAS export, which sources
  now do. Removed: `--include` and `--include-max-age` (in `newSecureArchive` and wardn's `newVaultBackup` too), the
  checks that an included file is signed by and opens with the archive's key, and the manifest's `included` list and
  the README's Included section. Kept: `showIncludedFiles`, so that `valt decrypt` and `wardn restore` still show the
  included files of older archives and backups (which extract as ordinary files under `included/`). It can go once
  those are no longer needed.
- **Older exports**: an export found that is no newer than the stored copy is offered for deletion, rather than only
  warned about and left in Downloads, and deleted in collect, which has the key, once the stored copy's signature is
  verified and it decrypts. With `--yes`, nothing is asked, so it is deleted only if it is identical to the stored
  copy; else it is left, saying so: a time read wrongly must never lose the only copy of an export. A new export taken
  is deleted only once it is stored, in collect.
- **The last 3 copies are kept** in the store, rather than only the newest: with `--yes`, an export made earlier in
  another time zone can replace the stored one, since its name reads later. Only the newest is backed up.
- **A header per source**: a backup asks for each source's unknown settings and opens it in turn, under a header of
  its own (its Describe, and its name), so that all its questions and prompts are together; then "Backing Up" heads
  the collect output, with each source's ✔ summary. A restore opens each under its header too, then "Restoring" heads
  the restores, and "To Finish the Restore" the notes, as before.
- **A spinner for collect and restore**: valt runs each Collect and Restore hook with a spinner ("Collecting
  Bitwarden vault"), holding back what it outputs (stdout, stderr, and the terminal, where warnings and errors go);
  then the line becomes the summary with a check mark at the end (a cross on failure), as elsewhere in rayvn, and what
  the hook output is shown below it. If the hook ends the run (fail), an exit handler (run before the sources
  are closed) puts the output back and shows it, with the error. So Collect and Restore must never ask: every question
  is in Settings or Open, which the passphrase change already made true.
- **Progress during collect and restore**: holding the output hid how far a long hook had got (a Bitwarden restore
  uploads attachments for minutes). A hook calls `sourceProgress TEXT` to show it after the spinner's label
  ("Restoring Bitwarden vault: uploading attachments 12 of 40"). It calls rayvn's `updateSpinner`, whose process
  redraws the label in place (stopping and starting the spinner instead flashed the cursor at each step, since the
  spinner shows it when the last one stops), so the held output is not touched; it does nothing when not interactive. wardn's `exportVault` and `restoreVault` take
  `-p FUNCTION` (instead of `-q`), calling it with each step and count where they would otherwise show a spinner or
  progress line; the bitwarden source passes `sourceProgress`. Output stays held, so the summary line and what is
  shown below it are unchanged.
- **Layout of held output**: the summary line is flush, and what the hook output follows it after a blank line, each
  line as a bullet ("  • Uploaded 40 attachments"); a blank line separates sources. In `-p` mode wardn's step lines
  drop their ". ✔", so the summary is the only line with a check mark.
- **No silent pauses**: after the passphrase, a backup runs the sources' Size hooks (Bitwarden's lists the vault,
  starting bw) and makes a RAM disk (1–2s on macOS), and a restore makes one and decrypts the backup; each showed
  nothing for seconds. A spinner ("Preparing secure storage", "Opening the backup") now covers them, erased when done,
  and stopped first if valt has to ask about storage on disk.

#!/usr/bin/env bash

# Backup sources and backups: what valt knows about each kind of data a backup holds, the helpers their hooks use,
# and making and restoring backups of them.
# Use via: require 'valt/source'
#@audience For writing backup sources: the hooks a source defines, and the functions they call.

#@notes
# ## Backup sources
#
# A backup (`valt backup`) holds everything needed to recover, from one or more sources, in one signed, encrypted
# archive. A source knows only how to get its own data and how to put it back; valt runs the backup and the restore,
# asking every question early, so that nothing waits on you halfway through.
#
# A source is named with its project, as a library is in `require`: `PROJECT/NAME` (e.g. `valt/bitwarden`) is the
# library `PROJECT/source-NAME`, found as rayvn finds any project, from its command on the PATH. valt's own sources
# need no project: `2fas` is `valt/2fas`. A source that moved to valt keeps working under its old name, e.g.
# `wardn/bitwarden`, in the backupSources setting and in the backups made with it. NAME is lowercase letters and digits.
# The set of sources is not fixed: make one with `rayvn new backup-source NAME`, in a rayvn project that depends on
# valt (in its flake.nix), or in valt itself, to propose it by pull request (see Adding Sources in the README).
#
# A source is a set of bash functions, loaded into valt, named `sourceNameHook`, where Name is NAME in whatever case
# reads best (e.g. `source2FASOpen`): valt matches it to NAME ignoring case. Every hook is required: one with nothing to
# do says so (`:`, or `return 1` for Lookup), and one that does what valt already knows how to do calls a library
# function (see Snapshot sources in valt/snapshot).
#
#     Requires            Declares the commands it needs that valt does not install, with sourceRequirement (e.g. the
#                         Bitwarden CLI), or does nothing (`:`). valt checks them all before anything else, offering
#                         to install any that are missing (see requireCommand in rayvn/dependencies).
#     Describe            Outputs one line: what it backs up, e.g. 'Bitwarden vault'.
#     Settings            Declares its settings with sourceSetting. valt asks for any it does not know yet, before
#                         anything else, and saves them in valt.conf, as NAME:KEY, e.g. bitwarden:server (see 'valt config').
#                         They must never be secrets.
#     Open MODE [PART]    MODE is backup or restore; PART is its part of the backup, on restore. Logs in, checks and
#                         asks; fails to stop the run before anything is written or changed. In a backup, it
#                         runs before the key's passphrase is asked for, so it must not sign or decrypt.
#     Size                Outputs the megabytes of secure (RAM backed) temp storage its Collect needs.
#     Collect DIR         Writes its data into DIR, and records its manifest entry with sourceEntry and a one-line
#                         summary with sourceSummary. Never asks (Open does): see below.
#     Restore PART        Puts its data back from PART: into a service, or files into sourceRestoreDir. Reads its
#                         manifest entry with sourceEntryValue. Never asks (Open does): see below.
#     Note PART           Outputs what is left to do by hand, shown once everything is restored (or nothing).
#     Lookup KIND VALUE   Outputs where something another source's setting names is, e.g. which folder vault item
#                         VALUE is in (a setting of kind vault-item); or returns 1 if it does not know.
#     Close MODE [exiting]  Logs out and cleans up. Must be safe to call after a failed or partial Open. With 'exiting',
#                         valt is exiting early (e.g. after a ctrl-c, or a failure), and it must not use a spinner.
#
# Hooks tell valt things only with these helpers, never with output for valt to parse: sourceRequirement,
# sourceSetting, sourceSettingValue, sourceEntry, sourceSummary, sourceProgress, sourceEntryValue, sourceRestoreDir,
# sourceKeyFile, sourceRecipientArgs, sourceSignerFile and sourceAssumeYes. Everything else a hook outputs is shown.
#
# Collect and Restore run with a spinner after "Collecting" or "Restoring" and what the source backs up, with what they
# output (warnings too) held back; then the line becomes the source's summary and a check mark (or a cross if it
# failed), with what they output shown below it as bullets. So they must never ask a question (one would fail, rather
# than wait unseen), nor show a spinner or move the cursor: they output plain lines only, and show how far they have
# got with sourceProgress, which updates the spinner's line. Every question belongs in Settings or Open, which may use
# spinners.
#
# Sources run inside valt while it holds your key's passphrase, so only install projects you trust.
#
# ## Backups
#
# A backup runs in phases, so that every question is asked early and a failure leaves nothing half done:
#
# 1. Each source declares the commands it needs, and valt checks them, offering to install any that are missing; then
#    each declares its settings.
# 2. **open**, for every source in turn, under a header of its own: valt asks for any of its settings it does not know
#    yet, then opens it: logins, checks and questions. Nothing is written yet, and the key is not used.
# 3. The key's passphrase is asked for, once, now that every source can be backed up.
# 4. **collect**, for every source: each writes its data into its own directory in secure (RAM backed) temp storage,
#    sized from the sources' Size, and records its manifest entry. If one fails, the backup fails.
# 5. valt writes the manifest and creates one secure archive (see Secure Archives in valt/archive) of them.
# 6. **close**, for every source opened, always, also after a failure.
#
# In the archive, each source's data is under `sources/PROJECT/NAME/`. The manifest says that it is a valt backup, to
# be restored with `valt restore` (so `valt decrypt` offers that), and lists each source:
#
#     {
#       "kind": "valt backup", "tool": "valt", "version": "0.4.0", "backupVersion": "1.0",
#       "restore": {"args": ["restore", "{archive}", "-i", "{identity}"], ...},
#       "sources": [
#         {"name": "valt/2fas", "projectVersion": "0.4.0", "file": "2fas-2026-11-19_13.07.16_PST.2fas.age", ...,
#          "settings": {"passwordItem": {"kind": "vault-item", "value": "2FAS export password"}}}
#       ]
#     }
#
# A restore verifies and decrypts the archive into secure temp storage first, since a source's open may need its part;
# then opens, restores and closes each source (every one in the backup, or those named), shows each one's note, and
# looks up what their settings name in the restored sources (e.g. which folder of a restored vault holds an export's
# password). A source whose project is not installed fails the restore before anything is restored.
#@end

# ◇ Outputs a source's full name, PROJECT/NAME (see Backup sources), from a name as given: PROJECT/NAME, or just NAME.
#   A NAME is one of valt's own if valt has it, else the one source of that NAME in the rayvn projects found from the
#   PATH (see listRayvnProjects), or, if given, among the candidates (e.g. the sources in a backup being restored).
#   Fails if it is not a source name, or if a NAME matches no source, or several. Case does not matter. A source's old
#   name, from before it moved to valt (e.g. wardn/bitwarden), gives its name now (valt/bitwarden), with a warning.
#
# · USAGE
#
#   sourceFullName name [candidates...]
#
#   name (string)            The name, in any case, e.g. 2fas, 2FAS, bitwarden or wardn/bitwarden.
#   [candidates...] (string) The full names to look in for a NAME, instead of valt's and the installed projects'.

sourceFullName() {
    local name="${1,,}" # in any case: names are lowercase
    shift
    if [[ ${name} == */* ]]; then
        [[ ${name} =~ ^[a-z][a-z0-9-]*/[a-z0-9]+$ ]] ||
            fail "not a source name: '${name}' (NAME, or PROJECT/NAME, where NAME is lowercase letters and digits)"
        if [[ -v _valtMovedSources[${name}] ]]; then
            warn "source ${name} is now ${_valtMovedSources[${name}]}: name it that, or just ${name#*/}, e.g. in the backupSources setting"
            name="${_valtMovedSources[${name}]}"
        fi
        echo "${name}"
        return 0
    fi
    [[ ${name} =~ ^[a-z0-9]+$ ]] ||
        fail "not a source name: '${name}' (NAME, or PROJECT/NAME, where NAME is lowercase letters and digits)"
    local -a candidates=("$@") matches=()
    if (( ! ${#candidates[@]} )); then
        if [[ -f ${valtHome}/lib/${_sourceLibPrefix}${name}.sh ]]; then
            echo "valt/${name}"
            return 0
        fi
        local -A projects=()
        listRayvnProjects projects
        listSources candidates "${!projects[@]}"
    fi
    local candidate
    for candidate in "${candidates[@]}"; do
        [[ ${candidate##*/} == "${name}" ]] && matches+=("${candidate}")
    done
    case ${#matches[@]} in
        0) fail "unknown source: ${name} (see valt sources)" ;;
        1) echo "${matches[0]}" ;;
        *) fail "there are several sources named ${name}: ${matches[*]}; name one with its project, e.g. ${matches[0]}" ;;
    esac
}

# ◇ Load a source (see Backup sources), checking that it has every hook. Fails if its project is not installed, if it
#   is unknown, or if it lacks a hook.
#
# · ARGS
#
#   name (string)  The source's full name, PROJECT/NAME.

loadSource() {
    local name="$1"
    [[ -v _sourcePrefixes[${name}] ]] && return 0
    local project="${name%/*}" short="${name#*/}"
    local home; home="${ _sourceProjectHome "${project}"; }" ||
        fail "source ${name} is in ${project}, which is not installed: its command is not on the PATH"
    [[ -f ${home}/lib/${_sourceLibPrefix}${short}.sh ]] || fail "unknown source: ${name} (see valt sources ${project})"

    local other
    for other in "${!_sourcePrefixes[@]}"; do
        [[ ${other#*/} == "${short}" ]] &&
            fail "sources ${other} and ${name} have the same NAME, so the same hook functions: they cannot be used together"
    done
    require "${project}/${_sourceLibPrefix}${short}"

    local prefix; prefix="${ _sourceFindPrefix "${short}"; }" ||
        fail "source ${name} has no source${short^}Describe function (in any case)"
    local hook
    for hook in "${_sourceHooks[@]}"; do
        declare -F "${prefix}${hook}" > /dev/null || fail "source ${name} has no ${prefix}${hook} function"
    done
    _sourcePrefixes[${name}]="${prefix}"
    _sourceProjectHomes[${project}]="${home}"
}

# ◇ Call one of a source's hooks (see Backup sources), with the helpers acting on that source. Returns the hook's status.
#
# · ARGS
#
#   name (string)  The source's full name, PROJECT/NAME. It must be loaded (see loadSource).
#   hook (string)  The hook, e.g. Open.
#   args...        The hook's arguments.

callSourceHook() {
    local name="$1" hook="$2"
    shift 2
    [[ -v _sourcePrefixes[${name}] ]] || fail "source ${name} is not loaded"
    local previous="${_sourceCurrent}" status
    _sourceCurrent="${name}"
    debug "calling source hook: ${_sourcePrefixes[${name}]}${hook} $*"
    "${_sourcePrefixes[${name}]}${hook}" "$@"
    status=$?
    _sourceCurrent="${previous}"
    return ${status}
}

# ◇ Declares the settings of the sources found (valt's, and those of the rayvn projects found from the PATH) as valt
#   settings, e.g. bitwarden:server (see valtSourceSettingName and defineSetting in rayvn/config), each described by its
#   question, under a heading of what its source backs up, so that 'valt config' lists them before they are set. A
#   source that cannot be loaded is left out.

defineSourceSettings() {
    local -A projects=()
    listRayvnProjects projects
    local -a names=()
    listSources names valt "${!projects[@]}"
    local name id other
    for name in "${names[@]}"; do
        for other in "${!_sourcePrefixes[@]}"; do
            [[ ${other#*/} == "${name#*/}" ]] && continue 2 # another source of the same NAME is loaded: not both
        done
        ( loadSource "${name}" ) &> /dev/null || continue
        loadSource "${name}"
        callSourceHook "${name}" Settings
    done
    for id in "${_sourceSettingOrder[@]}"; do
        name="${id%%$'\t'*}"
        defineSetting -p valt "${ valtSourceSettingName "${name}" "${id#*$'\t'}"; }" text \
            "${_sourceSettingQuestions[${id}]}" --section "${ callSourceHook "${name}" Describe; }"
    done
}

# ◇ Set the named array to the full names of the sources in the given rayvn projects, in name order.
#
# · ARGS
#
#   namesRef (arrayRef)  The array to set.
#   projects...          The projects, e.g. valt and another with sources. One that is not installed is left out.

listSources() {
    local -n namesRef_=$1
    shift
    namesRef_=()
    local project_ home_ file_ name_
    local -a found_=()
    for project_ in "$@"; do
        home_="${ _sourceProjectHome "${project_}"; }" || continue
        for file_ in "${home_}/lib/${_sourceLibPrefix}"*.sh; do
            [[ -f ${file_} ]] || continue
            name_="${file_##*/"${_sourceLibPrefix}"}"
            name_="${name_%.sh}"
            [[ -v _valtMovedSources[${project_}/${name_}] ]] && continue # an old copy, of a source now in valt
            if [[ ${name_} =~ ^[a-z0-9]+$ ]]; then
                found_+=("${project_}/${name_}")
            else
                warn "not a source, since a source's NAME is lowercase letters and digits:" path "${file_}"
            fi
        done
    done
    (( ${#found_[@]} )) || return 0
    mapfile -t namesRef_ < <(printf '%s\n' "${found_[@]}" | sort -u)
}

# ◇ Returns 0 if a rayvn project is installed, found as rayvn finds one, from its command on the PATH; else 1.
#
# · ARGS
#
#   project (string)  The project, e.g. valt.

sourceProjectInstalled() {
    _sourceProjectHome "$1" > /dev/null
}

# ◇ Outputs the version of the project a loaded source is in, from its rayvn.pkg.
#
# · ARGS
#
#   name (string)  The source's full name, PROJECT/NAME.

sourceProjectVersion() {
    local project="${1%/*}"
    local home="${_sourceProjectHomes[${project}]:-}"
    [[ -n ${home} ]] || home="${ _sourceProjectHome "${project}"; }" || fail "${project} is not installed"
    gawk -F"'" '/^projectVersion=/ { print $2; exit }' "${home}/rayvn.pkg"
}

# ◇ For a source's Requires hook: declares a command it needs that valt does not install (see requireCommand in
#   rayvn/dependencies, which takes the same arguments), e.g. the Bitwarden CLI. valt checks every source's before
#   anything else, offering to install any that are missing.
#
# · ARGS
#
#   command (string)      The command, as it is found on the PATH, e.g. bw.
#   description (string)  What it is, e.g. 'the Bitwarden CLI'.
#
# · OPTIONS
#
#   --brew FORMULA  The Homebrew formula that installs it.
#   --nix PACKAGE   The nixpkgs package that installs it.
#   --nix-os OS     The one OS the nixpkgs package works on: linux or macos (default: both).
#   --url URL       Where to get it by hand.

sourceRequirement() {
    _assertInSourceHook sourceRequirement
    requireCommand "$@" --for "the ${_sourceCurrent#valt/} source"
}

# ◇ For a source's Settings hook: declares a setting (see Backup sources), which valt asks for once and remembers.
#   Settings name things, and must never be secrets. With choices, it is asked for with a menu of them, e.g.
#
#       sourceSetting server text "Which Bitwarden server is your vault on?" \
#           --choice https://vault.bitwarden.com 'Bitwarden cloud, US' \
#           --choice https://vault.bitwarden.eu 'Bitwarden cloud, EU' --other 'Your own server'
#
#   Any value can still be set with 'valt config'.
#
# · USAGE
#
#   sourceSetting key kind question [--choice VALUE DESCRIPTION]... [--other LABEL]
#
#   key (string)       The setting's key: letters and digits, starting with a letter, e.g. passwordItem.
#   kind (string)      'text', or what it names for another source to look up (see Lookup), e.g. 'vault-item'.
#   question (string)  The question to ask for it.
#
# · OPTIONS
#
#   --choice VALUE DESCRIPTION  A value to choose from, and what it is. Can be repeated.
#   --other LABEL               With choices, a last item, e.g. 'Your own server', that asks for a value of your own.

sourceSetting() {
    local key="$1" kind="$2" question="$3"
    _assertInSourceHook sourceSetting
    [[ ${key} =~ ^[a-zA-Z][a-zA-Z0-9]*$ ]] || fail "source ${_sourceCurrent}: not a setting key: '${key}'"
    [[ ${kind} =~ ^[a-z][a-z-]*$ ]] || fail "source ${_sourceCurrent}: not a setting kind: '${kind}'"
    [[ -n ${question} ]] || fail "source ${_sourceCurrent}: setting ${key} has no question"
    shift 3
    local choices='' other=''
    while (( $# )); do
        case $1 in
            --choice)
                [[ -n ${2:-} && -n ${3:-} && $2 != *$'\t'* && $2 != *$'\n'* && $3 != *$'\n'* ]] ||
                    fail "source ${_sourceCurrent}: setting ${key}: --choice needs a VALUE and a DESCRIPTION, each one line"
                choices+="$2"$'\t'"$3"$'\n'
                shift 3
                ;;
            --other)
                [[ -n ${2:-} ]] || fail "source ${_sourceCurrent}: setting ${key}: --other needs a LABEL"
                other="$2"
                shift 2
                ;;
            *) fail "source ${_sourceCurrent}: setting ${key}: unknown option '$1'" ;;
        esac
    done
    [[ -n ${other} && -z ${choices} ]] && fail "source ${_sourceCurrent}: setting ${key}: --other needs --choice"
    local id="${_sourceCurrent}"$'\t'"${key}"
    [[ -v _sourceSettingKinds[${id}] ]] || _sourceSettingOrder+=("${id}")
    _sourceSettingKinds[${id}]="${kind}"
    _sourceSettingQuestions[${id}]="${question}"
    _sourceSettingChoices[${id}]="${choices}"
    _sourceSettingOther[${id}]="${other}"
}

# ◇ Outputs the value of one of the running source's settings (see sourceSetting). Fails if it has none.
#
# · ARGS
#
#   key (string)  The setting's key.

sourceSettingValue() {
    _assertInSourceHook sourceSettingValue
    local id="${_sourceCurrent}"$'\t'"$1"
    [[ -v _sourceSettingValues[${id}] ]] || fail "source ${_sourceCurrent} has no setting '$1'"
    echo "${_sourceSettingValues[${id}]}"
}

# ◇ For a source's Collect hook: adds a value to its manifest entry. valt quotes it, so a source never writes JSON by
#   hand. The keys valt sets itself (name, projectVersion, settings) fail.
#
# · USAGE
#
#   sourceEntry [-n | -b | -j] KEY VALUE
#
#   -n           VALUE is a number.
#   -b           VALUE is a boolean: true or false.
#   -j           VALUE is JSON.
#   KEY          The key: letters and digits, starting with a letter.
#   VALUE        The value: a string, unless -n, -b or -j is given.

sourceEntry() {
    _assertInSourceHook sourceEntry
    local type=string
    case "$1" in
        -n) type=number; shift ;;
        -b) type=boolean; shift ;;
        -j) type=json; shift ;;
    esac
    local key="$1" value="$2"
    (( $# == 2 )) || fail "source ${_sourceCurrent}: usage: sourceEntry [-n | -b | -j] KEY VALUE"
    [[ ${key} =~ ^[a-zA-Z][a-zA-Z0-9]*$ ]] || fail "source ${_sourceCurrent}: not an entry key: '${key}'"
    [[ " name projectVersion settings " == *" ${key} "* ]] &&
        fail "source ${_sourceCurrent}: valt sets the entry key '${key}' itself"
    case ${type} in
        number) [[ ${value} =~ ^-?[0-9]+(\.[0-9]+)?$ ]] || fail "source ${_sourceCurrent}: ${key} is not a number: '${value}'" ;;
        boolean) [[ ${value} == true || ${value} == false ]] ||
                     fail "source ${_sourceCurrent}: ${key} is not true or false: '${value}'" ;;
        json) [[ -n ${value} ]] && jq . <<< "${value}" > /dev/null 2>&1 || fail "source ${_sourceCurrent}: ${key} is not valid JSON" ;;
    esac
    local entry="${_sourceEntries[${_sourceCurrent}]:-"{}"}"
    if [[ ${type} == string ]]; then
        entry="${ jq -c --arg k "${key}" --arg v "${value}" '.[$k] = $v' <<< "${entry}"; }" || fail
    else
        entry="${ jq -c --arg k "${key}" --argjson v "${value}" '.[$k] = $v' <<< "${entry}"; }" || fail
    fi
    _sourceEntries[${_sourceCurrent}]="${entry}"
}

# ◇ For a source's Collect or Restore hook: sets the one line valt shows for it, e.g. "312 items, 4 attachments".
#
# · ARGS
#
#   text (string)  The summary.

sourceSummary() {
    _assertInSourceHook sourceSummary
    (( $# == 1 )) || fail "source ${_sourceCurrent}: usage: sourceSummary TEXT (one argument)"
    _sourceSummaries[${_sourceCurrent}]="$1"
}

# ◇ For a source's Collect or Restore hook: shows how far it has got after its spinner's label, replacing the last
#   progress shown, e.g. "Restoring Bitwarden vault: uploading attachments 12 of 40". Shown only while it runs, and only
#   in a terminal; it is not held back, so it never appears below the summary. Keep it short enough for one line.
#
# · ARGS
#
#   text (string)  How far it has got; empty to show the label alone.

sourceProgress() {
    _assertInSourceHook sourceProgress
    (( isInteractive )) && [[ -n ${_sourceHeldSpinner} ]] || return 0
    local label="${_sourceHeldLabel}"
    [[ -n ${1:-} ]] && label+=": $1"
    updateSpinner _sourceHeldSpinner "${label}" # drawn by the spinner's process, so the held output is not touched
}

# ◇ Outputs a value from the running source's manifest entry (see sourceEntry): a number or boolean as text, JSON as
#   compact JSON. Fails if it has none.
#
# · ARGS
#
#   key (string)  The key.

sourceEntryValue() {
    _assertInSourceHook sourceEntryValue
    local entry="${_sourceEntries[${_sourceCurrent}]:-"{}"}"
    jq -r --arg k "$1" 'if has($k) then .[$k] | (if type == "object" or type == "array" then tojson else tostring end)
                        else error("missing") end' <<< "${entry}" 2> /dev/null ||
        fail "source ${_sourceCurrent}: its manifest entry has no '$1'"
}

# ◇ For a source's Restore and Note hooks: outputs the directory its restored files go in, making it if needed:
#   SOURCE (PROJECT/NAME) in the restore's directory (valt restore's -o DIR, else ARCHIVE-restored next to the archive).

sourceRestoreDir() {
    _assertInSourceHook sourceRestoreDir
    [[ -n ${_sourceRestoreRoot} ]] || fail "source ${_sourceCurrent}: not restoring"
    local dir="${_sourceRestoreRoot}/${_sourceCurrent}"
    [[ -d ${dir} ]] || mkdir -p -m 700 "${dir}" || fail "could not make" path "${dir}"
    echo "${dir}"
}

# ◇ For a source's hooks: outputs the private key file the backup or restore uses, to sign with, verify with, or (with
#   its .pub) encrypt to. In a backup, its passphrase is asked for after every source's Open, so only Collect and later
#   may sign or decrypt with it; in a restore, before anything else.

sourceKeyFile() {
    [[ -n ${_sourceKeyFile} ]] || fail "no key file: not in a backup or restore"
    echo "${_sourceKeyFile}"
}

# ◇ For a source's Restore hook: outputs the key file, public or private, to verify the backup's signatures with: the
#   public key of whoever made the backup, if given (valt restore --from), else the private key (see sourceKeyFile).

sourceSignerFile() {
    if [[ -n ${_sourceSignerFile} ]]; then echo "${_sourceSignerFile}"; else sourceKeyFile; fi
}

# ◇ For a source's Collect hook: sets the named array to the encrypt function's options for the backup's recipients
#   (see valt/encrypt), for data that a source encrypts itself. Returns 1 if the only one is the key it is made with.
#
# · ARGS
#
#   argsRef (arrayRef)  Name of the array to set.

sourceRecipientArgs() {
    _assertInSourceHook sourceRecipientArgs
    local -n argsRef_=$1
    argsRef_=("${_sourceRecipientArgs[@]}")
    (( ! _sourceOnlyOwnKey ))
}

# ◇ For a source's hooks: returns 0 if the run was told to answer yes to its questions (valt backup --yes), else 1.

sourceAssumeYes() {
    (( _sourceYes ))
}

# ◇ For a source's hooks, and the library functions they call: outputs the running source's full name, PROJECT/NAME.

sourceName() {
    _assertInSourceHook sourceName
    echo "${_sourceCurrent}"
}

# ◇ For a source's Restore and Note hooks: outputs the file name of the backup being restored, e.g. for a note saying
#   where something came from.

sourceBackupName() {
    [[ -n ${_sourceBackupName} ]] || fail "not restoring"
    echo "${_sourceBackupName}"
}

# ◇ Back up one or more sources (see Backups) into a new secure archive, setting a variable to its path. What it and
#   the sources show goes to the terminal, so call it directly, not in a command substitution.
#
# · USAGE
#
#   newSourceBackup -b VAR -i KEY (-r RECIPIENT | -R PATH)... [-o DIR] [-n NAME] [-z ZONE] [-f] [-y] SOURCE...
#
#   -b, --backup VAR (stringRef)  The variable to set to the new backup's path.
#   -i, --identity KEY (file)     Your valt private key file, to sign with.
#   -r, --recipient RECIPIENT     Encrypt to RECIPIENT. Can be repeated.
#   -R, --recipient-file PATH     Encrypt to the recipients in PATH, e.g. a valt .pub file. Can be repeated.
#   -o, --output-dir DIR (dir)    Where to write the archive (default: the current directory).
#   -n, --name NAME               The archive's name, before its time stamp (default: backup).
#   -z, --zone ZONE               The time zone for the time stamp (default: local).
#   -f, --force                   Overwrite an existing archive.
#   -y, --yes                     Answer yes to the sources' questions (see sourceAssumeYes).
#   SOURCE...                     The sources: PROJECT/NAME, or just NAME (see sourceFullName).

newSourceBackup() {
    local resultVar_=''
    local -a args_=()
    while (( $# )); do
        case "$1" in
            -b | --backup) resultVar_="$2"; shift 2 ;;
            *) args_+=("$1"); shift ;;
        esac
    done
    [[ -n ${resultVar_} ]] || invalidArgs "a variable for the backup's path is required (-b)"
    _backupCreated=''
    _backupCreate "${args_[@]}"
    local -n resultRef_="${resultVar_}"
    resultRef_="${_backupCreated}"
}

# Makes a backup (see newSourceBackup), setting _backupCreated to its path.

_backupCreate() {
    local keyFile='' destDir="${PWD}" name='backup' zone='local' force=0
    local -a recipientArgs=() given=()
    while (( $# )); do
        case "$1" in
            -i | --identity) shift; keyFile="$1" ;;
            -r | --recipient | -R | --recipient-file) recipientArgs+=("$1" "$2"); shift ;;
            -o | --output-dir) shift; assertDirectory "$1"; destDir="$1" ;;
            -n | --name) shift; name="$1" ;;
            -z | --zone) shift; zone="$1" ;;
            -f | --force) force=1 ;;
            -y | --yes) _sourceYes=1 ;;
            -*) invalidArgs "unknown option: $1" ;;
            *) given+=("$1") ;;
        esac
        shift
    done
    [[ -n ${keyFile} ]] || invalidArgs "a key file is required (-i)"
    (( ${#recipientArgs[@]} )) || invalidArgs "one or more recipients are required"
    (( ${#given[@]} )) || invalidArgs "one or more sources are required"
    local -a names=()
    _backupSourceNames given names

    # The archive's name, time zone and directory, which would otherwise fail only once everything has been collected

    assertValidFileName "${name}"
    timeStamp "${zone}" > /dev/null || fail
    _canWriteIn "${destDir}" || fail "no backup was made"

    # Each source, checked before anything is asked; then each source's settings, asking for any not known

    local source
    for source in "${names[@]}"; do loadSource "${source}"; done
    _sourceEnsureRequirements names
    assertFile "${keyFile}" "private key file"
    _sourceKeyFile="${keyFile}"
    _sourceRecipientArgs=()
    for source in "${names[@]}"; do callSourceHook "${source}" Settings || fail "source ${source}: its settings failed"; done

    # For each, under its own header: ask for any settings not known, then open it; every one opened is closed when
    # done, whatever happens. Then the passphrase, once, so that it is not asked for when a source cannot be backed up

    _backupOpened=()
    addExitHandler '_backupCloseOpened exiting'
    for source in "${names[@]}"; do
        _sourceHeader "${source}"
        _sourceAskSettings "${source}"
        _backupOpened+=("${source}")
        callSourceHook "${source}" Open backup || fail "source ${source}: could not open it"
    done
    showHeader 1 "Backing Up"
    _sourceHeldShown=0
    local rayvnTest_ValtKeyPassphrase="${rayvnTest_ValtKeyPassphrase}" # forgotten on return
    prepareValtKey "${keyFile}"
    local ownFile="${keyFile%."${valtPrivateKeySuffix}"}.${valtPublicKeySuffix}"
    _sourceOnlyOwnKey=0
    [[ ${#recipientArgs[@]} == 2 && ${recipientArgs[0]} != -r && ${recipientArgs[1]} -ef ${ownFile} ]] && _sourceOnlyOwnKey=1
    useOwnRecipient "${keyFile}" recipientArgs
    local i
    for (( i = 0; i < ${#recipientArgs[@]}; i += 2 )); do
        case "${recipientArgs[i]}" in
            --recipient-file) _sourceRecipientArgs+=(-R) ;;
            *) _sourceRecipientArgs+=("${recipientArgs[i]}") ;;
        esac
        _sourceRecipientArgs+=("${recipientArgs[i + 1]}")
    done

    # Collect each into secure temp storage

    local size total=16
    _sourceWaiting "Preparing secure storage" # sources' Size hooks (e.g. listing a vault) and a RAM disk take seconds
    for source in "${names[@]}"; do
        size="${ callSourceHook "${source}" Size; }" || fail "source ${source}: its size failed"
        [[ ${size} =~ ^[0-9]+$ ]] || fail "source ${source}: its Size is not a number of megabytes: '${size}'"
        (( total += size ))
    done
    local workDir
    _sourceSecureDir workDir $(( total * 3 )) "the data collected"
    _sourceStopWaiting

    local dir description
    local -a entries=()
    for source in "${names[@]}"; do
        dir="${workDir}/sources/${source}"
        mkdir -p -m 700 "${dir}" || fail
        _sourceEntries[${source}]='{}'
        _sourceSummaries[${source}]=''
        _sourceRunHeld Collecting collected "${source}" Collect "${dir}" ||
            fail "source ${source}: could not collect its data"
        entries+=("${ _backupManifestEntry "${source}"; }")
    done

    # One secure archive of them all

    local manifestFile="${workDir}/manifest.json"
    _backupWriteManifest "${manifestFile}" entries
    local -a archiveArgs=(-C "${workDir}" sources -i "${keyFile}" "${recipientArgs[@]}" -m "${manifestFile}"
                          -o "${destDir}" -n "${name}" -z "${zone}" --no-mac-metadata)
    (( force )) && archiveArgs+=(-f)
    _backupCreated="${ newSecureArchive "${archiveArgs[@]}"; }" || fail "could not create the backup"
    _backupCloseOpened
}

# ◇ Restore a backup (see Backups): every source in it, or those named. A source that has moved to valt since the backup
#   was made (e.g. wardn/bitwarden, now valt/bitwarden) is restored by valt's. The commands the sources need are
#   checked first, offering to install any that are missing (see the Requires hook).
#
# · USAGE
#
#   restoreSourceBackup ARCHIVE -i KEY [--from PUBLIC_KEY] [-o DIR] [SOURCE...]
#
#   ARCHIVE (file)              The backup.
#   -i, --identity KEY (file)   The private key that opens it.
#   --from PUBLIC_KEY (file)    The public key (.pub) of whoever made it, if not you, to verify its signatures with.
#   -o, --output-dir DIR (dir)  Where restored files go, in a directory per source (default: ARCHIVE-restored, next to
#                               the archive, or ARCHIVE-restored-2 (-3, ...) if that exists).
#   SOURCE...                   The sources to restore, PROJECT/NAME or just NAME (default: all of them).

restoreSourceBackup() {
    local archive='' keyFile='' signerFile='' destDir=''
    local -a given=()
    while (( $# )); do
        case "$1" in
            -i | --identity) shift; keyFile="$1" ;;
            --from) shift; signerFile="$1" ;;
            -o | --output-dir) shift; assertDirectory "$1"; destDir="$1" ;;
            -*) invalidArgs "unknown option: $1" ;;
            *) if [[ -z ${archive} ]]; then archive="$1"; else given+=("$1"); fi ;;
        esac
        shift
    done
    [[ -n ${archive} ]] || invalidArgs "a backup is required"
    assertFile "${archive}" "backup"
    [[ -n ${keyFile} ]] || invalidArgs "a key file is required (-i)"
    if [[ -z ${destDir} ]]; then
        destDir="${archive%.valt}-restored"
        local n=1
        while [[ -e ${destDir} ]]; do # not one restored before
            (( n++ ))
            destDir="${archive%.valt}-restored-${n}"
        done
    fi

    # Can its files be written? Found out only while restoring, some sources could already have been restored

    local writeDir="${destDir}"
    [[ -d ${writeDir} ]] || writeDir="${ dirname "${destDir}"; }"
    _canWriteIn "${writeDir}" || fail "nothing was restored: use --output-dir to say where restored files should go"

    # Verify and decrypt it all first

    local rayvnTest_ValtKeyPassphrase="${rayvnTest_ValtKeyPassphrase}" # forgotten on return
    prepareValtKey "${keyFile}"
    _sourceKeyFile="${keyFile}"
    _sourceSignerFile="${signerFile}"
    _sourceBackupPath="${archive}"
    local archiveMb; archiveMb="${ du -sm "${archive}" | gawk '{ print $1 + 1 }'; }"
    local workDir
    _sourceWaiting "Opening the backup" # a RAM disk, then decrypting it all, take seconds
    _sourceSecureDir workDir $(( archiveMb * 8 + 64 )) "the restored data" # the payload is compressed in the archive
    _backupManifest=''
    extractSecureArchive -i "${keyFile}" ${signerFile:+--from "${signerFile}"} -o "${workDir}" --manifest-handler _backupReadManifest "${archive}" ||
        fail "could not open" path "${archive}"
    _sourceStopWaiting
    if [[ -n ${signerFile} ]]; then
        show "Signatures verified: made with the key of" path "${signerFile}" glue "."
    else
        show "Signatures verified: made with your key" path "${keyFile}" glue "."
    fi
    [[ -n ${_backupManifest} ]] || fail "not a valt backup, since it has no manifest:" path "${archive}"
    _backupRenameMoved "${workDir}"

    # Which sources, and is each one's project installed?

    local -a inBackup=() names=() missing=()
    mapfile -t inBackup < <(jq -r '.sources[].name' <<< "${_backupManifest}")
    if (( ${#given[@]} )); then
        _backupSourceNames given names inBackup
        local source
        for source in "${names[@]}"; do
            memberOf "${source}" inBackup || fail "${source} is not in this backup, which has: ${inBackup[*]}"
        done
    else
        names=("${inBackup[@]}")
    fi
    local source project
    for source in "${names[@]}"; do
        project="${source%/*}"
        _sourceProjectHome "${project}" > /dev/null || { memberOf "${project}" missing || missing+=("${project}"); }
    done
    (( ${#missing[@]} )) && fail "to restore this backup, first install: ${missing[*]}"

    # Open, restore and close each

    _sourceRestoreRoot="${destDir}"
    _sourceBackupName="${archive##*/}"
    local entry
    for source in "${names[@]}"; do
        loadSource "${source}"
        entry="${ jq -c --arg n "${source}" '.sources[] | select(.name == $n)' <<< "${_backupManifest}"; }"
        _sourceEntries[${source}]="${entry}"
        _sourceSettingsFromEntry "${source}" "${entry}"
    done
    _sourceEnsureRequirements names
    _backupOpened=()
    addExitHandler '_backupCloseOpened exiting'
    for source in "${names[@]}"; do
        _sourceHeader "${source}"
        _backupOpened+=("${source}")
        callSourceHook "${source}" Open restore "${workDir}/sources/${source}" || fail "source ${source}: could not open it"
    done
    showHeader 1 "Restoring"
    _sourceHeldShown=0
    for source in "${names[@]}"; do
        _sourceSummaries[${source}]=''
        _sourceRunHeld Restoring restored "${source}" Restore "${workDir}/sources/${source}" ||
            fail "source ${source}: could not restore it"
    done
    _backupCloseOpened

    # What is left to do by hand, and where to find what the sources' settings name

    _backupShowNotes "${workDir}" names
    _backupShowLookups names
    [[ -d ${destDir} ]] && show nl "Restored files are in" path "${destDir}"
    return 0
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'valt/source' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_valt_source() {
    require 'valt/archive' 'valt/keys' 'rayvn/dependencies' 'rayvn/prompt' 'rayvn/spinner' 'rayvn/terminal'
    declare -gr _sourceLibPrefix='source-'
    declare -gra _sourceHooks=(Requires Describe Settings Open Size Collect Restore Note Lookup Close)

    declare -gA _sourcePrefixes=()       # full name → hook function prefix, e.g. valt/2fas → source2FAS
    declare -gA _sourceProjectHomes=()   # project → its home
    declare -gA _sourceEntries=()        # full name → its manifest entry (JSON), being collected or restored
    declare -gA _sourceSummaries=()      # full name → its summary
    declare -gA _sourceSettingKinds=()   # NAME, tab, KEY → kind
    declare -gA _sourceSettingQuestions=() # NAME, tab, KEY → question
    declare -gA _sourceSettingChoices=() # NAME, tab, KEY → a line for each choice: VALUE, tab, DESCRIPTION
    declare -gA _sourceSettingOther=()   # NAME, tab, KEY → the label of the choice that asks for a value, if any
    declare -gA _sourceSettingValues=()  # NAME, tab, KEY → value
    declare -ga _sourceSettingOrder=()   # NAME, tab, KEY, in the order declared
    declare -g _sourceCurrent=''         # the source whose hook is running
    declare -g _sourceKeyFile=''         # the key of the backup or restore running
    declare -gi _sourceOnlyOwnKey=0     # 1 if the only recipient of the backup being made is the key it is made with
    declare -ga _sourceRecipientArgs=()  # the recipients of the backup being made, as options to encrypt
    declare -g _sourceSignerFile=''      # the public key of whoever made the backup being restored, if given
    declare -g _sourceRestoreRoot=''     # where restored files go
    declare -g _sourceBackupName=''      # the file name of the backup being restored
    declare -g _sourceBackupPath=''      # and its path, as given
    declare -gi _sourceYes=0             # answer yes to the sources' questions
    declare -gr _backupKind='valt backup'
    declare -gr _backupVersion='1.0'
    declare -ga _backupOpened=() # the sources opened, to close
    declare -g _backupManifest='' # the manifest of the backup being restored
    declare -g _backupCreated=''  # the path of the backup just made
    declare -g _sourceHeldSource=''      # the source whose Collect or Restore output is held (see _sourceRunHeld)
    declare -g _sourceHeldFile=''        # where it is held
    declare -g _sourceHeldLabel=''       # its spinner's label, e.g. "Collecting Bitwarden vault" (see sourceProgress)
    declare -g _sourceHeldSpinner=''     # its spinner's id
    declare -g _sourceWaitSpinner=''     # the spinner _sourceWaiting started, if any
    declare -gi _sourceHeldShown=0       # how many sources' held output has been shown, in this backup or restore
    declare -gi _sourceHeldOut _sourceHeldErr _sourceHeldTty # the output fds it replaced, to put back
    declare -gi _sourceHeldActive=0      # whether they are replaced now
    addExitHandler --main _sourceRestoreHeld # first (exit handlers run in the order added); --main: these are its own fds
    addExitHandler _sourceReleaseHeld    # before any source is closed
}

# Runs a source's Collect or Restore hook with a spinner after "VERB DESCRIPTION" (which sourceProgress adds to),
# holding back what it outputs (stdout, stderr and the terminal, where warnings and errors go: such hooks never ask, so
# a question fails rather than waiting unseen); then replaces the line with the source's summary (else DONE) and a
# check mark, or a cross if the hook failed, and shows what it output, as bullets. If the hook ends the run (fail),
# _sourceReleaseHeld does that on exit.
# Args: verb done source hook args...

_sourceRunHeld() {
    local verb="$1" done="$2" source="$3"
    shift 3
    local description; description="${ callSourceHook "${source}" Describe; }"
    local result
    _sourceHeldLabel="${verb} ${description}"
    _sourceHeldSpinner='' # startSpinner sets it only when interactive
    startSpinner _sourceHeldSpinner "${_sourceHeldLabel}"
    _sourceHeldFile="${ makeTempFile 'source-output-XXXXXX'; }" || fail
    _sourceHeldSource="${source}"
    _sourceHoldOutput
    callSourceHook "${source}" "$@"
    result=$?
    _sourceRestoreHeld
    _sourceStopHeldSpinner
    _sourceShowHeld ${result} "${description}" "${done}"
    return ${result}
}

# Replaces the output fds (stdout, stderr and the terminal) with the held output file, saving them to put back.

_sourceHoldOutput() {
    exec {_sourceHeldOut}>&1 {_sourceHeldErr}>&2 {_sourceHeldTty}>&"${ttyFd}"
    exec >> "${_sourceHeldFile}" 2>&1
    eval "exec ${ttyFd}>> \"\${_sourceHeldFile}\""
    _sourceHeldActive=1
}

# Stops the held source's spinner, if it has one, and erases its line. The output fds must be put back.

_sourceStopHeldSpinner() {
    (( isInteractive )) && [[ -n ${_sourceHeldSpinner} ]] || return 0
    stopSpinner -n _sourceHeldSpinner ''
    eraseCurrentLine
    _sourceHeldSpinner=''
}

# Puts back the output fds _sourceHoldOutput replaced, if it has.

_sourceRestoreHeld() {
    (( _sourceHeldActive )) || return 0
    _sourceHeldActive=0
    exec 1>&"${_sourceHeldOut}" 2>&"${_sourceHeldErr}"
    eval "exec ${ttyFd}>&\"\${_sourceHeldTty}\""
    exec {_sourceHeldOut}>&- {_sourceHeldErr}>&- {_sourceHeldTty}>&-
}

# Shows the held source's summary line (✔, or ✘ with "failed" if result is not 0), after a blank line if another
# source's was shown before it (see _sourceHeldShown); then, after a blank line, each line its hook output as a bullet,
# without blank lines; and forgets it. Args: result description done

_sourceShowHeld() {
    local result=$1 description="$2" done="$3" line
    local -a lines=()
    (( _sourceHeldShown++ )) && echo
    if (( result == 0 )); then
        show bold literal "${description}" glue ":" "${_sourceSummaries[${_sourceHeldSource}]:-${done}}" "${successCheckMark}"
    else
        show bold literal "${description}" glue ":" "failed" "${errorCrossMark}"
    fi
    while IFS= read -r line; do
        [[ -n ${ stripAnsi "${line}"; } ]] && lines+=("${line}")
    done < "${_sourceHeldFile}"
    if (( ${#lines[@]} )); then
        echo
        for line in "${lines[@]}"; do echo "  • ${line}"; done
    fi
    rm -f "${_sourceHeldFile}"
    _sourceHeldSource=''
    _sourceHeldFile=''
}

# An exit handler: if a source's hook ended the run while its output was held, shows it (with the error that ended the
# run). The output fds have been put back by then, by the handler before it, _sourceRestoreHeld.

_sourceReleaseHeld() {
    [[ -n ${_sourceHeldSource} ]] || return 0
    _sourceHeldSpinner='' # rayvn/spinner's exit handler, added before this one, has already stopped it
    (( isInteractive )) && eraseCurrentLine
    _sourceShowHeld 1 "${ callSourceHook "${_sourceHeldSource}" Describe; }" ''
}

# Makes secure (RAM backed) temp storage, setting the named var to its path; if it cannot be RAM backed, asks whether
# to go on with storage on disk, saying what would be on it, and stops unless told to. Args: dirRef sizeMb what

_sourceSecureDir() {
    local -n dirRef_=$1
    local size_=$2 what_="$3" isRam_ choice_
    makeSecureTempDir dirRef_ isRam_ "${size_}"
    (( isRam_ )) && return 0
    _sourceStopWaiting # before asking
    local shortage_; shortage_="${ secureTempShortage "${size_}"; }"
    warn "Could not create secure RAM backed temp storage for ${what_}, which is not encrypted${shortage_:+ (${shortage_})}."
    show "   It would be on disk and deleted on exit, but deleted files may still be recoverable."
    showSecureTempAdvice "${size_}"
    echo
    confirm "Do you want to continue?" no yes choice_ || fail "stopped: no RAM backed storage"
    (( choice_ == 1 )) || fail "stopped: no RAM backed storage"
    declare -gi _archiveDiskAgreed=1 # so that opening the backup does not ask again
}

# Starts a spinner after the label, for steps that take seconds without showing anything (making secure storage, say),
# so that valt does not seem stuck; _sourceStopWaiting erases it. Args: label

_sourceWaiting() {
    _sourceWaitSpinner='' # startSpinner sets it only when interactive
    startSpinner _sourceWaitSpinner "$1"
}

_sourceStopWaiting() {
    (( isInteractive )) && [[ -n ${_sourceWaitSpinner} ]] || return 0
    stopSpinner -n _sourceWaitSpinner ''
    eraseCurrentLine
    _sourceWaitSpinner=''
}

# Fails unless a source's hook is running. Args: helperName

_assertInSourceHook() {
    [[ -n ${_sourceCurrent} ]] || fail "$1 is for a source's hooks, while one is running"
}

# Outputs the home of an installed rayvn project (where its lib/ is), found from its command on the PATH, as rayvn
# finds a project. Returns 1 if it is not installed. Args: project

_sourceProjectHome() {
    local project="$1"
    [[ ${project} =~ ^[a-z][a-z0-9-]*$ ]] || return 1 # not a project name, nor safe in a variable name below
    [[ ${project} == valt ]] && { echo "${valtHome}"; return 0; }
    local homeVar="${project//-/_}Home"
    [[ -n ${!homeVar:-} && -d ${!homeVar} ]] && { echo "${!homeVar}"; return 0; }
    local path; path="${ type -P -- "${project}"; }" || return 1
    path="${ realpath "${path}"; }" || return 1
    local root="${path%/*/*}"
    if [[ -f ${root}/rayvn.pkg ]]; then
        echo "${root}"
    elif [[ -f ${root}/share/${project}/rayvn.pkg ]]; then
        echo "${root}/share/${project}"
    else
        return 1
    fi
}

# Outputs the hook function prefix for a source's NAME: the source…Describe function that matches it ignoring case,
# without Describe. Fails if two match; returns 1 if none does. Args: name

_sourceFindPrefix() {
    local want="source$1describe" function
    local -a matches=()
    while read -r _ _ function; do
        [[ ${function,,} == "${want}" ]] && matches+=("${function%Describe}")
    done < <(declare -F)
    (( ${#matches[@]} )) || return 1
    (( ${#matches[@]} == 1 )) || fail "source $1 has more than one Describe hook: ${matches[*]/%/Describe}"
    echo "${matches[0]}"
}

# Shows a source's header, which its settings questions and Open's prompts and output follow. Args: name

_sourceHeader() {
    showHeader 1 "Preparing ${ callSourceHook "$1" Describe; }" dim "$1"
}

# Asks for each declared setting of the given sources that is not saved yet, and saves the answers; then sets every
# declared setting's value. Call after their Settings hooks. Args: names...

_sourceAskSettings() {
    migrateValtSourceSettings
    local -A wanted=()
    local name
    for name in "$@"; do wanted[${name}]=1; done

    local id key value setting changed=0
    for id in "${_sourceSettingOrder[@]}"; do
        name="${id%%$'\t'*}"
        key="${id#*$'\t'}"
        [[ -v wanted[${name}] ]] || continue
        setting="${ valtSourceSettingName "${name}" "${key}"; }"
        value="${ configValue -p valt "${setting}"; }"
        if [[ -z ${value} ]]; then
            _sourceAskSetting "${id}" value
            [[ -n ${value} ]] || fail "${name}: an answer is needed: ${_sourceSettingQuestions[${id}]}"
            setConfigValue -p valt "${setting}" "${value}"
            changed=1
        fi
        _sourceSettingValues[${id}]="${value}"
    done
    (( changed )) && show nl "Saved the answers in" path "${ configDirPath -p valt "${_valtConfigFileName}"; }" \
        glue ", to use next time (see" bold "valt config" glue ")." nl
    return 0
}

# Sets the named var to the answer to a setting's question: chosen from its choices, if it has any (see
# sourceSetting), else typed. Fails if cancelled. Args: id resultVar

_sourceAskSetting() {
    local id="$1"
    local -n resultRef_=$2
    local question="${_sourceSettingQuestions[${id}]}"
    require 'rayvn/prompt'
    if [[ -z ${_sourceSettingChoices[${id}]:-} ]]; then
        request "${question}" resultRef_ false 300 || fail "cancelled: no backup was made"
        return 0
    fi
    local -a lines=() values=() items_=()
    mapfile -t lines <<< "${_sourceSettingChoices[${id}]%$'\n'}"
    local line width=0 index_
    for line in "${lines[@]}"; do
        values+=("${line%%$'\t'*}")
        (( ${#values[-1]} > width )) && width=${#values[-1]}
    done
    for index_ in "${!lines[@]}"; do
        printf -v line '%-*s  %s' ${width} "${values[index_]}" "${lines[index_]#*$'\t'}"
        items_+=("${line}")
    done
    [[ -n ${_sourceSettingOther[${id}]:-} ]] && items_+=("${_sourceSettingOther[${id}]}…")
    choose "${question}" items_ index_ false 0 0 0 300 || fail "cancelled: no backup was made"
    if (( index_ < ${#values[@]} )); then
        resultRef_="${values[index_]}"
    else
        request "${_sourceSettingOther[${id}]}:" resultRef_ false 300 || fail "cancelled: no backup was made"
    fi
}

# Outputs a source's settings, as for its manifest entry: {KEY: {kind, value}}. Args: name

_sourceSettingsJson() {
    local name="$1" json='{}' id key
    for id in "${_sourceSettingOrder[@]}"; do
        [[ ${id%%$'\t'*} == "${name}" ]] || continue
        key="${id#*$'\t'}"
        json="${ jq -c --arg k "${key}" --arg kind "${_sourceSettingKinds[${id}]}" \
            --arg v "${_sourceSettingValues[${id}]:-}" '.[$k] = {kind: $kind, value: $v}' <<< "${json}"; }" || fail
    done
    echo "${json}"
}

# Sets a source's settings from its manifest entry's settings, on restore. Args: name entryJson

_sourceSettingsFromEntry() {
    local name="$1" entry="$2" key id
    local -a keys=()
    mapfile -t keys < <(jq -r '(.settings // {}) | keys[]' <<< "${entry}")
    for key in "${keys[@]}"; do
        [[ ${key} =~ ^[a-zA-Z][a-zA-Z0-9]*$ ]] || fail "${name}: not a setting key, in the backup: '${key}'"
        id="${name}"$'\t'"${key}"
        [[ -v _sourceSettingKinds[${id}] ]] || _sourceSettingOrder+=("${id}")
        # each value read on its own, as is (@tsv would escape backslashes)
        _sourceSettingKinds[${id}]="${ jq -r --arg k "${key}" '.settings[$k].kind // "text"' <<< "${entry}"; }"
        _sourceSettingValues[${id}]="${ jq -r --arg k "${key}" '.settings[$k].value // ""' <<< "${entry}"; }"
    done
}

# Sets the named array to the full names of the given sources, each once, in the order given; a bare NAME is looked
# for among the candidates, if any are given (see sourceFullName). Args: givenRef namesRef [candidatesRef]

_backupSourceNames() {
    local -n givenRef_=$1
    local -n namesRef_=$2
    local -a candidates_=()
    if [[ -n ${3:-} ]]; then
        local -n candidatesRef_=$3
        candidates_=("${candidatesRef_[@]}")
    fi
    namesRef_=()
    local given_ full_
    for given_ in "${givenRef_[@]}"; do
        full_="${ sourceFullName "${given_}" "${candidates_[@]}"; }" || fail
        memberOf "${full_}" namesRef_ || namesRef_+=("${full_}")
    done
    (( ${#namesRef_[@]} )) || fail "no sources given"
}

# Calls each source's Requires hook, then checks the commands they need (see ensureRequiredCommands), offering to
# install any that are missing; fails if any still is. Args: namesRef (the sources' full names)

_sourceEnsureRequirements() {
    local -n namesRef_=$1
    local source_
    for source_ in "${namesRef_[@]}"; do
        callSourceHook "${source_}" Requires || fail "source ${source_}: its requirements failed"
    done
    ensureRequiredCommands
}

# Renames the sources in a backup being restored that have moved to valt (see _valtMovedSources), e.g. wardn/bitwarden:
# their data, under sources/ in the decrypted backup, and their names in the manifest. Args: workDir

_backupRenameMoved() {
    local workDir="$1" old new
    for old in "${!_valtMovedSources[@]}"; do
        jq -e --arg n "${old}" 'any(.sources[]; .name == $n)' <<< "${_backupManifest}" > /dev/null || continue
        new="${_valtMovedSources[${old}]}"
        mkdir -p "${workDir}/sources/${new%/*}" || fail
        mv "${workDir}/sources/${old}" "${workDir}/sources/${new}" || fail "could not rename source ${old} in the backup"
        _backupManifest="${ jq -c --arg o "${old}" --arg n "${new}" \
            '.sources |= map(if .name == $o then .name = $n else . end)' <<< "${_backupManifest}"; }" || fail
    done
}

# Closes each source opened (see _backupOpened), in reverse order, once: called when done, and, as an exit handler, with
# 'exiting', which each Close hook is given too. Args: [exiting]

_backupCloseOpened() {
    local mode=backup i
    [[ -n ${_sourceRestoreRoot} ]] && mode=restore
    for (( i = ${#_backupOpened[@]} - 1; i >= 0; i-- )); do
        if [[ ${1:-} == exiting ]]; then # in a subshell, so that one that fails does not keep the rest from closing
            ( callSourceHook "${_backupOpened[i]}" Close "${mode}" exiting )
        else
            callSourceHook "${_backupOpened[i]}" Close "${mode}"
        fi || warn "source ${_backupOpened[i]}: could not close it"
    done
    _backupOpened=()
}

# Outputs a source's manifest entry: its name, its project's version, its settings, and what its Collect recorded.
# Args: name

_backupManifestEntry() {
    local name="$1"
    local version; version="${ sourceProjectVersion "${name}"; }"
    local settings; settings="${ _sourceSettingsJson "${name}"; }"
    jq -c --arg name "${name}" --arg version "${version}" --argjson settings "${settings}" \
        '{name: $name, projectVersion: $version} + . + (if $settings == {} then {} else {settings: $settings} end)' \
        <<< "${_sourceEntries[${name}]:-"{}"}" || fail "could not write the manifest entry for ${name}"
}

# Writes a backup's manifest (see Backups). Args: manifestFile entriesRef

_backupWriteManifest() {
    local manifestFile="$1"
    local -n entriesRef_=$2
    local version; version="${ gawk -F"'" '/^projectVersion=/ { print $2; exit }' "${valtHome}/rayvn.pkg"; }"
    local releaseTag; releaseTag="${ valtReleaseTag; }"
    # lint-skip-start (a jq program)
    printf '%s\n' "${entriesRef_[@]}" | jq -s --arg kind "${_backupKind}" --arg version "${version}" \
        --arg backupVersion "${_backupVersion}" --arg nix "github:phoggy/valt${releaseTag:+/${releaseTag}}" '{
            kind: $kind, tool: "valt", version: $version, backupVersion: $backupVersion,
            extract: "discouraged",
            restore: {args: ["restore", "{archive}", "-i", "{identity}"], nix: $nix, brew: "rayvn-central/tap/valt"},
            sources: .
        }' > "${manifestFile}" || fail "could not write" path "${manifestFile}"
    # lint-skip-end
}

# The manifest handler for restoring: keeps a valt backup's manifest, and fails for any other archive. Text in one that
# someone else made is shown, e.g. in the notes that say what to do next, so must not be able to disguise or add to them.

_backupReadManifest() {
    [[ -z ${_sourceSignerFile} ]] || _isPlainManifest "$1" ||
        fail "this backup, which someone else made, has text that could disguise what is shown, so it will not be restored." nl \
             "To get its files instead, use" bold "valt decrypt --extract" glue error "."
    local kind; kind="${ jq -r '.kind // empty' "$1"; }"
    _isPinnedArchive "$1" && fail "this backup was made by wardn 0.2 or earlier, which valt cannot restore." nl \
        "${ showArchiveRestoreCommands "$1" "${_sourceBackupPath}" "${ tildePath "${_sourceKeyFile}"; }"; }"
    [[ ${kind} == "${_backupKind}" ]] || fail "not a valt backup: this archive is a ${kind:-secure archive}"
    readFile "$1" _backupManifest
}

# Succeeds if a manifest is a single one, with no control characters (e.g. new lines), or ones that change the direction of
# text, in any of its names or values. Args: manifestFile

_isPlainManifest() {
    # lint-skip-start (jq program)
    jq -se 'length == 1 and ([.[0] | .. | strings, (objects | keys[])]
                             | all(test("[\\p{Cc}\u202a-\u202e\u2066-\u2069]") | not))' "$1" > /dev/null 2>&1
    # lint-skip-end
}

# Shows each restored source's note, if it has one. Args: workDir namesRef

_backupShowNotes() {
    local workDir="$1"
    local -n namesRef_=$2
    local source note line shown=0
    for source in "${namesRef_[@]}"; do
        note="${ callSourceHook "${source}" Note "${workDir}/sources/${source}"; }" ||
            { warn "source ${source}: its note failed"; continue; }
        [[ -n ${note} ]] || continue
        (( shown )) || showHeader "To Finish the Restore"
        shown=1
        show nl bold "${ callSourceHook "${source}" Describe; }" dim "(${source})" nl
        while IFS= read -r line; do show "    " literal "${line}"; done <<< "${note%$'\n'}"
    done
    return 0
}

# Shows where the restored sources say each thing their settings name is (any kind but text), or that none knows.
# Args: namesRef

_backupShowLookups() {
    local -n namesRef_=$1
    local id name kind value source answer found shown=0
    for id in "${_sourceSettingOrder[@]}"; do
        name="${id%%$'\t'*}"
        memberOf "${name}" namesRef_ || continue
        kind="${_sourceSettingKinds[${id}]}"
        value="${_sourceSettingValues[${id}]:-}"
        [[ ${kind} != text && -n ${value} ]] || continue
        found=0
        for source in "${namesRef_[@]}"; do
            answer="${ callSourceHook "${source}" Lookup "${kind}" "${value}"; }" || continue
            [[ -n ${answer} ]] || continue
            (( shown++ )) || echo # apart from the notes
            show "'${value}'" glue ":" "${answer}" "${successCheckMark}"
            found=1
            break
        done
        (( found )) || { (( shown++ )) || echo; warn "No restored source knows where '${value}' (${kind}, for ${name}) is."; }
    done
    return 0
}

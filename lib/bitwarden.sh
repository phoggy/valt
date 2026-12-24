#!/usr/bin/env bash

# Bitwarden vaults, with the Bitwarden CLI (bw): logging in, exporting with attachments, and restoring into an empty
# vault.
# Use via: require 'valt/bitwarden'
#@internal

# ◇ Succeeds, and remembers it, if VALT_BITWARDEN_USE_PARENT_SESSION is set and the BW_SESSION it gives is unlocked: then the
#   vault is not logged in to, nor out of.

useParentVaultSession() {
    _vaultUsingParentSession=0
    if [[ -n ${VALT_BITWARDEN_USE_PARENT_SESSION:-} && -n ${BW_SESSION:-} ]]; then
        if [[ ${ _vaultStatus; } == unlocked ]]; then
            echo "Skipping login, parent session appears valid${_vaultDoneCheck}"
            _vaultUsingParentSession=1
            return 0
        fi
    fi
    return 1
}

# ◇ Succeeds if useParentVaultSession found a parent session to use.

usingParentVaultSession() {
    (( _vaultUsingParentSession ))
}

# ◇ Check that the Bitwarden CLI is installed and up to date, without upgrading to a release less than 14 days old (a
#   supply chain precaution). Stops if it is out of date. Checks once per run.
#
# · ENV VARS
#
#   rayvnTest_SkipBitwardenCliCheck  Test hook: when set, only checks that bw is installed (no Homebrew or GitHub).

checkBitwardenCli() {
    (( _vaultCliChecked )) && return 0
    _vaultCliChecked=1
    if [[ -n ${rayvnTest_SkipBitwardenCliCheck:-} ]]; then
        binaryPath bw "bitwarden client 'bw' not found!" > /dev/null
        return 0
    fi
    local bwPath spinnerId
    bwPath=${ binaryPath bw "bitwarden client 'bw' not found!"; }

    startSpinner spinnerId "Checking Bitwarden CLI version"

    local soakDays=14 daysAgo
    if (( inNix )); then
        local installedVersion
        installedVersion=${ bw --version; }
        if _vaultReleaseDaysAgo "${installedVersion}" daysAgo && (( daysAgo < soakDays )); then
            stopSpinner spinnerId ": ${ show path "${bwPath}" yellow "at ${installedVersion} (Nix, ${daysAgo}d old)"; }"
            echo
            show "Bitwarden CLI ${installedVersion} was released ${daysAgo} day(s) ago."
            show "Soak period (${soakDays} days) has not elapsed — consider waiting before using this build."
            echo
        else
            stopSpinner spinnerId ": ${ show path "${bwPath}" ;} at ${installedVersion} (Nix)${_vaultDoneCheck}"
        fi
    elif command -v brew &> /dev/null; then
        if HOMEBREW_NO_AUTO_UPDATE=1 brew upgrade --dry-run bitwarden-cli 2>&1 | grep -q "already installed"; then
            stopSpinner spinnerId ": ${ show path "${bwPath}" ;} is up to date (via brew) at ${ bw --version; }${_vaultDoneCheck}"
        else
            local latestVersion
            latestVersion=${ brew info --json bitwarden-cli 2> /dev/null | jq -r '.[0].versions.stable'; }
            if [[ -n ${latestVersion} && ${latestVersion} != 'null' ]] && _vaultReleaseDaysAgo "${latestVersion}" daysAgo && (( daysAgo < soakDays )); then
                stopSpinner spinnerId ": ${ show path "${bwPath}" yellow "update available (${daysAgo}d old, ${soakDays}d soak)"; }"
                echo
                show "Bitwarden CLI ${latestVersion} was released ${daysAgo} day(s) ago."
                show "Skipping upgrade: soak period (${soakDays} days) has not elapsed — supply chain protection."
                show "To upgrade now:" blue "HOMEBREW_NO_AUTO_UPDATE=1 brew upgrade bitwarden-cli"
                echo
            else
                stopSpinner spinnerId ": ${ show path "${bwPath}" bold red "is out of date." ;}"
                echo
                echo "Try executing: HOMEBREW_NO_AUTO_UPDATE=1 brew upgrade bitwarden-cli"
                bye
            fi
        fi
    else
        stopSpinner spinnerId ": ${ show path "${bwPath}" ;} at ${ bw --version; }${_vaultDoneCheck}"
    fi
}

# ◇ Log in to and unlock a Bitwarden vault, then sync it, unless a parent session is used (see useParentVaultSession).
#   With BW_CLIENTID and BW_CLIENTSECRET set (an API key), only the master password is asked for; with
#   VALT_BITWARDEN_DEV_PASSWORD set (for development), nothing is. An API key also needs VALT_BITWARDEN_EMAIL, the
#   email address of its account (which the key does not say), to show which vault is unlocked. Shows the server it unlocks the vault at.
#   Remembers the account's email address, for vaultEmail (after a login with credentials, from bw status).
#
# · ARGS
#
#   serverUrl (string)  The Bitwarden server, e.g. https://vault.bitwarden.com.

openVault() {
    local serverUrl="$1"
    if (( ! _vaultUsingParentSession )); then
        local spinnerId vault='vault' _url
        _url="${ show url "${serverUrl}"; }"
        if [[ -n ${BW_CLIENTID:-} ]]; then
            if [[ -z ${VALT_BITWARDEN_EMAIL:-} && -n ${WARDN_CLIENT_EMAIL:-} ]]; then
                warn "WARDN_CLIENT_EMAIL is now VALT_BITWARDEN_EMAIL: set that instead"
                declare -g VALT_BITWARDEN_EMAIL="${WARDN_CLIENT_EMAIL}"
            fi
            [[ -n ${VALT_BITWARDEN_EMAIL:-} ]] ||
                fail "BW_CLIENTID is set, so VALT_BITWARDEN_EMAIL must be set to the email address for the account"
            vault="${ show "vault" bold literal "${VALT_BITWARDEN_EMAIL}"; }"
        fi
        startSpinner spinnerId "Unlocking ${vault} at ${_url}"
        logoutFromVault force # just in case there is an active session
        _vaultLoggedIn=1 # from here on, so that a failed or partial login is logged out of too
        declare -gx BW_SESSION
        local _error
        _error="${ bw config server "${serverUrl}" 2>&1 > /dev/null; }" || # else it would use the server set before
            fail "could not set the Bitwarden server to" url "${serverUrl}" glue error "${_error:+: ${_error}}"
        if [[ -n ${BW_CLIENTID:-} ]]; then
            debug "login with api key"
            bw login --apikey > /dev/null || fail "login with api key failed"
            _vaultUnlock unlock
        else
            debug "login with credentials"
            _vaultUnlock login
        fi
        [[ -n ${BW_SESSION} ]] || fail "unlock failed"
        echo # after the login's prompts
        if [[ -n ${BW_CLIENTID:-} ]]; then
            _vaultEmail="${VALT_BITWARDEN_EMAIL}"
        else
            _vaultStatus > /dev/null # for the email entered at the login prompt
        fi
    fi
    local spinnerId
    startSpinner spinnerId "Syncing vault"
    bw sync > /dev/null || fail
    stopSpinner spinnerId "${_vaultDoneCheck}"
}

# ◇ Log out of the vault, if logged in by openVault (not with a parent session).
#
# · ARGS
#
#   [mode] (string)  'show' to show it; 'exiting' to show it without a spinner, in an exit handler; or 'force' to log
#                    out of any session, even one not opened here.

logoutFromVault() {
    local mode="${1:-}"
    if [[ ${mode} == force ]]; then
        bw logout > /dev/null 2>&1
        unset BW_SESSION
    elif (( _vaultLoggedIn )); then
        local spinnerId
        case ${mode} in # bw takes a few seconds to start
            show) startSpinner spinnerId "Logging out" ;;
            exiting) echo -n "Logging out" ;;
        esac
        bw logout > /dev/null 2>&1
        unset BW_SESSION
        _vaultLoggedIn=0
        case ${mode} in
            show) stopSpinner spinnerId "${_vaultDoneCheck}" ;;
            exiting) echo "${_vaultDoneCheck}" ;;
        esac
    fi
    return 0
}

# ◇ Outputs the megabytes of secure temp storage an export of the unlocked vault needs (see exportVault): about the size
#   of its items, and their attachments, with room to spare. Keeps the list of items for the next exportVault, since
#   each bw command takes a few seconds to start.

vaultExportSizeMb() {
    local items; captureSecret items bw list items || fail "could not list the vault's items"
    _vaultListedItems="${items}" # in this shell: ${ }, which valt calls this with, does not fork
    local attachmentBytes
    attachmentBytes="${ printf '%s' "${items}" | jq '[.[] | .attachments[]? | .size | tonumber] | add // 0'; }"
    echo $(( ( ${#items} * 2 + attachmentBytes ) / 1048576 * 2 + 16 ))
}

# ◇ Export the unlocked vault into a directory: vault.json (bw's JSON export, unencrypted, so the directory must be in
#   secure temp storage), and each attachment as attachments/ITEM_ID/FILE_NAME, the layout restoreVault needs. Not
#   bw's zip export: bw 2026.10.1 (at least) names attachment folders after items rather than their ids, and changes
#   the file names. Items in organizations or in the trash, and their attachments, are not exported (bw export leaves
#   them out), but are counted. Fails if an attachment cannot be downloaded, so that no backup is made without it.
#   Uses the items vaultExportSizeMb listed, if it was called since the last export, rather than listing them again.
#
# · USAGE
#
#   exportVault [-p FUNCTION] dir itemsCountRef attachmentsCountRef organizationCountRef trashedCountRef
#
#   -p FUNCTION                   Instead of a spinner, call FUNCTION with each step, and how far it has got, e.g.
#                                 "downloading attachments 3 of 12" (as the bitwarden source passes sourceProgress,
#                                 since valt shows the spinner for its Collect, holding back the output).
#   dir (dir)                     The directory.
#   itemsCountRef (intRef)        Set to the number of items exported.
#   attachmentsCountRef (intRef)  Set to the number of attachments exported.
#   organizationCountRef (intRef) Set to the number of items left out because they are in organizations.
#   trashedCountRef (intRef)      Set to the number of items left out because they are in the trash.

exportVault() {
    local _vaultProgress='' # seen by the helpers below that show progress
    [[ $1 == -p ]] && { _vaultProgress="$2"; shift 2; }
    local dir="$1"
    local -n _evItemsRef=$2
    local -n _evAttachmentsRef=$3
    local -n _evOrganizationRef=$4
    local -n _evTrashedRef=$5
    local _evItems _evTrash _evSpinnerId _evExpected _evCount=0 # prefixed: plain names could shadow the caller's vars
    if [[ -n ${_vaultListedItems} ]]; then # from vaultExportSizeMb, just before: bw export reads the vault itself
        _evItems="${_vaultListedItems}"
        _vaultListedItems=''
    else
        captureSecret _evItems bw list items || fail "could not list the vault's items"
    fi
    _vaultSpinner _evSpinnerId "Exporting vault"
    bw export --raw --format json > "${dir}/${_vaultFileName}" || fail "could not export the vault"
    mkdir -p "${dir}/${_vaultAttachmentsDirName}" || fail
    downloadVaultAttachments _evItems "${dir}/${_vaultAttachmentsDirName}" _evCount
    _vaultSpinnerDone _evSpinnerId "${_vaultDoneCheck}"
    _evExpected="${ printf '%s' "${_evItems}" |
        jq '[.[] | select(.organizationId == null and .deletedDate == null) | .attachments[]?] | length'; }" || fail
    (( _evCount == _evExpected )) || fail "only ${_evCount} of ${_evExpected} attachments were exported"
    captureSecret _evTrash bw list items --trash || fail "could not list the items in the vault's trash"
    _evTrashedRef="${ printf '%s' "${_evTrash}" | jq 'length'; }" || fail
    _evOrganizationRef="${ printf '%s' "${_evItems}" |
        jq '[.[] | select(.organizationId != null and .deletedDate == null)] | length'; }" || fail
    _evItemsRef="${ jq '.items // [] | length' "${dir}/${_vaultFileName}"; }"
    _evAttachmentsRef=${_evCount}
}

# ◇ Download the attachments of vault items into a directory, as DIR/ITEM_ID/FILE_NAME: the layout that restore
#   expects, with the original file names. Only items that 'bw export' includes are downloaded: those not in an
#   organization or in the trash. Tries each up to 3 times, and fails if it still cannot be downloaded. A second
#   attachment with the same name in an item gets a _2 (_3, ...) suffix before its extension. The vault must be unlocked. Given exportVault's -p, shows how many it has downloaded.
#
# · ARGS
#
#   itemsStrRef (stringRef)  Name of var holding the items, as output by 'bw list items'.
#   dir (dir)                The existing directory to download into.
#   countRef (intRef)        Name of var to receive the number of attachments downloaded.

downloadVaultAttachments() {
    local -n itemsStrRef=$1
    local dir="$2"
    local -n countRef=$3
    local itemId attachmentId fileName itemDir file ids error try n=0
    countRef=0

    # Ids are safe to read as tab separated values, but file names could hold tabs or newlines, so get each separately

    local -a idPairs=()
    mapfile -t idPairs < <(echo "${itemsStrRef}" | jq -r \
        '.[] | select(.organizationId == null and .deletedDate == null) | .id as $id | .attachments[]? | [$id, .id] | @tsv')
    for ids in "${idPairs[@]}"; do
        IFS=$'\t' read -r itemId attachmentId <<< "${ids}"
        (( n++ ))
        [[ -n ${_vaultProgress} ]] && _vaultShowProgress "Downloading attachments" ${n} ${#idPairs[@]} # else a spinner
        fileName="${ echo "${itemsStrRef}" | jq -r --arg item "${itemId}" --arg attachment "${attachmentId}" \
            '.[] | select(.id == $item) | .attachments[] | select(.id == $attachment) | .fileName'; }"
        itemDir="${dir}/${itemId}"
        ensureDir "${itemDir}"
        _vaultUniqueAttachmentPath "${itemDir}" "${fileName//\//_}" file
        for (( try = 1; ; try++ )); do
            error="${ bw get attachment "${attachmentId}" --itemid "${itemId}" --output "${file}" < /dev/null 2>&1 > /dev/null; }" &&
                [[ -f ${file} ]] && break
            debug "could not download attachment ${attachmentId} of item ${itemId} (try ${try}): ${error}"
            rm -f "${file}"
            (( try < 3 )) || _vaultAttachmentFailed itemsStrRef "${itemId}" "${fileName}" "${error}"
            sleep 2
        done
        (( countRef++ ))
    done
}

# ◇ Fail unless the unlocked vault is empty (no items or folders) and not an organization's, saying how to empty it.
#
# · ARGS
#
#   serverUrl (string)  The Bitwarden server, for the advice.

assertVaultEmpty() {
    local serverUrl="$1"
    local spinnerId
    startSpinner spinnerId "Checking vault"
    local vault
    captureSecret vault bw export --raw --format json || fail "could not export the vault to check it"
    [[ ${ printf '%s' "${vault}" | jq '.collections != null'; } == true ]] && fail "Cannot restore to an Organization vault (yet)."
    local items folders
    items="${ printf '%s' "${vault}" | jq '.items // [] | length'; }"
    folders="${ printf '%s' "${vault}" | jq '.folders // [] | length'; }"
    if (( items || folders )); then
        stopSpinner spinnerId ": ${ show red "vault must be empty before restoring to it." ;}"
        echo
        show "If you are" bold italic "not sure" "that you have a current backup, make another one or restore"
        echo "to a new account (with a Premium subscription if you have attachments)."
        echo
        echo "If you choose to empty the target vault:"
        _vaultShowPurgeSteps "${serverUrl}"
        fail "the vault is not empty"
    fi
    stopSpinner spinnerId "${_vaultDoneCheck}"
}

# ◇ Succeeds if restoreVault began importing, but did not finish.

isPartlyRestored() {
    (( _vaultPartlyRestored ))
}

# ◇ If restoreVault began importing, but did not finish, warn that the vault holds only part of the backup, and say how to
#   empty it, since a vault must be empty to restore to. Call when done with the vault, also after a failure.
#
# · ARGS
#
#   serverUrl (string)  The Bitwarden server, for the advice.

warnIfPartlyRestored() {
    isPartlyRestored || return 0
    echo
    warn "The restore did not finish, so the vault may hold only part of the backup. Empty it before you restore again:"
    _vaultShowPurgeSteps "$1"
}

# ◇ Restore an exported vault (see exportVault) into the unlocked, empty vault: import its items and folders, then
#   upload each attachment to its item, then add a note saying what was restored, from where.
#
#   Importing gives the items new ids, so to attach the attachments the old ids are mapped to the new ones: each item
#   with attachments has its name prefixed with its index (e.g. "<valt-12> ") before the import, and is found by it
#   and renamed afterwards. Only items with attachments are, since each bw command takes a few seconds to start.
#   Restoring the original creation and revision dates would mean editing every item, and an edit with any of them
#   fails (https://github.com/bitwarden/clients/issues/13429).
#
# · USAGE
#
#   restoreVault [-p FUNCTION] dir source itemsRef foldersRef attachmentsRef
#
#   -p FUNCTION              Instead of spinners and progress lines, call FUNCTION with each step, and how far it
#                            has got, e.g. "uploading attachments 3 of 12", and output a plain line for each step
#                            done (as the bitwarden source passes sourceProgress, since valt shows the spinner for
#                            its Restore, holding back the output).
#   dir (dir)                The exported vault: vault.json and attachments/. Its import file is written here too.
#   source (string)          Where it came from, for the note, e.g. the backup's file name.
#   itemsRef (intRef)        Set to the number of items restored.
#   foldersRef (intRef)      Set to the number of folders restored.
#   attachmentsRef (intRef)  Set to the number of attachments uploaded.

restoreVault() {
    local _vaultProgress='' # seen by the helpers below that show progress
    [[ $1 == -p ]] && { _vaultProgress="$2"; shift 2; }
    local dir="$1" source="$2"
    local -n _rvItemsRef=$3
    local -n _rvFoldersRef=$4
    local -n _rvAttachmentsRef=$5
    local _rvNewVault _rvItems _rvFolders _rvAttachments=0 _rvSpinnerId # prefixed: see exportVault
    local -a _rvAttachmentItemIds=()
    local -A _rvIdMap=()

    local attachmentsDir="${dir}/${_vaultAttachmentsDirName}"
    local vaultFile="${dir}/${_vaultFileName}" importFile="${dir}/${_vaultImportFileName}"
    _vaultSpinner _rvSpinnerId "Preparing import"
    _rvItems="${ jq '.items // [] | length' "${vaultFile}"; }"
    _rvFolders="${ jq '.folders // [] | length' "${vaultFile}"; }"
    if [[ -d ${attachmentsDir} ]]; then
        _rvAttachments="${ find "${attachmentsDir}" -type f | wc -l | gawk '{print $1}'; }"
        mapfile -t _rvAttachmentItemIds < <(find "${attachmentsDir}" -mindepth 1 -maxdepth 1 -type d -exec basename {} \;)
    fi

    _vaultPrefixNamesWithIndex "${vaultFile}" "${importFile}" _rvAttachmentItemIds

    _vaultNextSpinner _rvSpinnerId "${_vaultDoneCheck}" "Importing ${ plural "${_rvItems}" item; }"
    _vaultPartlyRestored=1 # until done, see warnIfPartlyRestored
    bw import bitwardenjson "${importFile}" > /dev/null || fail "could not import the vault"
    captureSecret _rvNewVault bw export --format json --raw || fail "could not export the imported vault"
    _vaultSpinnerDone _rvSpinnerId "${_vaultDoneCheck}"

    local imported
    imported="${ printf '%s' "${_rvNewVault}" | jq '.items // [] | length'; }"
    (( imported == _rvItems )) || warn "${imported} of the ${_rvItems} items in the backup were imported."
    imported="${ printf '%s' "${_rvNewVault}" | jq '.folders // [] | length'; }"
    (( imported == _rvFolders )) || warn "${imported} of the ${_rvFolders} folders in the backup were imported."

    (( ${#_rvAttachmentItemIds[@]} )) &&
        _vaultRestoreAttachmentItems "${vaultFile}" _rvNewVault _rvAttachmentItemIds _rvIdMap
    local uploaded=0
    (( _rvAttachments > 0 )) && _vaultUploadAttachments "${attachmentsDir}" _rvIdMap "${_rvAttachments}" uploaded

    _vaultSpinner _rvSpinnerId "Adding restore note"
    _vaultAddNote "${source}" "${_rvItems}" "${_rvFolders}" "${uploaded}"
    _vaultSpinnerDone _rvSpinnerId "${_vaultDoneCheck}"
    _vaultPartlyRestored=0

    _vaultRememberFolders "${_rvNewVault}"
    _rvItemsRef=${_rvItems}
    _rvFoldersRef=${_rvFolders}
    _rvAttachmentsRef=${uploaded}
}

# ◇ Outputs where an item named NAME is in the vault last restored (see restoreVault): 'in the restored vault', and the
#   folder it is in, if any, e.g. 'in the restored vault, in the folder Recovery'. Returns 1 if it has no item of that
#   name. Shows no secret: only names.
#
# · ARGS
#
#   name (string)  The item's name.

restoredVaultItemFolder() {
    [[ -v _vaultItemFolders[$1] ]] || return 1
    local folders="${_vaultItemFolders[$1]}" # newline separated: items can share a name
    local -a list=()
    mapfile -t list <<< "${folders}"
    local folder text='' noFolder=0 folderCount=0
    for folder in "${list[@]}"; do
        if [[ -z ${folder} ]]; then
            noFolder=1
        else
            text+="${text:+, }${folder}"
            (( folderCount++ ))
        fi
    done
    if [[ -n ${text} ]]; then
        text="in the ${ plural -n ${folderCount} folder; } ${text}"
        (( noFolder )) && text+=", and not in a folder"
        echo "in the restored vault, ${text}"
    else
        echo "in the restored vault"
    fi
}

# ◇ Outputs the name of the note restoreVault adds to the vault.

restoreNoteName() {
    echo "${_vaultRestoreNoteName}"
}

# ◇ Outputs the email address of the account whose vault openVault (or useParentVaultSession) opened, or nothing if
#   that is not known.

vaultEmail() {
    echo "${_vaultEmail}"
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'valt/bitwarden' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

# The vault, unencrypted, must never be written outside secure temp storage. So what holds it, or an item of it, is
# captured with captureSecret, not ${ }, and piped to jq, not given it as a here-string: bash 5.3 keeps what ${ }
# captures in a file in TMPDIR (on macOS, where that is on disk), and here-strings of 64 KB or more too.

_init_valt_bitwarden() {
    require 'rayvn/spinner'
    declare -gr _vaultFileName='vault.json'
    declare -gr _vaultImportFileName='import-vault.json'
    declare -gr _vaultAttachmentsDirName='attachments'
    declare -gr _vaultRestoreNoteName='🔥 Restored Vault'
    declare -gr _vaultDoneCheck=". ${successCheckMark}"
    declare -gi _vaultUsingParentSession=0
    declare -gi _vaultLoggedIn=0
    declare -gi _vaultCliChecked=0
    declare -gi _vaultPartlyRestored=0 # 1 from when restoreVault starts to import until it is done
    declare -g _vaultProgress='' # exportVault and restoreVault -p set a local of this name, which their helpers see
    declare -gA _vaultItemFolders=() # item name → its folder's name, in the vault last restored
    declare -g _vaultListedItems=''  # the items vaultExportSizeMb listed, for exportVault to use once
    declare -g _vaultProgressSpinner='' # the spinner of _vaultShowProgress, while it runs
    declare -g _vaultEmail='' # the email address of the opened vault's account, see vaultEmail
}

# Shows how to empty a vault. Args: serverUrl

_vaultShowPurgeSteps() {
    echo
    show "  1. In a browser, login at" url "$1" "."
    show "  2. In the left pane, under" bold "Settings" ", click" bold "My Account" "."
    show "  3. In the" red "Danger zone" "section, click" red "Purge vault" "."
    show "  4. In the popup, enter your master password and click" red "Purge vault" "."
    echo
}

# Outputs the vault's status (e.g. unlocked), and remembers the email address of its account for vaultEmail. Called
# with ${ }, which runs in this shell, so the email is kept.

_vaultStatus() {
    local status; status="${ bw status; }" || return 1
    _vaultEmail="${ jq -r '.userEmail // ""' <<< "${status}"; }"
    jq -r '.status' <<< "${status}"
}

# Sets BW_SESSION from 'bw login' or 'bw unlock' (command), with VALT_BITWARDEN_DEV_PASSWORD if set, else asking (up to 3 tries).

_vaultUnlock() {
    local command=$1
    declare -g BW_SESSION=
    if [[ -n ${VALT_BITWARDEN_DEV_PASSWORD:-} ]]; then
        debug "dev password ${command}"
        [[ ${command} == login ]] && stopSpinner spinnerId ". Credentials required..."
        local -a unlock=(bw "${command}" --raw --passwordenv VALT_BITWARDEN_DEV_PASSWORD)
        captureSecret BW_SESSION assertCommand --error "Failed to ${command} vault" "${unlock[@]}" || fail
        [[ ${command} == unlock ]] && stopSpinner spinnerId "${_vaultDoneCheck}"
    else
        stopSpinner spinnerId ". Credentials required..."
        debug "credentials ${command}"
        local try
        for try in 1 2 3; do
            captureSecret BW_SESSION bw "${command}" --raw && break
        done
    fi
}

# Sets daysRef to the days since a bitwarden-cli version was published on GitHub; returns 1 if that is not known.

_vaultReleaseDaysAgo() {
    local version="$1"
    local -n daysRef=$2
    local json releasedAt releaseEpoch nowEpoch
    json=${ curl -sf --max-time 10 -H 'Accept: application/vnd.github.v3+json' \
        "https://api.github.com/repos/bitwarden/clients/releases/tags/cli-v${version}"; } || return 1
    releasedAt=${ printf '%s' "${json}" | jq -r '.published_at'; }
    [[ -n ${releasedAt} && ${releasedAt} != 'null' ]] || return 1
    if (( onMacOS )); then
        releaseEpoch=${ date -juf '%Y-%m-%dT%H:%M:%SZ' "${releasedAt}" '+%s'; } || return 1
    else
        releaseEpoch=${ date -d "${releasedAt}" '+%s'; } || return 1
    fi
    nowEpoch=${ date -u '+%s'; }
    daysRef=$(( (nowEpoch - releaseEpoch) / 86400 ))
}

# Fails, saying which attachment could not be downloaded, and why. Args: itemsStrRef itemId fileName error

_vaultAttachmentFailed() {
    local -n _vafItemsRef=$1
    local itemId="$2" fileName="$3" error="$4" itemName
    itemName="${ printf '%s' "${_vafItemsRef}" | jq -r --arg id "${itemId}" '.[] | select(.id == $id) | .name'; }"
    fail "could not download the attachment" bold literal "${fileName}" error "of the item" bold literal "${itemName}" \
        error "after 3 tries, so no backup was made${error:+: ${error}}." nl \
        "If it cannot be downloaded in Bitwarden's web vault either, delete it there, then back up again."
}

# Sets the named var to the path for an attachment file in an item's directory: DIR/NAME, or if that exists
# DIR/BASE_2.EXT (_3, ...), where EXT is the part after the last dot (none for a name like .profile).

_vaultUniqueAttachmentPath() {
    local dir="$1" name="$2"
    local -n pathRef=$3
    local base="${name}" ext=''
    [[ ${name} == ?*.* ]] && { base="${name%.*}"; ext=".${name##*.}"; }
    local n=1
    pathRef="${dir}/${name}"
    while [[ -e ${pathRef} ]]; do
        (( n++ ))
        pathRef="${dir}/${base}_${n}${ext}"
    done
}

_vaultNextSpinner() {
    local idVarName=$1 replacement="$2" message="$3"
    _vaultSpinnerDone "${idVarName}" "${replacement}"
    _vaultSpinner "${idVarName}" "${message}"
}

# Start and stop a spinner (see startSpinner and stopSpinner); or, given a progress function (_vaultProgress, from
# exportVault or restoreVault -p), call it with the message instead. Args: idVarName message, and idVarName replacement

_vaultSpinner() {
    if [[ -n ${_vaultProgress} ]]; then
        "${_vaultProgress}" "${2,}" # after its caller's label, e.g. "Restoring Bitwarden vault: importing 3 items"
    else
        startSpinner "$@"
    fi
}

_vaultSpinnerDone() {
    [[ -n ${_vaultProgress} ]] || stopSpinner "$@"
}

# Shows "label: count of total" with a spinner, updating its label (see updateSpinner), until _vaultEndProgress. Given a
# progress function (see _vaultSpinner), calls it with that instead.

_vaultShowProgress() {
    local label="$1" count=$2 total=$3
    [[ -n ${_vaultProgress} ]] && { "${_vaultProgress}" "${label,} ${count} of ${total}"; return 0; }
    if [[ -n ${_vaultProgressSpinner} ]]; then
        updateSpinner _vaultProgressSpinner "${label}: ${count} of ${total}"
    else
        startSpinner _vaultProgressSpinner "${label}: ${count} of ${total}"
    fi
}

# Ends the progress line with text, e.g. "Uploaded 3 attachments. ✔". Given a progress function, outputs the text
# without its check mark (the caller shows it) instead.

_vaultEndProgress() {
    [[ -n ${_vaultProgress} ]] && { echo "${1%"${_vaultDoneCheck}"}"; return 0; }
    if [[ -n ${_vaultProgressSpinner} ]]; then
        updateSpinner _vaultProgressSpinner "${1%"${_vaultDoneCheck}"}"
        stopSpinner _vaultProgressSpinner "${_vaultDoneCheck}" # from the space after the label
        _vaultProgressSpinner=''
    else
        echo "$1"
    fi
}

# Stops the progress spinner, if any, leaving its line as it is, e.g. to warn below it; the next _vaultShowProgress
# starts another.

_vaultPauseProgress() {
    [[ -n ${_vaultProgressSpinner} ]] || return 0
    stopSpinner _vaultProgressSpinner
    _vaultProgressSpinner=''
}

# Encodes JSON on stdin for bw create/edit. The same as 'bw encode', which only base64 encodes its input, without
# the few seconds it takes to start bw. GNU base64 wraps lines, so newlines are removed.

_vaultEncode() {
    base64 | tr -d '\n'
}

# Writes the file to import: the vault, with the names of the items with the given ids prefixed with their index (see
# restoreVault). Args: vaultFile importFile idsRef

_vaultPrefixNamesWithIndex() {
    local _vpVaultFile="$1" _vpImportFile="$2"
    local -n _vpIdsRef=$3
    if (( ! ${#_vpIdsRef[@]} )); then
        cp "${_vpVaultFile}" "${_vpImportFile}" || fail
        return 0
    fi
    local _vpIds; _vpIds="${ printf '%s\n' "${_vpIdsRef[@]}" | jq -R . | jq -sc .; }" || fail
    jq --argjson ids "${_vpIds}" \
        '.items |= [range(length) as $i | .[$i] | if (.id | IN($ids[])) then .name = "<valt-\($i)> " + .name else . end]' \
        "${_vpVaultFile}" > "${_vpImportFile}" || fail
}

# Gives the restored items with attachments their names back, and sets the named map to their new ids, by their ids in
# the backup. Args: vaultFile newVaultRef idsRef idMapRef

_vaultRestoreAttachmentItems() {
    local _vrVaultFile="$1"
    local -n _vrNewVaultRef=$2
    local -n _vrIdsRef=$3
    local -n _vrIdMapRef=$4
    local _vrTotal=${#_vrIdsRef[@]} _vrCount=0
    local _vrOldId _vrIndex _vrNewItem _vrNewId _vrIndexedName _vrName
    for _vrOldId in "${_vrIdsRef[@]}"; do
        (( _vrCount++ ))
        _vaultShowProgress "Preparing items for attachments" ${_vrCount} ${_vrTotal}
        _vrIndex="${ jq -r --arg id "${_vrOldId}" '.items | map(.id) | index($id) // empty' "${_vrVaultFile}"; }"
        if [[ -z ${_vrIndex} ]]; then
            _vaultPauseProgress
            warn "Attachments in the backup for item ${_vrOldId} are skipped: the item is not in the backup."
            continue
        fi
        captureSecret _vrNewItem jq -c --arg index "${_vrIndex}" \
            '.items[] | select(.name | startswith("<valt-" + $index + "> "))' < <(printf '%s' "${_vrNewVaultRef}")
        _vrNewId="${ printf '%s' "${_vrNewItem}" | jq -r '.id'; }"
        [[ -n ${_vrNewId} ]] || fail "could not find the restored item for ${_vrOldId}"
        _vrIdMapRef["${_vrOldId}"]="${_vrNewId}"

        _vrIndexedName="${ printf '%s' "${_vrNewItem}" | jq -r '.name'; }"
        _vrName="${_vrIndexedName#\<valt-${_vrIndex}\> }"
        printf '%s' "${_vrNewItem}" | jq -c --arg name "${_vrName}" '.name=$name' | _vaultEncode | bw edit item "${_vrNewId}" > /dev/null ||
            fail "could not update item ${_vrNewId}"
    done
    _vaultEndProgress "Prepared ${ plural ${_vrTotal} item; } for attachments${_vaultDoneCheck}"
}

# Uploads each attachment to its new item. Args: attachmentsDir idMapRef backupCount uploadedRef

_vaultUploadAttachments() {
    local attachmentsDir="$1"
    local -n _vuIdMapRef=$2
    local _vuBackupCount=$3 # all the attachments in the backup, including any for items that were not restored
    local -n _vuUploadedRef=$4
    local _vuOldId _vuFile _vuI
    local -a _vuFiles=()
    _vuUploadedRef=0

    # Collect the files with find rather than a glob, which would skip names starting with '.'

    for _vuOldId in "${!_vuIdMapRef[@]}"; do
        while IFS= read -r -d '' _vuFile; do
            _vuFiles+=("${_vuOldId}" "${_vuFile}")
        done < <(find "${attachmentsDir}/${_vuOldId}" -mindepth 1 -maxdepth 1 -type f -print0)
    done
    local _vuTotal=$(( ${#_vuFiles[@]} / 2 ))
    for (( _vuI = 0; _vuI < ${#_vuFiles[@]}; _vuI += 2 )); do
        _vuOldId="${_vuFiles[${_vuI}]}"
        _vuFile="${_vuFiles[$(( _vuI + 1 ))]}"
        _vaultShowProgress "Uploading attachments" $(( _vuUploadedRef + 1 )) ${_vuTotal}
        bw create attachment --file "${_vuFile}" --itemid "${_vuIdMapRef[${_vuOldId}]}" > /dev/null ||
            fail "could not upload" path "${_vuFile##*/}"
        (( _vuUploadedRef++ ))
    done
    if (( _vuUploadedRef < _vuBackupCount )); then
        _vaultPauseProgress
        warn "Only ${_vuUploadedRef} of the ${_vuBackupCount} attachments in the backup were uploaded."
    fi
    (( _vuUploadedRef )) && _vaultEndProgress "Uploaded ${ plural ${_vuUploadedRef} attachment; }${_vaultDoneCheck}"
    return 0
}

# Adds a note to the vault saying what was restored, from where. Args: source items folders attachments

_vaultAddNote() {
    local source="$1" items=$2 folders=$3 attachments=$4
    local note
    printf -v note 'Restored on %s\n\n%s, %s, %s from %s\n' "${ date; }" "${ plural "${items}" item; }" \
        "${ plural "${folders}" folder; }" "${ plural "${attachments}" attachment; }" "${source}"
    local template; template=${ bw get template item; } || fail
    jq -c --arg name "${_vaultRestoreNoteName}" --arg note "${note}" \
        '.type=2 | .secureNote.type=0 | .name=$name | .notes=$note' <<< "${template}" | _vaultEncode |
        bw create item > /dev/null || fail "could not add the restore note"
}

# Remembers each restored item's folder (by name), for restoredVaultItemFolder. Args: exportedVault

_vaultRememberFolders() {
    _vaultItemFolders=()
    local name folder
    while IFS= read -r -d '' name && IFS= read -r -d '' folder; do
        [[ -n ${name} ]] || continue
        if [[ -v _vaultItemFolders[${name}] ]]; then
            _vaultItemFolders[${name}]+=$'\n'"${folder}"
        else
            _vaultItemFolders[${name}]="${folder}"
        fi
    done < <(printf '%s' "$1" | jq -j '(.folders // [] | map({(.id): .name}) | add // {}) as $f
                    | .items[]? | (.name | sub("^<valt-[0-9]+> "; "")), "\u0000", ($f[.folderId // ""] // ""), "\u0000"')
    # NUL separated, as is (not @tsv, which would escape backslashes); without the prefix that items with attachments
    # still have in this export (see _vaultPrefixNamesWithIndex)
}

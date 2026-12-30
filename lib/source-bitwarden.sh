#!/usr/bin/env bash

# The bitwarden backup source (see Backup sources in valt/source): a Bitwarden vault, with its attachments, exported
# with the Bitwarden CLI (bw) during each backup, and restored into an empty vault. A live source. It was wardn's,
# wardn/bitwarden, which still names it (see Backup sources).
#
# The server is its server setting, asked for once; a restore uses the server the backup was made from, unless
# VALT_BITWARDEN_SERVER names another. Its Lookup finds where a vault item another source's setting names (kind
# vault-item) is in the restored vault.
# Use via: valt backup bitwarden
#@internal

# ◇ The bitwarden source's Requires hook: the Bitwarden CLI, which Nix can build only on Linux.

sourceBitwardenRequires() {
    sourceRequirement bw 'the Bitwarden CLI' --brew bitwarden-cli --nix bitwarden-cli --nix-os linux \
        --url https://bitwarden.com/help/cli/
}

# ◇ The bitwarden source's Describe hook: what it backs up.

sourceBitwardenDescribe() {
    echo "Bitwarden vault"
}

# ◇ The bitwarden source's Settings hook: the server, e.g. https://vault.bitwarden.com.

sourceBitwardenSettings() {
    sourceSetting server text "Which Bitwarden server is your vault on?" \
        --choice https://vault.bitwarden.com 'Bitwarden cloud, US' \
        --choice https://vault.bitwarden.eu 'Bitwarden cloud, EU' \
        --other 'Your own server'
}

# ◇ The bitwarden source's Open hook: logs in to and unlocks the vault; on restore, on the server the backup came from,
#   and checks that the vault is empty. If someone else made the backup, asks before logging in to a server that it names.
#   Then says which vault it will export, or restore into: by its account's email address, if known (see vaultEmail).
#
# · ARGS
#
#   mode (string)  backup or restore.
#   [part] (dir)   Its part of the backup, on restore.

sourceBitwardenOpen() {
    local mode="$1"
    usingParentVaultSession || useParentVaultSession || checkBitwardenCli
    local server; server="${ _bitwardenServer "${mode}"; }"
    if [[ ${mode} == restore && -z ${ _bitwardenServerOverride; } ]]; then
        _assertTheirServer "${server}"
        show "Restoring to" url "${server}" glue \
            ", the Bitwarden server the backup was made from" nl "(set VALT_BITWARDEN_SERVER for another)."
        usingParentVaultSession || _confirmTheirServer "${server}"
    fi
    openVault "${server}"
    local email; email="${ vaultEmail; }"
    local -a vault=("The vault at") # or, if its account's email is known, "The EMAIL vault at"
    [[ -n ${email} ]] && vault=("The" bold literal "${email}" "vault at")
    if [[ ${mode} == restore ]]; then
        assertVaultEmpty "${server}"
        show "${vault[@]}" url "${server}" "is empty, so the backup will be restored into it."
    else
        show "${vault[@]}" url "${server}" "will be backed up, with its attachments."
    fi
    return 0
}

# ◇ The bitwarden source's Size hook: the megabytes the vault's export needs.

sourceBitwardenSize() {
    vaultExportSizeMb
}

# ◇ The bitwarden source's Collect hook: exports the vault and its attachments, showing each step and how far it has
#   got (see sourceProgress), and records how many and the server.
#
# · ARGS
#
#   dir (dir)  Where to put its data.

sourceBitwardenCollect() {
    local dir="$1" items attachments organizationItems trashedItems
    exportVault -p sourceProgress "${dir}" items attachments organizationItems trashedItems # valt shows the spinner
    sourceEntry -n items "${items}"
    sourceEntry -n attachments "${attachments}"
    sourceEntry server "${ _bitwardenServer backup; }"
    local summary; summary="${ plural "${items}" item; }, ${ plural "${attachments}" attachment; }"
    local -a omitted=()
    (( organizationItems )) && omitted+=("${ plural "${organizationItems}" item; } in organizations")
    (( trashedItems )) && omitted+=("${ plural "${trashedItems}" item; } in the trash")
    (( ${#omitted[@]} )) && summary+=" (not backed up: ${omitted[0]}${omitted[1]:+, ${omitted[1]}})"
    sourceSummary "${summary}"
}

# ◇ The bitwarden source's Restore hook: imports the vault's items and folders, and uploads its attachments, showing
#   each step and how far it has got (see sourceProgress).
#
# · ARGS
#
#   part (dir)  Its part of the backup.

sourceBitwardenRestore() {
    local part="$1" items folders attachments
    restoreVault -p sourceProgress "${part}" "${ sourceBackupName; }" items folders attachments # valt shows the spinner
    local summary; summary="${ plural "${items}" item; }, ${ plural "${folders}" folder; }"
    summary+=", ${ plural "${attachments}" attachment; }, to ${ _bitwardenServer restore; }"
    sourceSummary "${summary}"
}

# ◇ The bitwarden source's Note hook: where the restore's note is, and that logging in again may be needed.
#
# · ARGS
#
#   part (dir)  Its part of the backup.

sourceBitwardenNote() {
    echo "A note named '${ restoreNoteName; }' was added to the vault, with details of the restore."
    show "You" italic "may" "need to log out and in again to see all the restored items and attachments."
}

# ◇ The bitwarden source's Lookup hook: for a vault-item, where the item of that name is in the restored vault.
#
# · ARGS
#
#   kind (string)   What is looked up, e.g. vault-item.
#   value (string)  Its name.

sourceBitwardenLookup() {
    [[ $1 == vault-item ]] || return 1
    restoredVaultItemFolder "$2"
}

# ◇ The bitwarden source's Close hook: logs out of the vault, unless it used a parent session; after a restore that did
#   not finish, first says that the vault must be emptied.
#
# · ARGS
#
#   mode (string)      backup or restore.
#   [exiting] (string) 'exiting' if valt is exiting early, when no spinner can be shown.

sourceBitwardenClose() {
    isPartlyRestored && ( warnIfPartlyRestored "${ _bitwardenServer restore; }" ) # must not keep it from logging out
    logoutFromVault "${2:-show}"
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'valt/source-bitwarden' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_valt_source-bitwarden() {
    require 'valt/source' 'valt/bitwarden'
}

# If someone else made the backup, fails unless the server it names is a plain URL: it must not be able to pass for another
# one, e.g. with control characters, letters that look the same, or a user name (https://bitwarden.com@example.com).
# Args: server

_assertTheirServer() {
    [[ ${ sourceSignerFile; } != "${ sourceKeyFile; }" ]] || return 0
    local plain='^https?://([A-Za-z0-9._-]+|\[[0-9A-Fa-f:.]+\])(:[0-9]+)?(/[A-Za-z0-9._~/-]*)?$'
    [[ $1 != *[^[:ascii:]]* && $1 != *[[:cntrl:]]* && $1 =~ ${plain} ]] ||
        fail "the backup, which someone else made, names a Bitwarden server that is not a plain URL, so it will not be used:" \
            literal "${ printf '%q' "$1"; }" nl "Set VALT_BITWARDEN_SERVER to the server to restore to."
}

# If someone else made the backup, asks whether to log in to the server it names, as it would be given the user's login,
# and stops unless told to. Args: server

_confirmTheirServer() {
    [[ ${ sourceSignerFile; } != "${ sourceKeyFile; }" ]] || return 0
    (( isInteractive )) || fail "the backup, which someone else made, chose that server." nl \
        "If you trust it with your login, set VALT_BITWARDEN_SERVER to it."
    local server="$1"
    warn "Whoever made the backup chose that server. It will be given your Bitwarden login."
    local choice
    confirm "Log in to ${server}?" no yes choice false 600 || fail "stopped: nothing was restored"
    (( choice == 1 )) || fail "stopped: nothing was restored"
}

# Outputs the server to restore to instead of the backup's, if any: VALT_BITWARDEN_SERVER, or WARDN_SERVER_URL as it
# was named before (with a warning).

_bitwardenServerOverride() {
    if [[ -n ${VALT_BITWARDEN_SERVER:-} ]]; then
        echo "${VALT_BITWARDEN_SERVER}"
    elif [[ -n ${WARDN_SERVER_URL:-} ]]; then
        warn "WARDN_SERVER_URL is now VALT_BITWARDEN_SERVER (for a restore), or the bitwarden source's server setting"
        echo "${WARDN_SERVER_URL}"
    fi
}

# Outputs the server: on backup, the server setting; on restore, VALT_BITWARDEN_SERVER, else the one the backup was
# made from. Args: mode

_bitwardenServer() {
    if [[ $1 == backup ]]; then
        sourceSettingValue server
    else
        local override; override="${ _bitwardenServerOverride; }"
        if [[ -n ${override} ]]; then
            echo "${override}"
        else
            sourceEntryValue server # every backup this source makes records it
        fi
    fi
}

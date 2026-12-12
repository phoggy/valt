#!/usr/bin/env bash

# valt's settings, kept in valt.conf in the valt config directory and shown and changed with 'valt config' (see
# defineSetting in rayvn/config): the default key, the backup preferences, and the backup sources' settings.
# Use via: require 'valt/settings'
#@internal

# ◇ Output the name for a new key when none is given: the user name, so that keys (above all public keys, which are
#   shared) are told apart by whose they are, e.g. alex.key and alex.pub. Outputs nothing, and fails, if the user
#   name is a generic one, such as root, admin or ubuntu, or not usable as a file name.

defaultValtKeyName() {
    local name="${USER:-}"
    case ${name,,} in
        '' | root | admin | administrator | user | guest | ubuntu | debian | centos | fedora | ec2-user | pi | vagrant) return 1 ;;
    esac
    [[ ${name} =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || return 1
    echo "${name}"
}

# ◇ Outputs the name of a backup source's setting (see 'valt config'): NAME:KEY for one of valt's sources, e.g.
#   bitwarden:server, else PROJECT/NAME:KEY, as sources are named (see sourceFullName in valt/source). In valt.conf,
#   they are kept in the sources array, e.g. declare -A sources=([bitwarden:server]=...).
#
# · ARGS
#
#   source (string)  The source's full name, PROJECT/NAME, e.g. valt/bitwarden.
#   key (string)     The setting's key, e.g. server.

valtSourceSettingName() {
    echo "${1#valt/}:$2"
}

# ◇ Moves the backup sources' settings from sources.json, where valt 0.6 kept them, into valt.conf (see
#   valtSourceSettingName), once, then removes sources.json; and renames those saved in valt.conf by an older valt,
#   e.g. valt/2fas.passwordItem or wardn/bitwarden.server. Does nothing if there are none.

migrateValtSourceSettings() {
    local confFile; confFile="${ configDirPath -p valt "${_valtConfigFileName}"; }"
    local jsonFile; jsonFile="${ configDirPath -p valt "${_valtOldSourceSettingsFileName}"; }"
    local entry source key value name
    if [[ -f ${jsonFile} ]]; then
        local -a entries=()
        mapfile -t entries < <(jq -r 'to_entries[] | .key as $s | .value | to_entries[] | [$s, .key, .value] | @tsv' \
            "${jsonFile}") || fail "could not read" path "${jsonFile}"
        for entry in "${entries[@]}"; do
            IFS=$'\t' read -r source key value <<< "${entry}"
            _valtSourceNow "${source}" source
            name="${ valtSourceSettingName "${source}" "${key}"; }"
            [[ -n ${ configValue -p valt "${name}"; } ]] || setConfigValue -p valt "${name}" "${value}"
        done
        rm -f "${jsonFile}" || fail "could not remove" path "${jsonFile}"
        show "Moved the backup sources' settings from" path "${jsonFile}" "to" path "${confFile}" \
            glue "; see" bold "valt config" glue "."
    fi

    local -a keys=()
    local renamed=0
    configGroupKeys -p valt sources keys
    for entry in "${keys[@]}"; do
        [[ ${entry} == *:* ]] && continue # named as it should be
        source="${entry%.*}" key="${entry##*.}"
        [[ ${source} == */* ]] || source="valt/${source}"
        _valtSourceNow "${source}" source
        name="${ valtSourceSettingName "${source}" "${key}"; }"
        value="${ configValue -p valt "sources.${entry}"; }"
        [[ -n ${ configValue -p valt "${name}"; } ]] || setConfigValue -p valt "${name}" "${value}"
        unsetConfigValue -p valt "sources.${entry}"
        renamed=1
    done
    (( renamed )) && show "Renamed the backup sources' settings in" path "${confFile}" "to their names now; see" \
        bold "valt config" glue "."
    return 0
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'valt/settings' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_valt_settings() {
    require 'rayvn/config'
    declare -gr _valtConfigFileName='valt.conf'
    declare -gr _valtOldSourceSettingsFileName='sources.json'

    # Sources that moved to valt, by their old full name, so that their old name still works (see valt/source)
    declare -gAr _valtMovedSources=(['wardn/bitwarden']='valt/bitwarden')

    local keyName; keyName="${ defaultValtKeyName || echo valt; }"
    local keyFile; keyFile="${ configDirPath -p valt; }/${keyName}.key"
    keyFile="${keyFile/#${HOME}\//\~/}"

    defineSetting -p valt defaultKeyFile path "The private key file used when no key is given (see 'valt default-key')." \
        --default "${keyFile}" --env VALT_KEY_FILE
    defineSetting -p valt backupSources list "The sources 'valt backup' backs up when none are named (see 'valt sources')." \
        --env VALT_BACKUP_SOURCES --ask "Which sources should 'valt backup' back up, e.g. bitwarden 2fas (see 'valt sources')?"
    defineSetting -p valt backupDir path "The directory 'valt backup' writes backups to when -o is not given." \
        --env VALT_BACKUP_DIR --ask "Which directory should 'valt backup' write backups to?"
    defineSetting -p valt backupName text "The backup file name prefix 'valt backup' uses when -n is not given." \
        --default backup --env VALT_BACKUP_NAME
    defineSetting -p valt snapshotMaxAge number "The age in days after which a backup warns that a kept export, e.g. of 2FAS tokens, is old." \
        --default 90 --env VALT_SNAPSHOT_MAX_AGE
    defineSetting -p valt paperKeyReminders bool "Whether valt reminds you to print and store your paper key." \
        --default true
    defineSetting -p valt 'sources.*' text "The backup sources' settings, as NAME:KEY (PROJECT/NAME:KEY for another project's source), asked for when a backup first needs them." --bare
}

# Sets the named var to a source's full name now, from a name it had before moving to valt (see _valtMovedSources), or
# as it is. Args: name resultVar

_valtSourceNow() {
    local -n _vsnResultRef=$2
    if [[ -v _valtMovedSources[$1] ]]; then
        _vsnResultRef="${_valtMovedSources[$1]}"
    else
        _vsnResultRef="$1"
    fi
}

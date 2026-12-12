#!/usr/bin/env bash

# 'valt config' and valt's settings (valt/settings): listing and changing them, moving the backup sources' settings
# from sources.json into valt.conf, and what a backup does without its settings and a terminal. valt runs with a temp
# HOME, so the real valt config is never read or changed.

main() {
    init "$@"

    testListsSettings
    testSetGetAndRemove
    testRefusesBadValue
    testMovesSourceSettings
    testRenamesOldSourceSettings
    testListsOtherProjectsSources
    testBackupWithoutSettingsAndTerminal
    testEnvOverridesInList

    return 0
}

init() {
    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done
    unset VALT_KEY_FILE VALT_BACKUP_SOURCES VALT_BACKUP_DIR VALT_BACKUP_NAME VALT_SNAPSHOT_MAX_AGE # yours must not be used
    makeSourceProject
}

# Makes a throwaway rayvn project, notekeeper, with a source, notes, that has a setting; and puts its command on the PATH.

makeSourceProject() {
    local root; root="${ makeTempDir; }/notekeeper"
    mkdir -p "${root}/bin" "${root}/lib" || fail
    printf '#!/usr/bin/env bash\n' > "${root}/bin/notekeeper" && chmod +x "${root}/bin/notekeeper" || fail
    printf "projectName='notekeeper'\nprojectVersion='1.0.0'\n" > "${root}/rayvn.pkg" || fail
    local hook
    {
        echo 'sourceNotesDescribe() { echo "Notes"; }'
        echo 'sourceNotesSettings() { sourceSetting dir text "Which directory holds your notes?"; }'
        for hook in Requires Open Size Collect Restore Note Lookup Close; do echo "sourceNotes${hook}() { :; }"; done
    } > "${root}/lib/source-notes.sh" || fail
    PATH="${root}/bin:${PATH}"
}

# Sets the named var to a new temp HOME, with a valt config directory.

newHome() {
    local -n _nhRef=$1
    _nhRef="${ makeTempDir; }"
    mkdir -p "${_nhRef}/.config/valt" || fail
}

# Runs valt with HOME as given, without a terminal, with its output and errors.

valtIn() {
    local home="$1"; shift
    env HOME="${home}" USER=alex valt "$@" < /dev/null 2>&1
}

testListsSettings() {
    local home; newHome home
    local output; output="${ valtIn "${home}" config; }" || fail "valt config failed: ${output}"
    assertContains 'valt config (in ~/.config/valt/valt.conf)' "${output}"
    assertContains 'defaultKeyFile = ~/.config/valt/alex.key (default; VALT_KEY_FILE overrides)' "${output}"
    assertContains 'backupSources (not set; VALT_BACKUP_SOURCES overrides)' "${output}"
    assertContains 'backupName = backup (default; VALT_BACKUP_NAME overrides)' "${output}"
    assertContains 'snapshotMaxAge = 90 (default; VALT_SNAPSHOT_MAX_AGE overrides)' "${output}"
    assertContains 'paperKeyReminders = true (default)' "${output}"
    assertContains $'    Bitwarden vault (bitwarden)\n\n      Which Bitwarden server is your vault on?' "${output}" # under a heading
    assertContains 'bitwarden:server (not set)' "${output}" # the sources' settings, before they are set
    assertContains '2fas:passwordItem (not set)' "${output}"
}

testSetGetAndRemove() {
    local home; newHome home
    local conf="${home}/.config/valt/valt.conf"
    valtIn "${home}" config backupSources bitwarden 2fas > /dev/null || fail "setting a list failed"
    assertEqual $'bitwarden\n2fas' "${ valtIn "${home}" config backupSources; }" "a list must be output one word per line"
    assertInFile '^backupSources=(bitwarden 2fas)$' "${conf}"
    valtIn "${home}" config paperKeyReminders no > /dev/null || fail "setting a bool failed"
    assertEqual false "${ valtIn "${home}" config paperKeyReminders; }"
    valtIn "${home}" config --unset paperKeyReminders > /dev/null || fail "--unset failed"
    assertEqual true "${ valtIn "${home}" config paperKeyReminders; }" "the default must apply once removed"
    valtIn "${home}" config backupSources '' > /dev/null || fail "an empty value failed"
    assertFileDoesNotExist "${conf}" # nothing is left in it
}

testRefusesBadValue() {
    local home; newHome home
    local output; output="${ valtIn "${home}" config snapshotMaxAge soon; }" && fail "a number setting must refuse 'soon'"
    assertContains "not a valid number: 'soon'" "${output}"
    assertFileDoesNotExist "${home}/.config/valt/valt.conf"
}

testMovesSourceSettings() {
    local home; newHome home
    local json="${home}/.config/valt/sources.json"
    echo '{"valt/2fas": {"passwordItem": "2FAS export"}, "wardn/bitwarden": {"server": "https://vault.bitwarden.eu"}}' \
        > "${json}"
    local output; output="${ valtIn "${home}" config; }" || fail "valt config failed: ${output}"
    assertContains "Moved the backup sources' settings from" "${output}"
    assertFileDoesNotExist "${json}"
    assertContains '2fas:passwordItem = 2FAS export (set in valt.conf)' "${output}"
    assertContains 'bitwarden:server = https://vault.bitwarden.eu (set in valt.conf)' "${output}"
    assertEqual '2FAS export' "${ valtIn "${home}" config 2fas:passwordItem; }"
}

testRenamesOldSourceSettings() {
    local home; newHome home
    local conf="${home}/.config/valt/valt.conf"
    echo "declare -A sources=([valt/2fas.passwordItem]='2FAS export' [wardn/bitwarden.server]=https://vault.bitwarden.eu [notekeeper/notes.dir]=/n)" \
        > "${conf}"
    local output; output="${ valtIn "${home}" config; }" || fail "valt config failed: ${output}"
    assertContains "Renamed the backup sources' settings in" "${output}"
    assertContains '2fas:passwordItem = 2FAS export (set in valt.conf)' "${output}"
    assertContains 'bitwarden:server = https://vault.bitwarden.eu (set in valt.conf)' "${output}"
    assertContains 'notekeeper/notes:dir = /n (set in valt.conf)' "${output}"
    [[ ${output} != *valt/2fas* && ${output} != *wardn/* ]] || fail "the old names must be gone: ${output}"
    output="${ valtIn "${home}" config; }"
    [[ ${output} != *Renamed* ]] || fail "the names must be renamed once"
}

testListsOtherProjectsSources() {
    local home; newHome home
    local output; output="${ valtIn "${home}" config; }" || fail "valt config failed: ${output}"
    assertContains $'    Notes (notekeeper/notes)\n\n      Which directory holds your notes?' "${output}"
    assertContains 'notekeeper/notes:dir (not set)' "${output}"
}

testBackupWithoutSettingsAndTerminal() {
    local home; newHome home
    local output; output="${ valtIn "${home}" backup; }" && fail "a backup with no sources must fail"
    assertContains "or set them with 'valt config backupSources'" "${output}"
    valtIn "${home}" config backupSources 2fas > /dev/null || fail
    output="${ valtIn "${home}" backup; }" && fail "a backup with no directory must fail"
    assertContains "give the directory to write the backup to with -o, or set it with 'valt config backupDir'" "${output}"
}

testEnvOverridesInList() {
    local home; newHome home
    valtIn "${home}" config backupName mine > /dev/null || fail
    local output; output="${ VALT_BACKUP_NAME=theirs valtIn "${home}" config; }"
    assertContains 'backupName = theirs (from VALT_BACKUP_NAME; default backup)' "${output}"
    output="${ VALT_BACKUP_NAME='' valtIn "${home}" config; }"
    assertContains 'backupName = mine (set in valt.conf; default backup; VALT_BACKUP_NAME overrides)' "${output}"
}

source rayvn.up 'rayvn/test'
main "$@"

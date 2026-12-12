#!/usr/bin/env bash
# rayvn:new test/test-source-${newName}.sh

# Tests for the ${newName} backup source (lib/${libraryName}.sh).

main() {
    init "$@"

    testLoads
    testBackupAndRestore

    return 0
}

init() {
    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done

    declare -gx rayvnTest_ValtKeyPassphrase='test-passphrase-for-a-throwaway-key'
    skipKeyPassphraseAdvice=1
    skipReadPasswordStrength=1
    declare -g pubFile keyFile
    newValtKeys 'test' "${ makeTempDir; }" pubFile keyFile
}

# Runs valt with HOME as given (so that your own settings and exports are not used), without a terminal.

valtIn() {
    local home="$1"; shift
    env HOME="${home}" valt "$@" < /dev/null
}

# The source is found, and has every hook

testLoads() {
    local home; home="${ makeTempDir; }"
    local output; output="${ stripAnsi "${ valtIn "${home}" sources ${projectName} 2>&1; }"; }" || fail "${output}"
    assertContains "${projectName}/${newName}" "${output}"
}

# An export is taken, backed up and restored, still encrypted

testBackupAndRestore() {
    local home; home="${ makeTempDir; }"
    mkdir -p "${home}/Downloads" "${home}/.config/valt" || fail
    echo "declare -A sources=([${projectName}/${newName}:passwordItem]='an item')" > "${home}/.config/valt/valt.conf" || fail
    echo 'exported data' > "${home}/Downloads/${newName}-export-1" || fail # TODO: an export, named as Find expects
    local dir; dir="${ makeTempDir; }"
    local output; output="${ valtIn "${home}" backup ${projectName}/${newName} -y -i "${keyFile}" -o "${dir}" 2>&1; }" ||
        fail "${output}"
    local -a backups=("${dir}"/*.valt)
    assertFile "${backups[0]}"

    mkdir "${dir}/out" || fail
    output="${ valtIn "${home}" restore "${backups[0]}" -i "${keyFile}" -o "${dir}/out" 2>&1; }" || fail "${output}"
    local -a restored=("${dir}/out/${projectName}/${newName}"/*.age)
    assertEqual 'exported data' "${ decrypt -i "${keyFile}" "${restored[0]}"; }"
}

source rayvn.up 'rayvn/test' 'valt/keys' 'valt/decrypt'
main "$@"

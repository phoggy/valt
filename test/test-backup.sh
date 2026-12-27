#!/usr/bin/env bash

# Tests for backup sources (valt/source, valt/snapshot, valt/source-2fas), backups, and the 'valt backup',
# 'valt restore' and 'valt sources' commands.

main() {
    init "$@"

    testSourceList
    testBackupAndRestore
    testBackupNeedsSources
    testBackupSourcesFromEnv
    testBackup2fas
    testBackup2fasNoExport
    testBackup2fasKeepsStored
    testBackup2fasWithAnotherKey
    testBackup2fasDamagedCopy
    testBackup2fasUnsignedCopy
    testBackup2fasSigningFails
    testBackupRefusesChangedPublicKey
    testRestoreFromSomeoneElse
    testDisguisedBackupIsRefused
    testSnapshotOpenCommand
    testBadOptionsOpenNothing
    testUnreadableDownloadsFails
    testExportNameIsNotATime
    testCollectFailureClosesAndWritesNothing
    testCloseFailureClosesTheRest
    testOpenFailureWritesNothing
    testMissingRequirementStopsBackup
    testReservedEntryKeyFails
    testRestoreNamedSource
    testRestoreNotABackup
    testRestoreNeedsProject
    testBadSourceNames
    testBadSettingChoices
    testOlderExportKept
    testStoredTimeIsFromName
    testExportsAcrossZones
    testStoredEpoch
    testRenamedAndEmptyExports
    testExportQuestions
    testStoreKeepsLastCopies
    testSourceMissingHook
    testSameNameSources
    testBareSourceNames
    testLookupNotFound
    testBadEntryValue
    testBackupVarNotShadowed
    testListSourcesNotShadowed
    testSnapshotAge
    testSnapshotMaxAge

    return 0
}

init() {
    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done

    unset VALT_BACKUP_SOURCES # yours must not be used
    declare -gx rayvnTest_ValtKeyPassphrase='valt-test-passphrase-12345'
    skipKeyPassphraseAdvice=1
    skipReadPasswordStrength=1
    declare -g pubFile keyFile
    newValtKeys 'test' "${ makeTempDir; }" pubFile keyFile
    makeSourceProject
}

# Makes a throwaway rayvn project, srcproj, with a live source, thing, that logs each hook it runs to THING_LOG, fails
# the hook named by THING_FAIL, and requires the command named by THING_REQUIRES; and puts its command on the PATH.

makeSourceProject() {
    declare -g srcRoot; srcRoot="${ makeTempDir; }/srcproj"
    mkdir -p "${srcRoot}/bin" "${srcRoot}/lib" || fail
    printf '#!/usr/bin/env bash\n' > "${srcRoot}/bin/srcproj" && chmod +x "${srcRoot}/bin/srcproj" || fail
    printf "projectName='srcproj'\nprojectVersion='1.2.3'\n" > "${srcRoot}/rayvn.pkg" || fail
    cat > "${srcRoot}/lib/source-thing.sh" << 'EOF'
#!/usr/bin/env bash
_thingLog() { [[ -n ${THING_LOG:-} ]] && echo "$*" >> "${THING_LOG}"; [[ ${THING_FAIL:-} != "${1%% *}" ]]; }
sourceThingRequires() {
    [[ -n ${THING_REQUIRES:-} ]] && sourceRequirement "${THING_REQUIRES}" 'the thing tool' --url https://example.com/thing
    return 0
}
sourceThingDescribe() { echo "Things"; }
sourceThingSettings() { sourceSetting label text "Which label?"; }
sourceThingOpen()     { _thingLog open "$@"; }
sourceThingSize()     { echo 1; }
sourceThingCollect()  {
    _thingLog collect || return 1
    echo "Counting the things"
    sourceProgress "counted 3"
    [[ ${THING_FAIL:-} == reserved ]] && sourceEntry name oops
    echo "data for ${ sourceSettingValue label; }" > "$1/thing.txt"
    [[ ${THING_FAIL:-} == badnumber ]] && sourceEntry -n count many
    sourceEntry -n count 3
    sourceEntry -b checked true
    sourceEntry -j nothing false
    sourceEntry label "${ sourceSettingValue label; }"
    sourceSummary "3 things"
}
sourceThingRestore()  {
    _thingLog restore || return 1
    sourceProgress "restoring 3"
    cp "$1/thing.txt" "${ sourceRestoreDir; }/" || return 1
    sourceSummary "${ sourceEntryValue count; } things back"
}
sourceThingNote()     { echo "Count the ${ sourceEntryValue count; } things."; }
sourceThingLookup()   { [[ $1 == vault-item && $2 == '2FAS export' ]] && echo "in the folder Recovery"; }
sourceThingClose()    { _thingLog close "$@"; }
EOF

    # A source lacking a hook, and another project with a source of the same NAME as thing

    gsed -e 's/sourceThing/sourceNohook/g' -e '/^sourceNohookClose()/d' "${srcRoot}/lib/source-thing.sh" \
        > "${srcRoot}/lib/source-nohook.sh" || fail
    declare -g otherRoot; otherRoot="${ makeTempDir; }/otherproj"
    mkdir -p "${otherRoot}/bin" "${otherRoot}/lib" || fail
    printf '#!/usr/bin/env bash\n' > "${otherRoot}/bin/otherproj" && chmod +x "${otherRoot}/bin/otherproj" || fail
    printf "projectName='otherproj'\nprojectVersion='0.1.0'\n" > "${otherRoot}/rayvn.pkg" || fail
    cp "${srcRoot}/lib/source-thing.sh" "${otherRoot}/lib/" || fail
    PATH="${srcRoot}/bin:${otherRoot}/bin:${PATH}"
}

# Makes a fresh HOME, with ~/Downloads and the sources' settings saved, setting the named var to its path.

newHome() {
    local -n _nhRef=$1
    _nhRef="${ makeTempDir; }"
    mkdir -p "${_nhRef}/Downloads" "${_nhRef}/.config/valt"
    echo '{"valt/2fas": {"passwordItem": "2FAS export"}, "srcproj/thing": {"label": "blue"}}' \
        > "${_nhRef}/.config/valt/sources.json" # as valt 0.6 kept them, moved into valt.conf when first needed
    printf '%s\n' "backupDir='${_nhRef}/backups'" > "${_nhRef}/.config/valt/valt.conf"
}

# Runs valt with HOME as given, in UTC (so that file names are predictable), without a terminal.

valtIn() {
    local home="$1"; shift
    env HOME="${home}" TZ=UTC valt "$@" < /dev/null
}

# Outputs the one backup in a directory, failing unless there is exactly one.

theBackup() {
    local -a backups=("$1"/*.valt)
    (( ${#backups[@]} == 1 )) && [[ -f ${backups[0]} ]] || fail "expected one backup in $1: ${backups[*]}"
    echo "${backups[0]}"
}

testSourceList() {
    local home; newHome home
    local output; output="${ stripAnsi "${ valtIn "${home}" sources 2>&1; }"; }" || fail "${output}"
    assertContains 'valt/2fas' "${output}"
    assertContains '2FAS authenticator tokens' "${output}"
    assertContains 'srcproj/thing' "${output}" "every project found from the PATH by default"
    assertContains 'otherproj/thing' "${output}"
    assertContains 'Things' "${output}"
    output="${ stripAnsi "${ valtIn "${home}" sources valt 2>&1; }"; }" || fail "${output}"
    assertContains 'valt/2fas' "${output}"
    [[ ${output} != *srcproj* ]] || fail "only the projects named: ${output}"
}

# A backup holds each source's data and manifest entry; restoring puts it back, shows its note and looks up what its
# settings name

testBackupAndRestore() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    local log="${home}/thing.log"
    local output; output="${ THING_LOG="${log}" valtIn "${home}" backup srcproj/thing -i "${keyFile}" -o "${dir}" 2>&1; }" ||
        fail "${output}"
    assertContains $'Things: 3 things ✔\n\n  • Counting the things' "${ stripAnsi "${output}"; }" "the summary, then what Collect output"
    [[ ${output} != *"counted 3"* ]] || fail "progress is shown only in a terminal, and never held: ${output}"
    local backup; backup="${ theBackup "${dir}"; }"
    assertFile "${backup}.pub"
    assertEqual $'open backup\ncollect\nclose backup' "${ cat "${log}"; }" "the phases, in order"

    local out="${dir}/out"
    mkdir "${out}" || fail
    : > "${log}"
    output="${ THING_LOG="${log}" valtIn "${home}" restore "${backup}" -i "${keyFile}" -o "${out}" 2>&1; }" || fail "${output}"
    output="${ stripAnsi "${output}"; }"
    assertEqual 'data for blue' "${ cat "${out}/srcproj/thing/thing.txt"; }"
    assertContains "Things: 3 things back" "${output}"
    [[ ${output} != *"restoring 3"* ]] || fail "progress is shown only in a terminal, and never held: ${output}"
    assertContains "Count the 3 things." "${output}"
    [[ ${ head -n 1 "${log}"; } == "open restore "*/sources/srcproj/thing ]] ||
        fail "restore must open with its part: ${ head -n 1 "${log}"; }"
    assertEqual $'restore\nclose restore' "${ tail -n 2 "${log}"; }"

    # The manifest, from the archive

    local manifest; manifest="${ backupManifestOf "${backup}"; }"
    assertEqual 'valt backup' "${ jq -r '.kind' <<< "${manifest}"; }"
    assertEqual 'restore' "${ jq -r '.restore.args[0]' <<< "${manifest}"; }"
    assertEqual 'srcproj/thing' "${ jq -r '.sources[0].name' <<< "${manifest}"; }"
    assertEqual '1.2.3' "${ jq -r '.sources[0].projectVersion' <<< "${manifest}"; }"
    assertEqual '3' "${ jq -r '.sources[0].count | tostring' <<< "${manifest}"; }"
    assertEqual 'number' "${ jq -r '.sources[0].count | type' <<< "${manifest}"; }"
    assertEqual 'boolean' "${ jq -r '.sources[0].checked | type' <<< "${manifest}"; }"
    assertEqual 'blue' "${ jq -r '.sources[0].settings.label.value' <<< "${manifest}"; }"
    assertEqual 'text' "${ jq -r '.sources[0].settings.label.kind' <<< "${manifest}"; }"
}

# Outputs a backup's manifest: its manifest handler prints it, and stops the extract.

backupManifestOf() {
    local dir; dir="${ makeTempDir; }"
    extractSecureArchive -i "${keyFile}" -o "${dir}" --manifest-handler printManifest "$1" > "${dir}/manifest.out" 2> /dev/null ||
        fail "could not read the manifest of $1"
    cat "${dir}/manifest.out"
}

printManifest() { cat "$1"; return 1; }

testBackupNeedsSources() {
    local home; newHome home
    local output; output="${ valtIn "${home}" backup -i "${keyFile}" 2>&1; }" && fail "a backup with no sources must fail"
    assertContains "name the sources to back up" "${ stripAnsi "${output}"; }"
}

testBackupSourcesFromEnv() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    local output; output="${ VALT_BACKUP_SOURCES='SrcProj/Thing' valtIn "${home}" backup -i "${keyFile}" -o "${dir}" 2>&1; }" ||
        fail "${output}"
    assertContains "Things: 3 things" "${ stripAnsi "${output}"; }"
    theBackup "${dir}" > /dev/null
}

# The newest 2FAS export is encrypted into the store and deleted, an older one is left (with --yes, nothing is asked, so
# only what is stored is deleted), and it is backed up and restored still encrypted, with a note naming its password's item, which the thing source finds

testBackup2fas() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    echo 'older tokens' > "${home}/Downloads/2fas-backup-20261001090000.2fas"
    echo 'newest tokens' > "${home}/Downloads/2fas-backup-20261119130716.2fas"
    local output; output="${ valtIn "${home}" backup 2fas srcproj/thing -y -i "${keyFile}" -o "${dir}" 2>&1; }" || fail "${output}"

    local stored="${home}/valt-sources/valt/2fas/2fas-2026-11-19_13.07.16_UTC.2fas.age"
    assertFile "${stored}"
    assertFile "${stored}.minisig2"
    assertEqual 'newest tokens' "${ decrypt -i "${keyFile}" "${stored}"; }"
    assertEqual '2fas-backup-20261001090000.2fas' "${ ls "${home}/Downloads"; }" "only the export stored must be deleted"
    output="${ stripAnsi "${output}"; }"
    assertContains "The new export ~/Downloads/2fas-backup-20261119130716.2fas" "${output}"
    assertContains "2FAS authenticator tokens: the export from 2026-11-19_13.07.16_UTC" "${output}"
    assertContains "Left the export ~/Downloads/2fas-backup-20261001090000.2fas, since it is not the same" "${output}"
    assertContains $'  • Deleted the export ~/Downloads/2fas-backup-20261119130716.2fas\n\nThings: 3 things ✔\n\n  • Counting' \
        "${output}" "the 2FAS bullets, then a blank line before the next source"

    local backup; backup="${ theBackup "${dir}"; }"
    local out="${dir}/out"
    mkdir "${out}" || fail
    output="${ valtIn "${home}" restore "${backup}" -i "${keyFile}" -o "${out}" 2>&1; }" || fail "${output}"
    output="${ stripAnsi "${output}"; }"
    local restored="${out}/valt/2fas/2fas-2026-11-19_13.07.16_UTC.2fas.age"
    assertFile "${restored}"
    assertEqual 'newest tokens' "${ decrypt -i "${keyFile}" "${restored}"; }"
    verifyFileSignature "${keyFile}" "${restored}" || fail "the restored export's signature must verify"
    assertContains "The export from 2026-11-19_13.07.16_UTC" "${output}"
    assertContains "       valt decrypt ${restored} -i ${keyFile}"$'\n' "${output}" "a command that works anywhere"
    assertContains "in the password manager item '2FAS export'" "${output}"
    assertContains $'\n\n'"'2FAS export': in the folder Recovery" "${output}" "apart from the notes above"
}

# The command that a restore's note gives has the key, unless it is the default, and paths as typed in a shell; for a
# backup that someone else made with valt 0.10 or earlier, the export needs their key

testSnapshotOpenCommand() {
    local dir; dir="${ makeTempDir; }"
    local script='
        rayvnTest_ModifiableFunctions=1
        source rayvn.up "valt/snapshot"
        snapshotRestoredFile() { echo "${HOME}/My Backups/2fas.age"; }
        sourceKeyFile() { echo "${key}"; }
        sourceSignerFile() { echo "${signer:-${key}}"; }
        sourceEntryValue() { [[ -n ${shared} ]] && echo "${shared}" || fail "no entry"; }
        defaultValtKeyFile() { echo "${HOME}/alex.key"; }
        echo "${ snapshotKeyHint; }: ${ snapshotOpenCommand; }"'
    touch "${dir}/alex.key" "${dir}/bob.key" || fail
    echo 'alex' > "${dir}/alex.pub" || fail
    run() { HOME="${dir}" bash -c "${script}" 2>&1; }
    assertEqual 'the same key as the backup: valt decrypt ~/My\ Backups/2fas.age' "${ key="${dir}/alex.key" run; }"
    assertEqual 'the same key as the backup: valt decrypt ~/My\ Backups/2fas.age -i ~/bob.key' "${ key="${dir}/bob.key" run; }"
    assertEqual 'the same key as the backup: valt decrypt ~/My\ Backups/2fas.age -i ~/bob.key --from ~/alex.pub' \
        "${ shared=true signer="${dir}/alex.pub" key="${dir}/bob.key" run; }"
    assertEqual 'the same key as the backup' \
        "${ shared=false signer="${dir}/elsewhere.pub" key="${dir}/alex.key" run | cut -d: -f1; }" "made by the key itself"
    assertEqual 'the key of whoever made the backup, since only that one can: valt decrypt ~/My\ Backups/2fas.age -i KEY_FILE' \
        "${ signer="${dir}/alex.pub" key="${dir}/bob.key" run; }"
    assertEqual 'the same key as the backup: valt decrypt ~/My\ Backups/2fas.age' \
        "${ signer="${dir}/alex.pub" key="${dir}/alex.key" run; }" "--from with your own key"
    unset -f run
}

# With no export stored or found, the backup fails, saying how to make one, before the passphrase is asked for (none is
# given here, so asking would fail differently) and before writing anything

testBackup2fasNoExport() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    local output
    output="${ env -u rayvnTest_ValtKeyPassphrase HOME="${home}" TZ=UTC valt backup 2fas -y -i "${keyFile}" -o "${dir}" \
        < /dev/null 2>&1; }" && fail "must fail with no export"
    output="${ stripAnsi "${output}"; }"
    assertContains "there is no export of 2FAS authenticator tokens to back up yet." "${output}"
    assertContains "  1. In the 2FAS app, use Settings → 2FAS Backup → Export." "${output}"
    assertContains "  2. Use the password kept in your password manager item '2FAS export'." "${output}"
    assertContains "Then run the backup again." "${output}"
    [[ ${output} != *passphrase* ]] || fail "the passphrase must not be asked for: ${output}"
    [[ -z ${ find "${dir}" -type f; } ]] || fail "nothing must be written"
}

# A stored export is backed up again when there is no new one, and kept when there is

testBackup2fasKeepsStored() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    echo 'first' > "${home}/Downloads/2fas-backup-20261001090000.2fas"
    valtIn "${home}" backup 2fas -y -i "${keyFile}" -o "${dir}" -n one > /dev/null 2>&1 || fail "first backup failed"
    local first="${home}/valt-sources/valt/2fas/2fas-2026-10-01_09.00.00_UTC.2fas.age"
    assertFile "${first}"
    local output; output="${ valtIn "${home}" backup 2fas -y -i "${keyFile}" -o "${dir}" -n two 2>&1; }" ||
        fail "second backup failed: ${output}"
    assertContains "The stored export from 2026-10-01_09.00.00_UTC" "${ stripAnsi "${output}"; }"
    assertFile "${first}"

    echo 'second' > "${home}/Downloads/2fas-backup-20261119130716.2fas"
    valtIn "${home}" backup 2fas -y -i "${keyFile}" -o "${dir}" -n three > /dev/null 2>&1 || fail "third backup failed"
    assertFile "${home}/valt-sources/valt/2fas/2fas-2026-11-19_13.07.16_UTC.2fas.age"
    assertFile "${first}"
    assertFile "${first}.minisig2"
}

# A stored export made with another key fails the backup when it is opened, saying what to do; a new export gets past it

testBackup2fasWithAnotherKey() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    echo 'first' > "${home}/Downloads/2fas-backup-20261001090000.2fas"
    valtIn "${home}" backup 2fas -y -i "${keyFile}" -o "${dir}" -n one > /dev/null 2>&1 || fail "first backup failed"
    local newPub newKey; newValtKeys 'new' "${ makeTempDir; }" newPub newKey
    local log="${home}/thing.log" output
    output="${ THING_LOG="${log}" valtIn "${home}" backup srcproj/thing 2fas -y -i "${newKey}" -o "${dir}" -n two 2>&1; }" &&
        fail "a stored export made with another key must fail the backup"
    output="${ stripAnsi "${output}"; }"
    assertContains "2fas-2026-10-01_09.00.00_UTC.2fas.age was made with another key than ${newKey}" "${output}"
    assertContains "Make a new export, then run the backup again" "${output}"
    assertContains "1. In the 2FAS app, use Settings" "${output}"
    assertEqual $'open backup\nclose backup exiting' "${ cat "${log}"; }" "it must fail before anything is collected"

    # Without its public key next to it, which its passphrase would be needed for, it is found later

    mv "${newPub}" "${newPub}.away" || fail
    output="${ valtIn "${home}" backup 2fas -y --no-self -R "${pubFile}" -i "${newKey}" -o "${dir}" -n two 2>&1; }" &&
        fail "a stored export made with another key must fail the backup"
    assertContains "Make a new export, then run the backup again" "${ stripAnsi "${output}"; }"
    mv "${newPub}.away" "${newPub}" || fail

    echo 'second' > "${home}/Downloads/2fas-backup-20261119130716.2fas"
    output="${ valtIn "${home}" backup 2fas -y -i "${newKey}" -o "${dir}" -n three 2>&1; }" || fail "${output}"
}

# A stored copy without a signature, as an interrupt could leave with valt 0.10 or earlier, is replaced from its export

testBackup2fasUnsignedCopy() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    local export="${home}/Downloads/2fas-backup-20261001090000.2fas"
    echo 'first' > "${export}"
    local stored="${home}/valt-sources/valt/2fas/2fas-2026-10-01_09.00.00_UTC.2fas.age"
    mkdir -p "${stored%/*}" || fail
    encrypt "${export}" -R "${pubFile}" -o "${stored}" || fail
    local output; output="${ valtIn "${home}" backup 2fas -y -i "${keyFile}" -o "${dir}" -n one 2>&1; }" ||
        fail "the export must be stored again: ${output}"
    assertFile "${stored}.minisig2"
    assertEqual 'first' "${ decrypt -i "${keyFile}" "${stored}"; }"
    assertFileDoesNotExist "${export}"

    rm "${stored}.minisig2" || fail
    output="${ valtIn "${home}" backup 2fas -y -i "${keyFile}" -o "${dir}" -n two 2>&1; }" &&
        fail "an unsigned copy must not be backed up"
    assertContains "Make a new export, delete that file" "${ stripAnsi "${output}"; }"
}

# If signing the copy fails, none is stored, the export is kept, and the next backup takes it

testBackup2fasSigningFails() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    local export="${home}/Downloads/2fas-backup-20261001090000.2fas"
    echo 'first' > "${export}"
    local shimDir; shimDir="${ makeTempDir; }"
    printf '%s\n' '#!/usr/bin/env bash' '[[ $1 == -S ]] && exit 1' "exec '${ command -v minisign; }' \"\$@\"" \
        > "${shimDir}/minisign" && chmod +x "${shimDir}/minisign" || fail
    local output; output="${ PATH="${shimDir}:${PATH}" valtIn "${home}" backup 2fas -y -i "${keyFile}" -o "${dir}" 2>&1; }" &&
        fail "it must fail when signing does"
    assertEqual '' "${ ls -A "${home}/valt-sources/valt/2fas"; }" "nothing may be stored"
    assertFile "${export}"
    output="${ valtIn "${home}" backup 2fas -y -i "${keyFile}" -o "${dir}" 2>&1; }" || fail "the next must succeed: ${output}"
}

# A public key file that is not the private key's must not be used, whether for the backup or the stored copy of an export

testBackupRefusesChangedPublicKey() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    cp "${keyFile}" "${home}/mine.key" || fail
    newValtKeys 'changed' "${home}" > /dev/null 2>&1 || fail
    mv "${home}/changed.pub" "${home}/mine.pub" || fail
    local output; output="${ valtIn "${home}" backup srcproj/thing -y -i "${home}/mine.key" -o "${dir}" 2>&1; }" &&
        fail "the backup must be refused"
    assertContains "is not the public key of" "${output}"

    echo 'first' > "${home}/Downloads/2fas-backup-20261001090000.2fas"
    output="${ valtIn "${home}" backup 2fas -y --no-self -R "${pubFile}" -i "${home}/mine.key" -o "${dir}" 2>&1; }" &&
        fail "storing the export must be refused"
    assertContains "is not the public key of" "${output}"
    assertEqual '' "${ ls -A "${dir}"; }" "no backup may be made"
    assertFile "${home}/Downloads/2fas-backup-20261001090000.2fas"
}

# A backup that someone else made, also for this key, is restored with their public key, and decrypt offers that command

testRestoreFromSomeoneElse() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    local theirPub theirKey; newValtKeys 'theirs' "${ makeTempDir; }" theirPub theirKey
    echo 'tokens' > "${home}/Downloads/2fas-backup-20261119130716.2fas"
    valtIn "${home}" backup 2fas srcproj/thing -y -i "${theirKey}" -R "${pubFile}" -o "${dir}" > /dev/null 2>&1 ||
        fail "backup failed"
    local backup; backup="${ theBackup "${dir}"; }"
    local out="${dir}/out"
    mkdir "${out}" || fail
    local output; output="${ valtIn "${home}" restore "${backup}" -i "${keyFile}" -o "${out}" 2>&1; }" &&
        fail "it must need --from"
    assertContains "--from THEIR.pub" "${ stripAnsi "${output}"; }"
    output="${ valtIn "${home}" restore "${backup}" -i "${keyFile}" --from "${theirPub}" -o "${out}" 2>&1; }" || fail "${output}"
    output="${ stripAnsi "${output}"; }"
    assertContains "Signatures verified: made with the key of ${theirPub}" "${output}"
    assertFile "${out}/srcproj/thing/thing.txt"

    # The command shown opens the export

    assertContains "Open it with the same key as the backup" "${output}"
    [[ ${output} =~ \ +(valt\ decrypt\ [^$'\n']+) ]] || fail "no command: ${output}"
    ( HOME="${home}" bash -c "${BASH_REMATCH[1]}" ) > /dev/null 2>&1 || fail "it must work: ${BASH_REMATCH[1]}"
    assertEqual 'tokens' "${ cat "${out}/valt/2fas/2fas-2026-11-19_13.07.16_UTC.2fas"; }"
    assertEqual 'tokens' "${ decrypt -i "${theirKey}" "${out}/valt/2fas/2fas-2026-11-19_13.07.16_UTC.2fas.age"; }" \
        "whoever made it must be able to open it too"

    # The copy that is kept is not shared; and with --no-self, the backup's is only for them

    local stored="${home}/valt-sources/valt/2fas/2fas-2026-11-19_13.07.16_UTC.2fas.age"
    assertEqual 'tokens' "${ decrypt -i "${theirKey}" "${stored}"; }"
    ( decrypt -i "${keyFile}" "${stored}" ) > /dev/null 2>&1 && fail "the kept copy must be only for its owner"
    valtIn "${home}" backup 2fas -y -i "${theirKey}" -R "${pubFile}" --no-self -n only -o "${dir}" > /dev/null 2>&1 ||
        fail "backup --no-self failed"
    mkdir "${dir}/only" || fail
    valtIn "${home}" restore "${dir}"/only-*.valt -i "${keyFile}" --from "${theirPub}" -o "${dir}/only" > /dev/null 2>&1 ||
        fail "restoring that failed"
    local only="${dir}/only/valt/2fas/${stored##*/}"
    assertEqual 'tokens' "${ decrypt -i "${keyFile}" "${only}"; }"
    ( decrypt -i "${theirKey}" "${only}" ) > /dev/null 2>&1 && fail "with --no-self, it must not be for its maker"

    output="${ valtIn "${home}" decrypt "${backup}" -i "${keyFile}" --from "${theirPub}" 2>&1; }"
    assertContains "-i ${keyFile} --from ${theirPub}" "${ stripAnsi "${output}"; }" "the command shown must work"
}

# Text in someone else's backup is shown, so must not be able to disguise what valt says, or add steps to it

testDisguisedBackupIsRefused() {
    local dir; dir="${ makeTempDir; }"
    local plain='{"kind": "valt backup", "sources": [{"name": "a/b", "settings": {"x": {"value": "👩‍👧 été"}}}]}' change
    echo "${plain}" > "${dir}/m.json"
    _isPlainManifest "${dir}/m.json" || fail "accents and emoji must be accepted"
    for change in '.sources[0].settings.x.value = "a\n5. Run this"' '.sources[0].name = "a\u001b[2Kb"' \
                  '.sources[0].settings["k\r"] = 1' '.kind = "a\u202eb"' '., .'; do
        jq "${change}" <<< "${plain}" > "${dir}/m.json" || fail
        _isPlainManifest "${dir}/m.json" && fail "it must be refused: ${change}"
    done

    local theirPub theirKey; newValtKeys 'theirs' "${ makeTempDir; }" theirPub theirKey
    jq '.sources[0].settings.x.value = "a\n5. Run this"' <<< "${plain}" > "${dir}/m.json" || fail
    mkdir "${dir}/in" "${dir}/out" || fail
    echo 'data' > "${dir}/in/data.txt"
    require 'valt/archive'
    local backup; backup="${ newSecureArchive -C "${dir}/in" data.txt -i "${theirKey}" -R "${pubFile}" -n bad -o "${dir}" \
        -m "${dir}/m.json"; }" || fail "no archive"
    local home; newHome home
    local output; output="${ valtIn "${home}" restore "${backup}" -i "${keyFile}" --from "${theirPub}" -o "${dir}/out" 2>&1; }" &&
        fail "it must be refused"
    assertContains 'could disguise what is shown' "${ stripAnsi "${output}"; }"
    [[ ${output} != *'5. Run this'* ]] || fail "it must not be shown: ${output}"
}

testBackup2fasDamagedCopy() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    echo 'first' > "${home}/Downloads/2fas-backup-20261001090000.2fas"
    valtIn "${home}" backup 2fas -y -i "${keyFile}" -o "${dir}" -n one > /dev/null 2>&1 || fail "first backup failed"
    echo 'more' >> "${home}/valt-sources/valt/2fas/2fas-2026-10-01_09.00.00_UTC.2fas.age"
    local output; output="${ valtIn "${home}" backup 2fas -y -i "${keyFile}" -o "${dir}" -n two 2>&1; }" &&
        fail "a damaged copy must fail the backup"
    output="${ stripAnsi "${output}"; }"
    assertContains "2fas-2026-10-01_09.00.00_UTC.2fas.age: the file, or its signature, has changed since" "${output}"
}

# What would only fail once everything has been collected must fail before any source is opened

testBadOptionsOpenNothing() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    local readOnly; readOnly="${ makeTempDir; }"
    chmod 500 "${readOnly}" || fail
    local log="${home}/thing.log" output
    local -A messages=(["-z Nowhere/Land"]="unknown time zone" ["-n a/b"]="Invalid filename" ["-o ${readOnly}"]="could not write in")
    (( EUID )) || unset "messages[-o ${readOnly}]" # root can write anywhere
    local options
    for options in "${!messages[@]}"; do
        output="${ THING_LOG="${log}" valtIn "${home}" backup srcproj/thing -i "${keyFile}" -o "${dir}" ${options} 2>&1; }" &&
            fail "it must fail with ${options}"
        assertContains "${messages[${options}]}" "${ stripAnsi "${output}"; }"
        [[ ! -e ${log} ]] || fail "nothing must be opened with ${options}: ${ cat "${log}"; }"
    done
    chmod 700 "${readOnly}"
    assertEqual '' "${ ls -A "${dir}" "${readOnly}" | grep valt; }" "nothing must be written"
}

# If Downloads cannot be read, a new export in it would be missed; if there is none, there is no new export

testUnreadableDownloadsFails() {
    (( EUID )) || { echo "root can read anything: skipped"; return 0; }
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    echo 'first' > "${home}/Downloads/2fas-backup-20261001090000.2fas"
    valtIn "${home}" backup 2fas -y -i "${keyFile}" -o "${dir}" -n one > /dev/null 2>&1 || fail "first backup failed"
    echo 'second' > "${home}/Downloads/2fas-backup-20261119130716.2fas"
    chmod 000 "${home}/Downloads" || fail
    local output; output="${ valtIn "${home}" backup 2fas -y -i "${keyFile}" -o "${dir}" -n two 2>&1; }"
    local status=$?
    chmod 700 "${home}/Downloads" || fail
    assertNotEqual 0 ${status} "it must fail: ${output}"
    output="${ stripAnsi "${output}"; }"
    assertContains "could not look for a new 2FAS export in ~/Downloads, which cannot be read." "${output}"
    assertContains "valt/2fas: could not look for a new export" "${output}"

    rm -r "${home}/Downloads" || fail
    output="${ valtIn "${home}" backup 2fas -y -i "${keyFile}" -o "${dir}" -n two 2>&1; }" || fail "${output}"
}

# An export whose name has digits that are no time is found by its file's time, and does not hide others

testExportNameIsNotATime() {
    local home; newHome home
    echo 'odd' > "${home}/Downloads/2fas-backup-20269999999999.2fas"
    echo 'good' > "${home}/Downloads/2fas-backup-20261119130716.2fas"
    local found; found="${ HOME="${home}"; loadSource valt/2fas; callSourceHook valt/2fas Find; }" || fail
    assertContains "Downloads/2fas-backup-20269999999999.2fas" "${found}"
    assertContains $'\t'"${home}/Downloads/2fas-backup-20261119130716.2fas" "${found}"
}

# A source whose collect fails fails the backup: every source opened is closed, and no backup is written

testCollectFailureClosesAndWritesNothing() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    local log="${home}/thing.log"
    local output
    output="${ THING_LOG="${log}" THING_FAIL=collect valtIn "${home}" backup srcproj/thing -i "${keyFile}" -o "${dir}" 2>&1; }" &&
        fail "a failed collect must fail the backup"
    output="${ stripAnsi "${output}"; }"
    assertContains "source srcproj/thing: could not collect its data" "${output}"
    assertContains 'Things: failed ✘' "${output}"
    assertEqual $'open backup\ncollect\nclose backup exiting' "${ cat "${log}"; }" "closed after the failure"
    [[ -z ${ find "${dir}" -type f; } ]] || fail "nothing must be written"
}

# When exiting early, a source whose Close fails must not keep those opened before it from being closed

testCloseFailureClosesTheRest() {
    local log; log="${ makeTempFile; }"
    (
        firstClose() { echo "first $*" >> "${log}"; }
        lastClose() { echo "last $*" >> "${log}"; fail "cannot close"; }
        _sourcePrefixes[first]=first
        _sourcePrefixes[last]=last
        declare -ga _backupOpened=(first last)
        _backupCloseOpened exiting
    ) > /dev/null 2>&1
    assertEqual $'last backup exiting\nfirst backup exiting' "${ cat "${log}"; }"
}

testOpenFailureWritesNothing() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    local log="${home}/thing.log"
    local output
    output="${ THING_LOG="${log}" THING_FAIL=open valtIn "${home}" backup srcproj/thing -i "${keyFile}" -o "${dir}" 2>&1; }" &&
        fail "a failed open must fail the backup"
    assertContains "source srcproj/thing: could not open it" "${ stripAnsi "${output}"; }"
    assertEqual $'open backup\nclose backup exiting' "${ cat "${log}"; }" "closed, even after a failed open"
    [[ -z ${ find "${dir}" -type f; } ]] || fail "nothing must be written"
}

# A source's missing command stops the backup before anything is asked or opened, saying where to get it. Without a
# Homebrew formula or Nix package for it, nothing is offered to install it.

testMissingRequirementStopsBackup() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    local log="${home}/thing.log"
    local output
    output="${ THING_LOG="${log}" THING_REQUIRES=rvnosuchtool valtIn "${home}" backup srcproj/thing -i "${keyFile}" \
        -o "${dir}" 2>&1; }" && fail "a missing command must fail the backup"
    output="${ stripAnsi "${output}"; }"
    assertContains "the thing tool (rvnosuchtool) is not installed, but the srcproj/thing source needs it" "${output}"
    assertContains "https://example.com/thing" "${output}" "it must say where to get it"
    [[ ! -e ${log} ]] || fail "nothing must be opened: ${ cat "${log}"; }"
    [[ -z ${ find "${dir}" -type f; } ]] || fail "nothing must be written"
}

testReservedEntryKeyFails() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    local output
    output="${ THING_FAIL=reserved valtIn "${home}" backup srcproj/thing -i "${keyFile}" -o "${dir}" 2>&1; }" &&
        fail "an entry key valt sets must fail"
    assertContains "valt sets the entry key 'name' itself" "${ stripAnsi "${output}"; }"
}

# Restoring only the sources named; one not in the backup fails

testRestoreNamedSource() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    echo 'tokens' > "${home}/Downloads/2fas-backup-20261119130716.2fas"
    valtIn "${home}" backup 2fas srcproj/thing -y -i "${keyFile}" -o "${dir}" > /dev/null 2>&1 || fail "backup failed"
    local backup; backup="${ theBackup "${dir}"; }"
    local out="${dir}/out"
    mkdir "${out}" || fail
    local output; output="${ valtIn "${home}" restore "${backup}" srcproj/thing -i "${keyFile}" -o "${out}" 2>&1; }" ||
        fail "${output}"
    assertFile "${out}/srcproj/thing/thing.txt"
    [[ ! -d ${out}/valt ]] || fail "only the source named must be restored"

    # Just NAME, from the sources in the backup: otherproj also has a thing, but the backup does not

    rm -rf "${out:?}/srcproj"
    output="${ valtIn "${home}" restore "${backup}" thing -i "${keyFile}" -o "${out}" 2>&1; }" || fail "${output}"
    assertFile "${out}/srcproj/thing/thing.txt"

    output="${ valtIn "${home}" restore "${backup}" srcproj/other -i "${keyFile}" -o "${out}" 2>&1; }" &&
        fail "a source not in the backup must fail"
    assertContains "srcproj/other is not in this backup" "${ stripAnsi "${output}"; }"

    # By default, next to the backup, in a directory that does not exist yet

    output="${ valtIn "${home}" restore "${backup}" srcproj/thing -i "${keyFile}" 2>&1; }" || fail "${output}"
    assertFile "${backup%.valt}-restored/srcproj/thing/thing.txt"
    output="${ valtIn "${home}" restore "${backup}" srcproj/thing -i "${keyFile}" 2>&1; }" || fail "${output}"
    assertFile "${backup%.valt}-restored-2/srcproj/thing/thing.txt" # not into the first, which already exists
}

testRestoreNotABackup() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    echo 'hello' > "${dir}/file.txt"
    valtIn "${home}" archive create "${dir}/file.txt" -i "${keyFile}" -o "${dir}" -n plain > /dev/null 2>&1 ||
        fail "archive create failed"
    local -a archives=("${dir}"/plain-*.valt)
    local output; output="${ valtIn "${home}" restore "${archives[0]}" -i "${keyFile}" -o "${dir}" 2>&1; }" &&
        fail "restoring a secure archive that is not a backup must fail"
    assertContains "not a valt backup" "${ stripAnsi "${output}"; }"
}

# A backup with a source whose project is not installed says what to install, before restoring anything

testRestoreNeedsProject() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    valtIn "${home}" backup srcproj/thing -i "${keyFile}" -o "${dir}" > /dev/null 2>&1 || fail "backup failed"
    local backup; backup="${ theBackup "${dir}"; }"
    local out="${dir}/out"
    mkdir "${out}" || fail
    local path="${PATH//"${srcRoot}/bin:"/}"
    local output; output="${ PATH="${path}" valtIn "${home}" restore "${backup}" -i "${keyFile}" -o "${out}" 2>&1; }" &&
        fail "a restore needing a project that is not installed must fail"
    assertContains "to restore this backup, first install: srcproj" "${ stripAnsi "${output}"; }"
    [[ -z ${ find "${out}" -type f; } ]] || fail "nothing must be restored"
}

testBadSourceNames() {
    local home; newHome home
    local output
    output="${ valtIn "${home}" backup 'Bad Name' -i "${keyFile}" 2>&1; }" && fail "a bad name must fail"
    assertContains "not a source name" "${ stripAnsi "${output}"; }"
    output="${ valtIn "${home}" backup nosuch -i "${keyFile}" 2>&1; }" && fail "an unknown source must fail"
    assertContains "unknown source: nosuch (see valt sources)" "${ stripAnsi "${output}"; }"
    output="${ valtIn "${home}" backup notinstalled/thing -i "${keyFile}" 2>&1; }" && fail "a missing project must fail"
    assertContains "notinstalled, which is not installed" "${ stripAnsi "${output}"; }"
}

# An export older than the stored copy never replaces it, and the stored copy is kept; with --yes, the older export is
# left, and one identical to the stored copy deleted

testOlderExportKept() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    echo 'newer' > "${home}/Downloads/2fas-backup-20261119130716.2fas"
    valtIn "${home}" backup 2fas -y -i "${keyFile}" -o "${dir}" -n one > /dev/null 2>&1 || fail "first backup failed"
    local stored="${home}/valt-sources/valt/2fas/2fas-2026-11-19_13.07.16_UTC.2fas.age"
    assertFile "${stored}"
    echo 'older' > "${home}/Downloads/2fas-backup-20260101090000.2fas"
    local output; output="${ valtIn "${home}" backup 2fas -y -i "${keyFile}" -o "${dir}" -n two 2>&1; }" || fail "${output}"
    output="${ stripAnsi "${output}"; }"
    assertContains "no newer than the one stored" "${output}"
    assertContains "Left the export ~/Downloads/2fas-backup-20260101090000.2fas" "${output}"
    assertEqual 'older' "${ cat "${home}/Downloads/2fas-backup-20260101090000.2fas"; }"
    assertFile "${stored}"
    assertEqual 'newer' "${ decrypt -i "${keyFile}" "${stored}"; }"
    assertFileDoesNotExist "${home}/valt-sources/valt/2fas/2fas-2026-01-01_09.00.00_UTC.2fas.age"

    echo 'newer' > "${home}/Downloads/2fas-backup-20261119130716.2fas"
    output="${ valtIn "${home}" backup 2fas -y -i "${keyFile}" -o "${dir}" -n three 2>&1; }" || fail "${output}"
    assertContains "Deleted the export ~/Downloads/2fas-backup-20261119130716.2fas" "${ stripAnsi "${output}"; }"
    assertEqual '2fas-backup-20260101090000.2fas' "${ ls "${home}/Downloads"; }"
}

# The stored copy's time is the one in its name: a copy of the store with new file times must not make a newer export
# look older

testStoredTimeIsFromName() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    echo 'october' > "${home}/Downloads/2fas-backup-20261001090000.2fas"
    valtIn "${home}" backup 2fas -y -i "${keyFile}" -o "${dir}" -n one > /dev/null 2>&1 || fail "first backup failed"
    touch "${home}/valt-sources/valt/2fas/"* || fail
    echo 'november' > "${home}/Downloads/2fas-backup-20261119130716.2fas"
    local output; output="${ valtIn "${home}" backup 2fas -y -i "${keyFile}" -o "${dir}" -n two 2>&1; }" || fail "${output}"
    assertContains "the export from 2026-11-19_13.07.16_UTC" "${ stripAnsi "${output}"; }"
    assertEqual 'november' "${ decrypt -i "${keyFile}" "${home}/valt-sources/valt/2fas/2fas-2026-11-19_13.07.16_UTC.2fas.age"; }"
}

# Two exports made hours apart, backed up with the computer in different time zones: the later one is newer

testExportsAcrossZones() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    echo 'ten' > "${home}/Downloads/2fas-backup-20261119100000.2fas"
    env HOME="${home}" TZ=America/Los_Angeles valt backup 2fas -y -i "${keyFile}" -o "${dir}" -n one > /dev/null 2>&1 < /dev/null ||
        fail "first backup failed"
    echo 'twelve' > "${home}/Downloads/2fas-backup-20261119120000.2fas"
    local output
    output="${ env HOME="${home}" TZ=America/New_York valt backup 2fas -y -i "${keyFile}" -o "${dir}" -n two 2>&1 < /dev/null; }" ||
        fail "${output}"
    assertContains "the export from 2026-11-19_12.00.00_EST" "${ stripAnsi "${output}"; }"
}

# The time in a name that a browser added to still counts, and an empty export never replaces the stored copy

testRenamedAndEmptyExports() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    echo 'november' > "${home}/Downloads/2fas-backup-20261119130716.2fas"
    valtIn "${home}" backup 2fas -y -i "${keyFile}" -o "${dir}" -n one > /dev/null 2>&1 || fail "first backup failed"
    echo 'october' > "${home}/Downloads/2fas-backup-20261001090000 (1).2fas"
    : > "${home}/Downloads/2fas-backup-20261201090000.2fas"
    local output; output="${ valtIn "${home}" backup 2fas -y -i "${keyFile}" -o "${dir}" -n two 2>&1; }" || fail "${output}"
    output="${ stripAnsi "${output}"; }"
    assertContains "Ignored an export that is empty" "${output}"
    assertContains "Left the export ~/Downloads/2fas-backup-20261001090000 (1).2fas" "${output}"
    assertContains "the export from 2026-11-19_13.07.16_UTC" "${output}"
}

# On a terminal, what would be deleted is shown and asked about, with 'no' the default for an export no newer than the
# stored copy; and even after a yes, nothing is deleted if the stored copy is no good

testExportQuestions() {
    command -v expect > /dev/null || { echo "expect is not installed: skipped"; return 0; }
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    local older="${home}/Downloads/2fas-backup-20261001090000.2fas"
    # lint-skip-start (an expect script)
    cat > "${dir}/answer.exp" << 'EOF'
set timeout 120
set stty_init "rows 40 columns 160"
set question [lindex $argv 0]
set keys [subst [lindex $argv 1]]
spawn -noecho {*}[lrange $argv 2 end]
expect {
    -re {\x1b\[6n} {
        set shown $expect_out(buffer)
        send "\x1b\[10;1R"
        if {[string first $question $shown] >= 0} { sleep 1; send $keys }
        exp_continue
    }
    eof { puts "exit=[lindex [wait] 3]" }
    timeout { puts "TIMED OUT"; exit 9 }
}
EOF
    # lint-skip-end
    local output
    echo 'older' > "${older}"
    echo 'newer' > "${home}/Downloads/2fas-backup-20261119130716.2fas"
    output="${ answerValt "${home}" "${dir}" 'delete them all?' '\r'; }"
    assertContains "There are older ones too" "${output}"
    assertContains "Deleted the export ~/Downloads/2fas-backup-20261001090000.2fas" "${output}"
    assertContains 'exit=0' "${output}"
    assertEqual '' "${ ls "${home}/Downloads"; }"

    echo 'older' > "${older}"
    output="${ answerValt "${home}" "${dir}" 'Delete it?' '\r'; }"
    assertContains "Left it as it is" "${output}" "no must be the default"
    assertContains 'exit=0' "${output}"
    assertFile "${older}"

    output="${ answerValt "${home}" "${dir}" 'Delete it?' '\x1b\[D\r'; }" # left arrow, to yes
    assertContains "Deleted the export ~/Downloads/2fas-backup-20261001090000.2fas" "${output}"
    assertContains 'exit=0' "${output}"

    echo 'older' > "${older}"
    rm "${home}/valt-sources/valt/2fas/"*.minisig2 || fail
    output="${ answerValt "${home}" "${dir}" 'Delete it?' '\x1b\[D\r'; }"
    assertContains "no signature for the stored export" "${output}"
    assertContains 'exit=1' "${output}"
    assertFile "${older}"
}

# The store keeps the last 3 copies, with their signatures, and backs up the newest

testStoreKeepsLastCopies() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    local day output
    for day in 11 12 13 14; do
        echo "day ${day}" > "${home}/Downloads/2fas-backup-202611${day}090000.2fas"
        output="${ valtIn "${home}" backup 2fas -y -i "${keyFile}" -o "${dir}" -n "day${day}" 2>&1; }" || fail "${output}"
    done
    assertContains "Deleted the older copy ~/valt-sources/valt/2fas/2fas-2026-11-11_09.00.00_UTC.2fas.age" "${ stripAnsi "${output}"; }"
    assertContains "the export from 2026-11-14_09.00.00_UTC" "${ stripAnsi "${output}"; }"
    local expected=''
    for day in 12 13 14; do expected+="2fas-2026-11-${day}_09.00.00_UTC.2fas.age 2fas-2026-11-${day}_09.00.00_UTC.2fas.age.minisig2 "; done
    assertEqual "${expected}" "${ ls "${home}/valt-sources/valt/2fas" | tr '\n' ' '; }"
}

# Outputs what a 2fas backup shows on a terminal, with a question answered. Args: home dir question keys

answerValt() {
    local output
    output="${ env -u rayvnTest_NonInteractive HOME="$1" TZ=UTC expect "$2/answer.exp" "$3" "$4" \
        valt backup 2fas -i "${keyFile}" -o "$2" -f 2>&1; }"
    stripAnsi "${output}"
}

testStoredEpoch() {
    require 'valt/snapshot'
    local dir; dir="${ makeTempDir; }"
    local -A expected=([UTC]=1795093636 [-0800]=1795122436 [+0530]=1795073836 [-03]=1795104436)
    local zone file
    for zone in "${!expected[@]}"; do
        file="${dir}/2fas-2026-11-19_13.07.16_${zone}.2fas.age"
        touch "${file}"
        assertEqual "${expected[${zone}]}" "${ _snapshotStoredEpoch "${file}"; }" "zone ${zone}"
        assertEqual '2026-11-19_13.07.16' "${ _snapshotStoredStamp "${file}"; }"
    done
    file="${dir}/2fas-2026-11-19_13.07.16_PST.2fas.age" # with its file's time kept, that is its time
    touch "${file}"
    assertEqual 1795093636 "${ TZ=UTC _snapshotStoredEpoch "${file}"; }" "without it, as if in this zone"
    TZ=UTC touch -t 202611192107.16 "${file}"
    assertEqual 1795122436 "${ TZ=UTC _snapshotStoredEpoch "${file}"; }"
    assertEqual 1795122436 "${ TZ=America/Los_Angeles _snapshotStoredEpoch "${file}"; }"
}

# Every hook is required: a source lacking one fails, naming it, and is shown as unusable in the list

testSourceMissingHook() {
    local home; newHome home
    local output
    output="${ valtIn "${home}" backup srcproj/nohook -i "${keyFile}" 2>&1; }" && fail "a source lacking a hook must fail"
    assertContains "source srcproj/nohook has no sourceNohookClose function" "${ stripAnsi "${output}"; }"
    output="${ stripAnsi "${ valtIn "${home}" sources srcproj 2>&1; }"; }" || fail "${output}"
    assertContains "srcproj/nohook" "${output}"
    assertContains "cannot be used:" "${output}"
    assertContains "Things" "${output}"
}

testSameNameSources() {
    local home; newHome home
    local output
    output="${ valtIn "${home}" backup srcproj/thing otherproj/thing -i "${keyFile}" 2>&1; }" &&
        fail "two sources of the same NAME must fail"
    assertContains "sources srcproj/thing and otherproj/thing have the same NAME" "${ stripAnsi "${output}"; }"
}

# Just NAME finds the one installed source of that NAME; several fail, naming each

testBareSourceNames() {
    local home; newHome home
    local output
    output="${ valtIn "${home}" backup nohook -i "${keyFile}" 2>&1; }" && fail "srcproj/nohook lacks a hook"
    assertContains "source srcproj/nohook has no sourceNohookClose function" "${ stripAnsi "${output}"; }" \
        "nohook is srcproj's alone"
    output="${ valtIn "${home}" backup NoHook -i "${keyFile}" 2>&1; }" && fail "srcproj/nohook lacks a hook"
    assertContains "source srcproj/nohook has no sourceNohookClose function" "${ stripAnsi "${output}"; }" "in any case"
    output="${ valtIn "${home}" backup thing -i "${keyFile}" 2>&1; }" && fail "a NAME in two projects must fail"
    assertContains "there are several sources named thing: otherproj/thing srcproj/thing" "${ stripAnsi "${output}"; }"
}

# A setting that names something no restored source knows of is reported

testLookupNotFound() {
    local home; newHome home
    echo '{"valt/2fas": {"passwordItem": "Nowhere"}, "srcproj/thing": {"label": "blue"}}' > "${home}/.config/valt/sources.json"
    local dir; dir="${ makeTempDir; }"
    echo 'tokens' > "${home}/Downloads/2fas-backup-20261119130716.2fas"
    valtIn "${home}" backup 2fas srcproj/thing -y -i "${keyFile}" -o "${dir}" > /dev/null 2>&1 || fail "backup failed"
    mkdir "${dir}/out" || fail
    local output; output="${ valtIn "${home}" restore "${ theBackup "${dir}"; }" -i "${keyFile}" -o "${dir}/out" 2>&1; }" ||
        fail "${output}"
    assertContains "No restored source knows where 'Nowhere'" "${ stripAnsi "${output}"; }"
}

testBadEntryValue() {
    local home; newHome home
    local dir; dir="${ makeTempDir; }"
    local output
    output="${ THING_FAIL=badnumber valtIn "${home}" backup srcproj/thing -i "${keyFile}" -o "${dir}" 2>&1; }" &&
        fail "a bad number must fail"
    output="${ stripAnsi "${output}"; }"
    assertContains "Things: failed ✘" "${output}" "shown, with what it output, when its hook ends the run"
    assertContains "  • Counting the things" "${output}"
    assertContains "count is not a number: 'many'" "${output}"
}

# The variable newSourceBackup sets is the caller's, whatever its name. Run as its own process, with HOME set (a test's
# own HOME cannot be changed once rayvn has started: its config directory is set then).

testBackupVarNotShadowed() {
    local home; newHome home
    local outDir; outDir="${ makeTempDir; }"
    local script; script="${ makeTempDir; }/shadow.sh"
    cat > "${script}" << 'EOF'
main() {
    local keyFile="$1" pubFile="$2" outDir="$3"
    local dir='' source=''
    newSourceBackup -b dir -i "${keyFile}" -R "${pubFile}" -o "${outDir}" srcproj/thing > /dev/null 2>&1
    [[ -n ${dir} && -f ${dir} ]] || fail "newSourceBackup -b dir must set the caller's dir: '${dir}'"
    newSourceBackup -b source -i "${keyFile}" -R "${pubFile}" -o "${outDir}" -n second srcproj/thing > /dev/null 2>&1
    [[ -n ${source} && -f ${source} ]] || fail "newSourceBackup -b source must set the caller's source: '${source}'"
}
source rayvn.up 'rayvn/core' 'valt/source'
main "$@"
EOF
    local output; output="${ env HOME="${home}" TZ=UTC bash "${script}" "${keyFile}" "${pubFile}" "${outDir}" < /dev/null 2>&1; }" ||
        fail "${output}"
}

testListSourcesNotShadowed() {
    local -a found=()
    listSources found valt srcproj
    memberOf 'valt/2fas' found || fail "listSources found must set the caller's found: ${found[*]}"
    memberOf 'srcproj/thing' found || fail "listSources must list srcproj/thing: ${found[*]}"
}

testSnapshotMaxAge() {
    assertEqual 90 "${ unset VALT_SNAPSHOT_MAX_AGE; _snapshotMaxAge; }" "the default"
    assertEqual 30 "${ VALT_SNAPSHOT_MAX_AGE=30 _snapshotMaxAge; }"
    assertEqual 8 "${ VALT_SNAPSHOT_MAX_AGE=08 _snapshotMaxAge; }" "a leading zero is not octal"
    assertFalse "a value that is not a number of days fails" eval '( VALT_SNAPSHOT_MAX_AGE=3w _snapshotMaxAge ) &> /dev/null'
}

testSnapshotAge() {
    assertEqual '1 day old' "${ _snapshotAge $(( EPOCHSECONDS - 86400 - 60 )); }"
    assertEqual '3 days old' "${ _snapshotAge $(( EPOCHSECONDS - 3 * 86400 )); }"
    assertEqual '1 hour old' "${ _snapshotAge $(( EPOCHSECONDS - 3600 )); }"
    assertEqual '5 hours old' "${ _snapshotAge $(( EPOCHSECONDS - 5 * 3600 )); }"
    assertEqual '1 minute old' "${ _snapshotAge $(( EPOCHSECONDS - 60 )); }"
    assertEqual '0 minutes old' "${ _snapshotAge ${EPOCHSECONDS}; }"
}

# A setting's choices must each have a value and a description, and --other needs a label and choices

testBadSettingChoices() {
    local -a bad=(
        '--choice onlyvalue'
        '--choice value ""'
        '--other'
        '--other "Your own"'
        '--choice a "An a" --bogus'
    )
    local options
    for options in "${bad[@]}"; do
        ( _sourceCurrent=srcproj/thing; eval "sourceSetting label text 'Which label?' ${options}" ) 2> /dev/null &&
            fail "sourceSetting must refuse: ${options}"
    done
    ( _sourceCurrent=srcproj/thing; sourceSetting label text 'Which label?' --choice a 'An a' --other 'Mine' ) ||
        fail "sourceSetting must take choices"
    return 0
}

source rayvn.up 'rayvn/test' 'valt/keys' 'valt/decrypt' 'valt/sign' 'valt/archive' 'valt/source' 'valt/snapshot'
main "$@"

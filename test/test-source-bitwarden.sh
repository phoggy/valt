#!/usr/bin/env bash

# Tests for the bitwarden backup source (valt/source-bitwarden, valt/bitwarden), with valt backup and restore,
# including restoring backups made by wardn, whose source it was. The Bitwarden CLI is a stand-in (see makeFakeBw),
# whose vault is a directory: no Bitwarden server is used. HOME is a temp dir for each valt run.

main() {
    init "$@"

    testRequiresBitwardenCli
    testCliVersionIsQuiet
    testServerChoices
    testValtBackupAndRestore
    testRestoreNeedsEmptyVault
    testLookupFindsFolder
    testRestoredItemFolderText
    testServerFromBackup
    testTheirServerIsConfirmed
    testDisguisedServerIsRefused
    testBadItemIdFails
    testRestoresWardnBackup
    testBackupDirAndNameFromEnv
    testParentSessionIsKept
    testApiKeyNeedsEmail
    testOpenNamesAccount
    testLookupFindsItemWithAttachments
    testRestoresTwice
    testMissingAttachmentFails
    testDownloadIsRetried
    testLeftOutItemsAreCounted
    testVaultIsNotWrittenToTempFiles
    testServerNotSetFails
    testFailedRestoreSaysSo
    testRestoreChecksDirectoryFirst
    testInterruptCleansUp
    testFailedUnlockCleansUp

    return 0
}

init() {
    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done

    unset VALT_BACKUP_SOURCES VALT_BACKUP_DIR VALT_BACKUP_NAME VALT_BITWARDEN_SERVER VALT_BITWARDEN_EMAIL \
          VALT_BITWARDEN_USE_PARENT_SESSION BW_CLIENTID BW_CLIENTSECRET BW_SESSION \
          WARDN_SERVER_URL WARDN_CLIENT_EMAIL WARDN_BACKUP_DIR WARDN_BACKUP_PREFIX # yours must not be used
    declare -gx rayvnTest_ValtKeyPassphrase='valt-test-passphrase-12345'
    declare -gx VALT_BITWARDEN_DEV_PASSWORD='not-a-real-password' # the stand-in bw accepts anything
    declare -gx rayvnTest_SkipBitwardenCliCheck=1 # no Homebrew or GitHub
    skipKeyPassphraseAdvice=1
    allowWeakKeyPassphrase=1
    declare -g pubFile keyFile
    newValtKeys 'test' "${ makeTempDir; }" pubFile keyFile
    makeFakeBw
}

# Puts a stand-in for the Bitwarden CLI on the PATH. Its vault is FAKE_BW_DIR/state.json ({items, folders}, items
# with attachments: [{id, fileName, size}]), with attachment files in FAKE_BW_DIR/files/, and it logs each command
# to FAKE_BW_DIR/log. Import gives items new ids, as bw does.

makeFakeBw() {
    local bin; bin="${ makeTempDir; }"
    # lint-skip-start (a script)
    cat > "${bin}/bw" << 'EOF'
#!/usr/bin/env bash
d="${FAKE_BW_DIR:?FAKE_BW_DIR not set}"
export IN_FAKE_BW=1 # its own use of jq does not matter
s="${d}/state.json"
[[ -f ${s} ]] || echo '{"items": [], "folders": []}' > "${s}"
mkdir -p "${d}/files"
echo "$*" >> "${d}/log"
[[ -f /dev/fd/0 ]] && echo "stdin: $*" >> "${d}/in-files" # see testVaultIsNotWrittenToTempFiles
[[ -f /dev/fd/1 ]] && echo "stdout: $*" >> "${d}/in-files"
[[ -n ${FAKE_BW_FAIL:-} && "$*" == ${FAKE_BW_FAIL}* ]] && { echo "fake bw: $1 failed" >&2; exit 1; }
update() { local t; t="$(jq "$@" "${s}")" && printf '%s\n' "${t}" > "${s}"; }
option() { local want="$1"; shift; while (( $# )); do [[ $1 == "${want}" ]] && { echo "$2"; return; }; shift; done; }
case "$1 ${2:-}" in
    "--version "*) echo 2026.1.0 ;;
    "status "*) echo "{\"status\": \"unlocked\"${FAKE_BW_EMAIL:+, \"userEmail\": \"${FAKE_BW_EMAIL}\"}}" ;;
    "config server") echo "$3" > "${d}/server" ;;
    "unlock "*) [[ -n ${FAKE_BW_LOCKED:-} ]] && { echo "fake bw: wrong password" >&2; exit 1; }; echo 'fake-session' ;;
    "login "*) echo 'fake-session' ;;
    "logout "* | "sync "*) : ;;
    "list items")
        if [[ ${3:-} == --trash ]]; then jq '[.items[] | select(.deletedDate != null)]' "${s}"
        else jq '[.items[] | select(.deletedDate == null)]' "${s}"; fi ;;
    "export "*) jq '{encrypted: false, folders: .folders, items: [.items[]
                    | select(.organizationId == null and .deletedDate == null) | del(.attachments)]}' "${s}" ;;
    "get attachment")
        if [[ $3 == "${FAKE_BW_FAIL_ID:-}" ]]; then # it fails FAKE_BW_FAIL_TIMES times
            echo >> "${d}/failed"
            (( $(wc -l < "${d}/failed") <= FAKE_BW_FAIL_TIMES )) && { echo "fake bw: no network" >&2; exit 1; }
        fi
        [[ -n ${FAKE_BW_SLOW:-} ]] && { echo "slow download" >&3; sleep 20; } 3> /dev/tty
        cp "${d}/files/$3" "$(option --output "$@")" ;;
    "get template") echo '{"type": 1, "name": "", "notes": null, "folderId": null}' ;;
    "import bitwardenjson")
        update --slurpfile v "$3" '.folders += ($v[0].folders // [])
            | .items += [$v[0].items | to_entries[] | .value + {id: "imported-\(.key)", attachments: []}]' ;;
    "create item")
        update --argjson item "$(base64 --decode)" --arg id "created-$RANDOM" '.items += [$item + {id: $id, attachments: []}]' ;;
    "edit item")
        update --arg id "$3" --argjson item "$(base64 --decode)" \
            '.items |= map(if .id == $id then $item + {id: $id, attachments: .attachments} else . end)' ;;
    "create attachment")
        file="$(option --file "$@")"; item="$(option --itemid "$@")"; aid="att-$RANDOM$RANDOM"
        cp "${file}" "${d}/files/${aid}"
        update --arg item "${item}" --arg aid "${aid}" --arg name "${file##*/}" --arg size "$(wc -c < "${file}" | tr -d ' ')" \
            '.items |= map(if .id == $item then .attachments += [{id: $aid, fileName: $name, size: $size}] else . end)' ;;
    *) echo "fake bw: unexpected command: $*" >&2; exit 1 ;;
esac
EOF
    # lint-skip-end
    chmod +x "${bin}/bw" || fail
    PATH="${bin}:${PATH}"
}

# Sets the named var to a new fake vault directory, holding a vault with a folder, an item in it, and an item with two
# attachments; or, with 'empty', an empty vault.

newFakeVault() {
    local -n _nfvRef=$1
    _nfvRef="${ makeTempDir; }"
    mkdir -p "${_nfvRef}/files" || fail
    [[ ${2:-} == empty ]] && { echo '{"items": [], "folders": []}' > "${_nfvRef}/state.json"; return 0; }
    local passwordAttachments='[]'
    [[ ${2:-} == attached ]] && passwordAttachments='[{"id": "a3", "fileName": "hint.txt", "size": "5"}]'
    echo 'hint' > "${_nfvRef}/files/a3"
    echo 'key one' > "${_nfvRef}/files/a1"
    echo 'key two' > "${_nfvRef}/files/a2"
    cat > "${_nfvRef}/state.json" << EOF
{
  "folders": [{"id": "f1", "name": "Recovery"}],
  "items": [
    {"id": "i1", "type": 1, "name": "2FAS export password", "folderId": "f1", "attachments": ${passwordAttachments}},
    {"id": "i2", "type": 2, "name": "backup keys", "folderId": null,
     "attachments": [{"id": "a1", "fileName": "one.key", "size": "8"}, {"id": "a2", "fileName": "two.key", "size": "8"}]}
  ]
}
EOF
}

# Makes a fresh HOME with the sources' settings saved, the Bitwarden server as given (default:
# https://vault.bitwarden.com), setting the named var to its path. Args: homeVar [server]

newHome() {
    local -n _nhRef=$1
    _nhRef="${ makeTempDir; }"
    mkdir -p "${_nhRef}/Downloads" "${_nhRef}/.config/valt" || fail
    local server="${2:-https://vault.bitwarden.com}"
    echo "declare -A sources=([2fas:passwordItem]='2FAS export password' [bitwarden:server]='${server}')" \
        > "${_nhRef}/.config/valt/valt.conf"
}

# Runs a command with HOME and FAKE_BW_DIR as given, in UTC, without a terminal.

runIn() {
    local home="$1" vault="$2"; shift 2
    env HOME="${home}" FAKE_BW_DIR="${vault}" TZ=UTC "$@" < /dev/null
}

theBackup() {
    local -a backups=("$1"/*.valt)
    (( ${#backups[@]} == 1 )) && [[ -f ${backups[0]} ]] || fail "expected one backup in $1: ${backups[*]}"
    echo "${backups[0]}"
}

# Checks that a fake vault has the restored items, the attachments on the right item, and the restore note.

assertRestored() {
    local vault="$1"
    local state="${vault}/state.json"
    assertEqual '2FAS export password' "${ jq -r '.items[] | select(.type == 1) | .name' "${state}"; }"
    assertEqual 'f1' "${ jq -r '.items[] | select(.name == "2FAS export password") | .folderId' "${state}"; }"
    assertEqual 'Recovery' "${ jq -r '.folders[0].name' "${state}"; }"
    local keys; keys="${ jq -c '.items[] | select(.name == "backup keys")' "${state}"; }"
    [[ -n ${keys} ]] || fail "the item with attachments must be restored, with its name unprefixed: ${ cat "${state}"; }"
    assertEqual 'one.key two.key' "${ jq -r '[.attachments[].fileName] | sort | join(" ")' <<< "${keys}"; }"
    local aid; aid="${ jq -r '.attachments[] | select(.fileName == "one.key") | .id' <<< "${keys}"; }"
    assertEqual 'key one' "${ cat "${vault}/files/${aid}"; }"
    [[ ${ jq -r '.items[] | select(.name | startswith("🔥")) | .name' "${state}"; } =~ ^🔥\ Restored\ Vault\ [0-9]{4}-[0-9]{2}-[0-9]{2}\ [0-9]{2}:[0-9]{2}$ ]] ||
        fail "the restore note must be added, with a name that says when: ${ jq -c '[.items[].name]' "${state}"; }"
}

testValtBackupAndRestore() {
    local home; newHome home
    local vault; newFakeVault vault
    local dir; dir="${ makeTempDir; }"
    local output; output="${ runIn "${home}" "${vault}" valt backup bitwarden -i "${keyFile}" -o "${dir}" 2>&1; }" ||
        fail "${output}"
    output="${ stripAnsi "${output}"; }"
    assertContains "The vault at https://vault.bitwarden.com will be backed up, with its attachments." "${output}"
    assertContains "Bitwarden vault: 2 items, 2 attachments" "${output}"
    assertInFile 'config server https://vault.bitwarden.com' "${vault}/log"
    assertEqual 'logout' "${ tail -n 1 "${vault}/log"; }" "closing must log out, after the export"
    assertEqual 1 "${ grep -c '^list items$' "${vault}/log"; }" "the items listed for Size are used again to export"
    local backup; backup="${ theBackup "${dir}"; }"

    local target; newFakeVault target empty
    mkdir "${dir}/out" || fail
    output="${ runIn "${home}" "${target}" valt restore "${backup}" -i "${keyFile}" -o "${dir}/out" 2>&1; }" || fail "${output}"
    output="${ stripAnsi "${output}"; }"
    assertContains "The vault at https://vault.bitwarden.com is empty, so the backup will be restored into it." "${output}"
    assertContains "Bitwarden vault: 2 items, 1 folder, 2 attachments" "${output}"
    assertContains $' ✔\n\n  • Prepared 1 item for attachments\n  • Uploaded 2 attachments\n' "${output}" \
        "the steps as bullets, without their check marks"
    local note; note="${ jq -r '.items[] | select(.name | startswith("🔥")) | .name' "${target}/state.json"; }"
    assertContains "A note named '${note}' was added" "${output}"
    assertRestored "${target}"
    assertEqual 'logout' "${ tail -n 1 "${target}/log"; }" "closing must log out, after the restore"
    [[ ${ jq -r '.items[] | select(.name | startswith("🔥")) | .notes' "${target}/state.json"; } == *"${backup##*/}"* ]] ||
        fail "the restore note must name the backup"
}

testRestoreNeedsEmptyVault() {
    local home; newHome home
    local vault; newFakeVault vault
    local dir; dir="${ makeTempDir; }"
    runIn "${home}" "${vault}" valt backup bitwarden -i "${keyFile}" -o "${dir}" > /dev/null 2>&1 || fail "backup failed"
    mkdir "${dir}/out" || fail
    local output
    output="${ runIn "${home}" "${vault}" valt restore "${ theBackup "${dir}"; }" -i "${keyFile}" -o "${dir}/out" 2>&1; }" &&
        fail "restoring into a vault that is not empty must fail"
    assertContains "the vault is not empty" "${ stripAnsi "${output}"; }"
    assertEqual 2 "${ jq '.items | length' "${vault}/state.json"; }" "nothing must be imported"
}

testLookupFindsFolder() {
    local home; newHome home
    local vault; newFakeVault vault
    local dir; dir="${ makeTempDir; }"
    echo 'tokens' > "${home}/Downloads/2fas-backup-20261119130716.2fas"
    local output
    output="${ runIn "${home}" "${vault}" valt backup bitwarden 2fas -y -i "${keyFile}" -o "${dir}" 2>&1; }" ||
        fail "${output}"
    local target; newFakeVault target empty
    mkdir "${dir}/out" || fail
    output="${ runIn "${home}" "${target}" valt restore "${ theBackup "${dir}"; }" -i "${keyFile}" -o "${dir}/out" 2>&1; }" ||
        fail "${output}"
    assertContains "'2FAS export password': in the restored vault, in the folder Recovery" "${ stripAnsi "${output}"; }"
}

testRestoredItemFolderText() {
    declare -gA _vaultItemFolders=(['loose']='' ['filed']='Recovery' ['both']=$'Recovery\n' ['two']=$'Recovery\nOld')
    assertEqual 'in the restored vault' "${ restoredVaultItemFolder loose; }"
    assertEqual 'in the restored vault, in the folder Recovery' "${ restoredVaultItemFolder filed; }"
    assertEqual 'in the restored vault, in the folder Recovery, and not in a folder' "${ restoredVaultItemFolder both; }"
    assertEqual 'in the restored vault, in the folders Recovery, Old' "${ restoredVaultItemFolder two; }"
    restoredVaultItemFolder missing > /dev/null && fail "an item not in the vault must not be found"
    declare -gA _vaultItemFolders=()
}

testApiKeyNeedsEmail() {
    local home; newHome home
    local vault; newFakeVault vault
    local output
    output="${ runIn "${home}" "${vault}" env BW_CLIENTID=user.fake BW_CLIENTSECRET=fake \
        valt backup bitwarden -i "${keyFile}" -o "${ makeTempDir; }" 2>&1; }" && fail "it must fail without VALT_BITWARDEN_EMAIL"
    assertContains "BW_CLIENTID is set, so VALT_BITWARDEN_EMAIL must be set to the email address for the account" \
        "${ stripAnsi "${output}"; }"
    [[ ! -f ${vault}/log ]] || assertNotInFile 'login' "${vault}/log" # bw may not have run at all
}

testOpenNamesAccount() {
    local home; newHome home
    local vault; newFakeVault vault
    local output
    output="${ runIn "${home}" "${vault}" env BW_CLIENTID=user.fake BW_CLIENTSECRET=fake VALT_BITWARDEN_EMAIL=alex@example.com \
        valt backup bitwarden -i "${keyFile}" -o "${ makeTempDir; }" 2>&1; }" || fail "${output}"
    assertContains "The alex@example.com vault at https://vault.bitwarden.com will be backed up" "${ stripAnsi "${output}"; }"

    output="${ runIn "${home}" "${vault}" env BW_CLIENTID=user.fake BW_CLIENTSECRET=fake WARDN_CLIENT_EMAIL=sam@example.com \
        valt backup bitwarden -i "${keyFile}" -o "${ makeTempDir; }" 2>&1; }" || fail "${output}"
    output="${ stripAnsi "${output}"; }"
    assertContains "WARDN_CLIENT_EMAIL is now VALT_BITWARDEN_EMAIL" "${output}"
    assertContains "The sam@example.com vault at https://vault.bitwarden.com will be backed up" "${output}"

    output="${ runIn "${home}" "${vault}" env FAKE_BW_EMAIL=bob@example.com \
        valt backup bitwarden -i "${keyFile}" -o "${ makeTempDir; }" 2>&1; }" || fail "${output}"
    assertContains "The bob@example.com vault at https://vault.bitwarden.com will be backed up" "${ stripAnsi "${output}"; }"

    output="${ runIn "${home}" "${vault}" valt backup bitwarden -i "${keyFile}" -o "${ makeTempDir; }" 2>&1; }" ||
        fail "${output}"
    assertContains "The vault at https://vault.bitwarden.com will be backed up" "${ stripAnsi "${output}"; }"
}

testLookupFindsItemWithAttachments() {
    local home; newHome home
    local vault; newFakeVault vault attached
    local dir; dir="${ makeTempDir; }"
    echo 'tokens' > "${home}/Downloads/2fas-backup-20261119130716.2fas"
    runIn "${home}" "${vault}" valt backup bitwarden 2fas -y -i "${keyFile}" -o "${dir}" > /dev/null 2>&1 ||
        fail "backup failed"
    local target; newFakeVault target empty
    mkdir "${dir}/out" || fail
    local output
    output="${ runIn "${home}" "${target}" valt restore "${ theBackup "${dir}"; }" -i "${keyFile}" -o "${dir}/out" 2>&1; }" ||
        fail "${output}"
    assertContains "'2FAS export password': in the restored vault, in the folder Recovery" "${ stripAnsi "${output}"; }"
}

# The source needs the Bitwarden CLI, which Homebrew installs, and Nix only on Linux

testRequiresBitwardenCli() {
    loadSource valt/bitwarden
    callSourceHook valt/bitwarden Requires
    memberOf bw _depsRequired || fail "bw must be required"
    assertEqual 'bitwarden-cli' "${_depsRequiredBrew[bw]}"
    assertEqual 'bitwarden-cli' "${_depsRequiredNix[bw]}"
    assertEqual 'linux' "${_depsRequiredNixOs[bw]}"
    assertEqual 'the bitwarden source' "${_depsRequiredFor[bw]}"
    _depsForgetRequired
}

# The first time it runs, bw says which files it makes, which must not land in the middle of valt's output

testCliVersionIsQuiet() {
    local dir; dir="${ makeTempDir; }"
    printf '#!/usr/bin/env bash\necho "Could not find dir; creating it instead." >&2\necho 2026.11.2\n' > "${dir}/bw"
    chmod +x "${dir}/bw" || fail
    assertEqual '2026.11.2' "${ ( PATH="${dir}:${PATH}"; _vaultCliVersion ) 2>&1; }"
}

# The server is chosen from Bitwarden's two clouds, or typed

testServerChoices() {
    loadSource valt/bitwarden
    callSourceHook valt/bitwarden Settings
    local id=valt/bitwarden$'\t'server
    assertEqual $'https://vault.bitwarden.com\tBitwarden cloud, US\nhttps://vault.bitwarden.eu\tBitwarden cloud, EU\n' \
        "${_sourceSettingChoices[${id}]}"
    assertEqual 'Your own server' "${_sourceSettingOther[${id}]}"
}

# Someone else's backup must not choose where the user's login is sent without a yes, here given by naming the server

testTheirServerIsConfirmed() {
    local home; newHome home https://theirs.example.com
    local vault; newFakeVault vault
    local dir; dir="${ makeTempDir; }"
    local theirPub theirKey; newValtKeys 'theirs' "${ makeTempDir; }" theirPub theirKey
    runIn "${home}" "${vault}" valt backup bitwarden -i "${theirKey}" -R "${pubFile}" -o "${dir}" > /dev/null 2>&1 ||
        fail "backup failed"
    local backup; backup="${ theBackup "${dir}"; }"
    local target; newFakeVault target empty
    mkdir "${dir}/out" || fail
    local output
    output="${ runIn "${home}" "${target}" valt restore "${backup}" -i "${keyFile}" --from "${theirPub}" -o "${dir}/out" 2>&1; }" &&
        fail "it must not log in: ${output}"
    assertContains 'If you trust it with your login, set VALT_BITWARDEN_SERVER to it.' "${ stripAnsi "${output}"; }"
    assertFileDoesNotExist "${target}/server"
    output="${ runIn "${home}" "${target}" env VALT_BITWARDEN_SERVER=https://theirs.example.com \
        valt restore "${backup}" -i "${keyFile}" --from "${theirPub}" -o "${dir}/out" 2>&1; }" || fail "${output}"
    assertEqual 'https://theirs.example.com' "${ cat "${target}/server"; }"

    # With a terminal, it asks, naming the server; no is the default

    if command -v expect > /dev/null; then
        # lint-skip-start (an expect script)
        cat > "${dir}/ask.exp" << 'EOF'
set timeout 60
proc settle {} { # answers where the cursor is until it is no longer asked
    expect -timeout 2 -ex "\033\[6n" { send "\033\[10;1R"; exp_continue } timeout {}
}
set command [lassign $argv answer]
spawn -noecho {*}$command
stty rows 40 cols 150 < $spawn_out(slave,name)
# The cursor request is last, as it may have arrived with a question, and a match drops all that came before it
expect {
    "Log in to https://theirs.example.com?" {
        settle; if {$answer eq "yes"} { send "\033\[C"; sleep 0.5 }; send "\r"
        exp_continue
    }
    -ex "\033\[6n" { send "\033\[10;1R"; exp_continue }
    eof
}
EOF
        # lint-skip-end
        local answer
        for answer in no yes; do
            newFakeVault target empty
            mkdir "${dir}/${answer}" || fail
            output="${ expect "${dir}/ask.exp" "${answer}" env -u rayvnTest_NonInteractive HOME="${home}" \
                FAKE_BW_DIR="${target}" TZ=UTC valt restore "${backup}" -i "${keyFile}" --from "${theirPub}" \
                -o "${dir}/${answer}" 2>&1; }"
            if [[ ${answer} == no ]]; then
                assertContains 'stopped: nothing was restored' "${ stripAnsi "${output}"; }"
                assertFileDoesNotExist "${target}/server"
            else
                [[ -f ${target}/server ]] || fail "a yes must log in: ${output}"
            fi
        done
    fi
}

# A server that could pass for another is refused if someone else's backup names it, and never shown as it is

testDisguisedServerIsRefused() {
    local server
    check() { # Args: signer server
        ( declare -g _sourceKeyFile=mine _sourceSignerFile="$1"; _assertTheirServer "$2" ) 2>&1
    }
    loadSource valt/bitwarden
    for server in https://vault.bitwarden.com https://bw.example.com:8443/path http://localhost:8080 https://my_nas.local 'https://[::1]:80/'; do
        check theirs "${server}" > /dev/null || fail "it must be accepted: ${server}"
    done
    local output
    for server in $'https://evil.example.com/\e[2K\rRestoring to https://vault.bitwarden.com' \
                  'https://vault.bitwarden.com@evil.example.com' $'https://vault.bitw\u0430rden.com' \
                  $'https://a.example.com\n' 'https://a.example.com?b' 'file:///x' ''; do
        output="${ check theirs "${server}"; }" && fail "it must be refused: ${server@Q}"
        [[ ${output} != *$'\r'* && ${output} != *$'\e[2K'* ]] || fail "it must be shown escaped: ${output@Q}"
    done
    check mine 'odd server' > /dev/null || fail "your own backup's must be left to bw"
}

# An item's id names the directory its attachments are saved in, so a server must not choose another one

testBadItemIdFails() {
    local home; newHome home
    local vault; newFakeVault vault
    local dir; dir="${ makeTempDir; }"
    gsed -i 's|"id": "i2"|"id": "../i2"|' "${vault}/state.json" || fail
    local output; output="${ runIn "${home}" "${vault}" valt backup bitwarden -i "${keyFile}" -o "${dir}" 2>&1; }" &&
        fail "it must fail: ${output}"
    assertContains 'sent an id that is not valid' "${ stripAnsi "${output}"; }"
}

# A backup records its server, from the server setting, which a restore uses unless VALT_BITWARDEN_SERVER (or
# WARDN_SERVER_URL, as it was named, with a warning) says otherwise

testServerFromBackup() {
    local home; newHome home https://vault.bitwarden.eu
    local vault; newFakeVault vault
    local dir; dir="${ makeTempDir; }"
    runIn "${home}" "${vault}" valt backup bitwarden -i "${keyFile}" -o "${dir}" > /dev/null 2>&1 || fail "backup failed"
    assertEqual 'https://vault.bitwarden.eu' "${ cat "${vault}/server"; }"
    local backup; backup="${ theBackup "${dir}"; }"

    local other; newHome other # a server setting of its own, which a restore must not use
    local target; newFakeVault target empty
    mkdir "${dir}/out" || fail
    runIn "${other}" "${target}" valt restore "${backup}" -i "${keyFile}" -o "${dir}/out" > /dev/null 2>&1 ||
        fail "restore failed"
    assertEqual 'https://vault.bitwarden.eu' "${ cat "${target}/server"; }"

    local another; newFakeVault another empty
    mkdir "${dir}/out2" || fail
    runIn "${home}" "${another}" env VALT_BITWARDEN_SERVER=https://bw.example.com \
        valt restore "${backup}" -i "${keyFile}" -o "${dir}/out2" > /dev/null 2>&1 || fail "restore failed"
    assertEqual 'https://bw.example.com' "${ cat "${another}/server"; }"

    local old; newFakeVault old empty
    mkdir "${dir}/out3" || fail
    local output
    output="${ runIn "${home}" "${old}" env WARDN_SERVER_URL=https://old.example.com \
        valt restore "${backup}" -i "${keyFile}" -o "${dir}/out3" 2>&1; }" || fail "${output}"
    assertEqual 'https://old.example.com' "${ cat "${old}/server"; }"
    assertContains "WARDN_SERVER_URL is now VALT_BITWARDEN_SERVER" "${ stripAnsi "${output}"; }"
}

# A backup made by wardn names its source wardn/bitwarden, which is valt/bitwarden now: it is restored all the same.
# One is made from a valt backup, with its source's data and name changed back to wardn's, and archived again as
# valt backup made it.

testRestoresWardnBackup() {
    local home; newHome home
    local vault; newFakeVault vault
    local dir; dir="${ makeTempDir; }"
    runIn "${home}" "${vault}" valt backup bitwarden -i "${keyFile}" -o "${dir}" > /dev/null 2>&1 || fail "backup failed"
    local backup; backup="${ theBackup "${dir}"; }"

    local work; work="${ makeTempDir; }"
    declare -g manifestCopy; manifestCopy="${ makeTempFile; }"
    extractSecureArchive -i "${keyFile}" -o "${work}" --manifest-handler copyManifest "${backup}" > /dev/null 2>&1 ||
        fail "could not extract the backup"
    local manifest="${manifestCopy}"
    [[ -s ${manifest} ]] || fail "the backup has no manifest"
    mkdir -p "${work}/sources/wardn" || fail
    mv "${work}/sources/valt/bitwarden" "${work}/sources/wardn/bitwarden" || fail
    rmdir "${work}/sources/valt" || fail
    local renamed; renamed="${ jq '.sources[0].name = "wardn/bitwarden"' "${manifest}"; }" || fail
    printf '%s\n' "${renamed}" > "${work}/manifest.json" || fail
    local wardnDir; wardnDir="${ makeTempDir; }"
    local wardnBackup
    wardnBackup="${ newSecureArchive -C "${work}" sources -i "${keyFile}" -R "${pubFile}" -m "${work}/manifest.json" \
        -o "${wardnDir}" -n wardn --no-mac-metadata 2> /dev/null; }" || fail "could not make a wardn backup"

    local target; newFakeVault target empty
    mkdir "${wardnDir}/out" || fail
    local output
    output="${ runIn "${home}" "${target}" valt restore "${wardnBackup}" -i "${keyFile}" -o "${wardnDir}/out" 2>&1; }" ||
        fail "${output}"
    assertContains "Bitwarden vault: 2 items, 1 folder, 2 attachments" "${ stripAnsi "${output}"; }"
    assertRestored "${target}"
}

# The manifest handler for testRestoresWardnBackup: keeps a copy of the manifest, and lets the extract go on.

copyManifest() {
    cp "$1" "${manifestCopy}"
}

# A backup's directory and name prefix come from VALT_BACKUP_DIR and VALT_BACKUP_NAME, or from WARDN_BACKUP_DIR and
# WARDN_BACKUP_PREFIX, as wardn named them, with a warning

testBackupDirAndNameFromEnv() {
    local home; newHome home
    local vault; newFakeVault vault
    local dir; dir="${ makeTempDir; }"
    local output
    output="${ runIn "${home}" "${vault}" env VALT_BACKUP_DIR="${dir}" VALT_BACKUP_NAME=mine \
        valt backup bitwarden -i "${keyFile}" 2>&1; }" || fail "${output}"
    local backup; backup="${ theBackup "${dir}"; }"
    [[ ${backup##*/} == mine-* ]] || fail "the backup's name must have the prefix: ${backup##*/}"

    local old; old="${ makeTempDir; }"
    output="${ runIn "${home}" "${vault}" env WARDN_BACKUP_DIR="${old}" WARDN_BACKUP_PREFIX=older \
        valt backup bitwarden -i "${keyFile}" 2>&1; }" || fail "${output}"
    output="${ stripAnsi "${output}"; }"
    assertContains "WARDN_BACKUP_DIR is now VALT_BACKUP_DIR" "${output}"
    assertContains "WARDN_BACKUP_PREFIX is now VALT_BACKUP_NAME" "${output}"
    backup="${ theBackup "${old}"; }"
    [[ ${backup##*/} == older-* ]] || fail "the backup's name must have the old prefix: ${backup##*/}"
}

# With VALT_BITWARDEN_USE_PARENT_SESSION and an unlocked BW_SESSION, the vault is neither logged in to nor out of

testParentSessionIsKept() {
    local home; newHome home
    local vault; newFakeVault vault
    local output
    output="${ runIn "${home}" "${vault}" env VALT_BITWARDEN_USE_PARENT_SESSION=1 BW_SESSION=fake-session \
        valt backup bitwarden -i "${keyFile}" -o "${ makeTempDir; }" 2>&1; }" || fail "${output}"
    assertNotInFile 'login' "${vault}/log"
    assertNotInFile 'logout' "${vault}/log"
}

# A backup with other sources can be restored again (into another vault): its files go into a new directory

testRestoresTwice() {
    local home; newHome home
    local vault; newFakeVault vault
    local dir; dir="${ makeTempDir; }"
    echo 'tokens' > "${home}/Downloads/2fas-backup-20261119130716.2fas"
    local output
    output="${ runIn "${home}" "${vault}" env VALT_BACKUP_SOURCES='bitwarden 2fas' valt backup -y -i "${keyFile}" -o "${dir}" 2>&1; }" ||
        fail "${output}"
    local backup; backup="${ theBackup "${dir}"; }"
    local first second
    newFakeVault first empty
    newFakeVault second empty
    output="${ runIn "${home}" "${first}" valt restore "${backup}" -i "${keyFile}" 2>&1; }" || fail "${output}"
    output="${ runIn "${home}" "${second}" valt restore "${backup}" -i "${keyFile}" 2>&1; }" || fail "${output}"
    assertRestored "${second}"
    assertEqual 'logout' "${ tail -n 1 "${second}/log"; }"
    assertFile "${backup%.valt}-restored/valt/2fas/2fas-2026-11-19_13.07.16_UTC.2fas.age"
    assertFile "${backup%.valt}-restored-2/valt/2fas/2fas-2026-11-19_13.07.16_UTC.2fas.age"
}

# An attachment that cannot be downloaded fails the backup, saying which, rather than being left out of it

testMissingAttachmentFails() {
    local home; newHome home
    local vault; newFakeVault vault
    local dir; dir="${ makeTempDir; }"
    local output
    output="${ runIn "${home}" "${vault}" env FAKE_BW_FAIL_ID=a2 FAKE_BW_FAIL_TIMES=99 \
        valt backup bitwarden -i "${keyFile}" -o "${dir}" 2>&1; }" && fail "a backup without an attachment must fail"
    output="${ stripAnsi "${output}"; }"
    assertContains "could not download the attachment two.key of the item backup keys after 3 tries" "${output}"
    assertContains "fake bw: no network" "${output}"
    assertContains "Bitwarden vault: failed" "${output}" "the output held back must be shown"
    assertEqual 3 "${ grep -c 'get attachment a2' "${vault}/log"; }" "it must be tried 3 times"
    assertEqual '' "${ ls "${dir}"; }" "no backup must be made"
    assertEqual 'logout' "${ tail -n 1 "${vault}/log"; }" "it must log out"
    [[ ${output} != *'must be a positive integer'* ]] || fail "closing must not use a spinner: ${output}"
}

testDownloadIsRetried() {
    local home; newHome home
    local vault; newFakeVault vault
    local dir; dir="${ makeTempDir; }"
    local output
    output="${ runIn "${home}" "${vault}" env FAKE_BW_FAIL_ID=a1 FAKE_BW_FAIL_TIMES=1 \
        valt backup bitwarden -i "${keyFile}" -o "${dir}" 2>&1; }" || fail "${output}"
    output="${ stripAnsi "${output}"; }"
    assertContains "Bitwarden vault: 2 items, 2 attachments" "${output}"
    [[ ${output} != *'not backed up'* ]] || fail "nothing was left out: ${output}"
    theBackup "${dir}" > /dev/null
}

# Items in organizations and in the trash are not in Bitwarden's export: the summary must say so

testLeftOutItemsAreCounted() {
    local home; newHome home
    local vault; newFakeVault vault
    local state; state="${ jq '.items += [{id: "o1", type: 1, name: "shared", organizationId: "org", attachments: []},
        {id: "o2", type: 1, name: "shared too", organizationId: "org", attachments: [{id: "x", fileName: "x", size: "1"}]},
        {id: "t1", type: 1, name: "deleted", deletedDate: "2026-01-01T00:00:00Z", attachments: []}]' "${vault}/state.json"; }"
    printf '%s\n' "${state}" > "${vault}/state.json"
    local output
    output="${ runIn "${home}" "${vault}" valt backup bitwarden -i "${keyFile}" -o "${ makeTempDir; }" 2>&1; }" ||
        fail "${output}"
    assertContains "Bitwarden vault: 2 items, 2 attachments (not backed up: 2 items in organizations, 1 item in the trash)" \
        "${ stripAnsi "${output}"; }"
}

# The unencrypted vault must reach no file but those in secure temp storage. Bash keeps a here-string of 64 KB or more,
# and all that ${ } captures, in a file in TMPDIR, so jq (a stand-in) and bw must never be given one that holds a
# password as stdin or stdout. The files in secure temp storage, which have names, are allowed.

testVaultIsNotWrittenToTempFiles() {
    local home; newHome home
    local vault; newFakeVault vault
    local state; state="${ jq '.items += [range(400) | {id: "n\(.)", type: 2, name: "Login \(.)", folderId: null,
        attachments: [], login: {password: "made-up-secret-\(.)"}, notes: ("x" * 200)}]' "${vault}/state.json"; }"
    printf '%s\n' "${state}" > "${vault}/state.json"
    (( ${#state} > 65536 )) || fail "the vault must be larger than a pipe's buffer"

    local bin; bin="${ makeTempDir; }"
    local realJq; realJq="${ type -P jq; }"
    # lint-skip-start (a script)
    cat > "${bin}/jq" << EOF
#!/usr/bin/env bash
unnamed() { [[ -f /dev/fd/\$1 && \$(stat -L -c %h /dev/fd/\$1 2> /dev/null || stat -L -f %l /dev/fd/\$1) == 0 ]]; }
if [[ -z \${IN_FAKE_BW:-} ]]; then
    exec 9>&1 # within \$( ), 1 is its pipe
    unnamed 0 && { head -c 200000 > "\${FAKE_BW_DIR}/stdin"; exec < "\${FAKE_BW_DIR}/stdin"
                   grep -q made-up-secret "\${FAKE_BW_DIR}/stdin" && echo "jq stdin: \$*" >> "\${FAKE_BW_DIR}/in-files"; }
    if unnamed 9; then
        "${realJq}" "\$@" > "\${FAKE_BW_DIR}/stdout"; status=\$?
        grep -q made-up-secret "\${FAKE_BW_DIR}/stdout" && echo "jq stdout: \$*" >> "\${FAKE_BW_DIR}/in-files"
        cat "\${FAKE_BW_DIR}/stdout"; exit \${status}
    fi
fi
exec "${realJq}" "\$@"
EOF
    # lint-skip-end
    chmod +x "${bin}/jq" || fail
    local dir; dir="${ makeTempDir; }"
    local output
    output="${ runIn "${home}" "${vault}" env PATH="${bin}:${PATH}" valt backup bitwarden -i "${keyFile}" -o "${dir}" 2>&1; }" ||
        fail "${output}"
    assertNoVaultInFiles "${vault}"
    local target; newFakeVault target empty
    mkdir "${dir}/out" || fail
    output="${ runIn "${home}" "${target}" env PATH="${bin}:${PATH}" \
        valt restore "${ theBackup "${dir}"; }" -i "${keyFile}" -o "${dir}/out" 2>&1; }" || fail "${output}"
    assertNoVaultInFiles "${target}"
    assertRestored "${target}"
}

# Fails if the stand-in jq was given the vault in an unnamed file, or bw one for a command that outputs it (or the
# session key). bw's export during a backup goes to a file in secure temp storage. Args: vault

assertNoVaultInFiles() {
    [[ -f $1/in-files ]] || return 0
    local found; found="${ grep -E '^jq|^stdout: (list items|login|unlock|export --format)' "$1/in-files"; }"
    [[ -z ${found} ]] || fail "the vault must not be in a temp file: ${found}"
}

# If bw does not take the server, it would go on using the one set before

testServerNotSetFails() {
    local home; newHome home
    local vault; newFakeVault vault
    local output
    output="${ runIn "${home}" "${vault}" env FAKE_BW_FAIL='config server' \
        valt backup bitwarden -i "${keyFile}" -o "${ makeTempDir; }" 2>&1; }" && fail "it must fail if the server is not set"
    assertContains "could not set the Bitwarden server to https://vault.bitwarden.com: fake bw: config failed" \
        "${ stripAnsi "${output}"; }"
    grep -qE '^(login|unlock|export)' "${vault}/log" && fail "it must not log in: ${ cat "${vault}/log"; }"
    return 0
}

# Once the import has begun, a failed restore must say that the vault must be emptied; before that, it must not

testFailedRestoreSaysSo() {
    local home; newHome home
    local vault; newFakeVault vault
    local dir; dir="${ makeTempDir; }"
    runIn "${home}" "${vault}" valt backup bitwarden -i "${keyFile}" -o "${dir}" > /dev/null 2>&1 || fail "backup failed"
    local backup; backup="${ theBackup "${dir}"; }"
    local message='The restore did not finish, so the vault may hold only part of the backup.'
    local step target output
    for step in 'import' 'edit item' 'create attachment' 'create item'; do
        newFakeVault target empty
        output="${ runIn "${home}" "${target}" env FAKE_BW_FAIL="${step}" \
            valt restore "${backup}" -i "${keyFile}" 2>&1; }" && fail "the restore must fail (${step})"
        output="${ stripAnsi "${output}"; }"
        assertContains "${message}" "${output}" "${step}"
        assertContains "click Purge vault" "${output}" "${step}"
        assertContains "login at https://vault.bitwarden.com" "${output}" "${step}"
        assertEqual 'logout' "${ tail -n 1 "${target}/log"; }" "it must log out (${step})"
    done
    newFakeVault target empty
    output="${ runIn "${home}" "${target}" env FAKE_BW_FAIL='sync' valt restore "${backup}" -i "${keyFile}" 2>&1; }" &&
        fail "the restore must fail (sync)"
    [[ ${output} != *"did not finish"* ]] || fail "nothing had been restored: ${output}"
    output="${ runIn "${home}" "${target}" valt restore "${backup}" -i "${keyFile}" 2>&1; }" || fail "${output}"
    [[ ${output} != *"did not finish"* ]] || fail "it was restored: ${output}"
}

# If restored files could not be written, the vault must not be restored first

testRestoreChecksDirectoryFirst() {
    (( EUID )) || { echo "root can write anywhere: skipped"; return 0; }
    local home; newHome home
    local vault; newFakeVault vault
    local dir; dir="${ makeTempDir; }"
    echo 'tokens' > "${home}/Downloads/2fas-backup-20261119130716.2fas"
    runIn "${home}" "${vault}" valt backup bitwarden 2fas -y -i "${keyFile}" -o "${dir}" > /dev/null 2>&1 ||
        fail "backup failed"
    local backup; backup="${ theBackup "${dir}"; }"
    local target; newFakeVault target empty
    local output
    chmod 500 "${dir}" || fail
    output="${ runIn "${home}" "${target}" valt restore "${backup}" -i "${keyFile}" 2>&1; }" && fail "it must fail"
    output="${ stripAnsi "${output}"; }"
    assertContains "use --output-dir to say where restored files should go" "${output}"
    [[ ! -e ${target}/log ]] || fail "bw must not be used: ${ cat "${target}/log"; }"

    local out; out="${ makeTempDir; }"
    output="${ runIn "${home}" "${target}" valt restore "${backup}" -i "${keyFile}" -o "${out}" 2>&1; }" || fail "${output}"
    chmod 700 "${dir}" || fail
    assertRestored "${target}"
    assertEqual 'valt' "${ ls -A "${out}"; }"

    # A backup given by its name alone, in the current directory

    newFakeVault target empty
    output="${ cd "${dir}" && runIn "${home}" "${target}" valt restore "${backup##*/}" -i "${keyFile}" 2>&1; }" || fail "${output}"
    assertFile "${backup%.valt}-restored/valt/2fas/2fas-2026-11-19_13.07.16_UTC.2fas.age"
}

# Ctrl-c, then another, during the attachment downloads: valt must log out, and leave no unencrypted vault behind

testInterruptCleansUp() {
    command -v expect > /dev/null || { echo "expect is not installed: skipped"; return 0; }
    local home; newHome home
    local vault; newFakeVault vault
    local dir; dir="${ makeTempDir; }"
    # lint-skip-start (an expect script)
    cat > "${dir}/interrupt.exp" << 'EOF'
set timeout 120
spawn -noecho {*}$argv
expect {
    -re {\x1b\[6n} { send "\x1b\[10;1R"; exp_continue }
    "slow download" {}
    timeout { puts "TIMED OUT"; exit 9 }
}
sleep 0.5
send "\x03"
sleep 0.3
send "\x03"
expect {
    -re {\x1b\[6n} { send "\x1b\[10;1R"; exp_continue }
    eof { puts "exit=[lindex [wait] 3]" }
    timeout { puts "TIMED OUT"; exit 9 }
}
EOF
    # lint-skip-end
    local output
    output="${ env -u rayvnTest_NonInteractive HOME="${home}" FAKE_BW_DIR="${vault}" FAKE_BW_SLOW=1 TZ=UTC \
        expect "${dir}/interrupt.exp" valt backup bitwarden -i "${keyFile}" -o "${dir}" 2>&1; }"
    output="${ stripAnsi "${output}"; }"
    assertContains 'exit=1' "${output}"
    [[ ${output} != *'must be a positive integer'* ]] || fail "closing must not use a spinner: ${output}"
    [[ ${output} != *'Broken pipe'* ]] || fail "closing must not use a spinner: ${output}"
    assertEqual 'logout' "${ tail -n 1 "${vault}/log"; }" "it must log out: ${output}"
    local file; file="${ gsed -n 's/.*--output \(.*\)/\1/p' "${vault}/log" | head -n 1; }"
    [[ ${file} == */sources/* ]] || fail "no download was started: ${output}"
    [[ ! -e ${file%%/sources/*} ]] || fail "the unencrypted vault was left in ${file%%/sources/*}"
}

# A failed unlock, on a terminal (where there is a spinner), must log out and clean up

testFailedUnlockCleansUp() {
    command -v expect > /dev/null || { echo "expect is not installed: skipped"; return 0; }
    local home; newHome home
    local vault; newFakeVault vault
    local dir; dir="${ makeTempDir; }"
    # lint-skip-start (an expect script)
    cat > "${dir}/unlock.exp" << 'EOF'
set timeout 120
spawn -noecho {*}$argv
expect {
    -re {\x1b\[6n} { send "\x1b\[10;1R"; exp_continue }
    eof { puts "exit=[wait]" }
    timeout { puts "TIMED OUT"; exit 9 }
}
EOF
    # lint-skip-end
    local output
    output="${ env -u rayvnTest_NonInteractive HOME="${home}" FAKE_BW_DIR="${vault}" FAKE_BW_LOCKED=1 \
        BW_CLIENTID=user.fake BW_CLIENTSECRET=fake VALT_BITWARDEN_EMAIL=alex@example.com \
        expect "${dir}/unlock.exp" valt backup bitwarden -i "${keyFile}" -o "${dir}" 2>&1; }"
    output="${ stripAnsi "${output}"; }"
    assertContains 'wrong password' "${output}"
    [[ ${output} =~ exit=[0-9]+\ [^\ ]+\ 0\ 1 ]] || fail "it must exit with status 1: ${output}"
    assertEqual 'logout' "${ tail -n 1 "${vault}/log"; }" "it must log out"
}

source rayvn.up 'rayvn/test' 'rayvn/dependencies' 'valt/keys' 'valt/archive' 'valt/source' 'valt/bitwarden'
main "$@"

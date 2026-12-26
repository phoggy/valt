#!/usr/bin/env bash

main() {
    init "$@"

    testWeakPassphraseRejected
    testWeakPassphraseAllowed
    testStrongPassphraseAccepted
    testStrongPassphraseAcceptedOffline
    testWeakPassphraseRejectedOffline
    testForceKeepsKeysWhenRejected
    testForceReplacesKeys
    testForceKeepsReplacedKeys
    testUpdateSigning
    testUpdateSigningKeepsSignaturesAndFiles
    testUpdateSigningRefusesUpdatedKey
    testUpdateSigningRejectsCreationOptions
    testFailedKeygenLeavesNothing
    testUnwritablePublicKeyLeavesNothing
    testExistingKeySuggestsName
    testUncheckedKeySaysWhatIsLeft

    return 0
}

init() {
    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done

    # Check the strength of the supplied test passphrase, against a local copy of the HaveIBeenPwned range API.

    declare -gx rayvnTest_CheckKeyPassphraseStrength=1
    declare -g fakeApiDir; fakeApiDir="${ makeTempDir; }"
    mkdir "${fakeApiDir}/range" || fail
    declare -gx rayvnTest_PwnedApiUrl="file://${fakeApiDir}"

    declare -g weakPassphrase='password123'
    declare -g strongPassphrase='ribbon corridor gravel unbuckle mosaic salvage'
    addToFakeApi "${weakPassphrase}" 42
    addToFakeApi "${strongPassphrase}" 0
}

# Adds secret to the fake API with the given breach count (0 adds only an unrelated entry for its hash prefix).

addToFakeApi() {
    local secret="$1" count=$2
    local hash; hash="${ printf '%s' "${secret}" | sha1sum | cut -d' ' -f1 | tr '[:lower:]' '[:upper:]'; }"
    local rangeFile="${fakeApiDir}/range/${hash:0:5}"
    printf '%s:%d\r\n' '0000000000000000000000000000000000A' 7 >> "${rangeFile}"
    (( count )) && printf '%s:%d\r\n' "${hash:5}" "${count}" >> "${rangeFile}"
    return 0
}

# Runs 'valt keys' quietly, with the given passphrase and args, writing to dir.

valtKeys() {
    local passphrase="$1" dir="$2"; shift 2
    local -x rayvnTest_ValtKeyPassphrase="${passphrase}"
    valt keys -n test -o "${dir}" -q --no-pdf "$@" 2>&1
}

# Replacement keys are created in a hidden directory next to the old ones, which must always be removed.

assertNoStagingDir() {
    local staged; staged="${ compgen -G "$1/.test-new-*"; }"
    assertEqual '' "${staged}" "the staging directory must be removed"
}

testWeakPassphraseRejected() {
    local dir; dir="${ makeTempDir; }"
    local output; output="${ valtKeys "${weakPassphrase}" "${dir}"; }"
    assertContains "Passphrase rejected" "${output}"
    assertContains "Do NOT use" "${output}"
    assertFileDoesNotExist "${dir}/test.key"
    assertFileDoesNotExist "${dir}/test.pub"
}

testWeakPassphraseAllowed() {
    local dir; dir="${ makeTempDir; }"
    local output; output="${ valtKeys "${weakPassphrase}" "${dir}" --allow-weak-passphrase; }"
    assertEqual 0 $? "--allow-weak-passphrase must accept a weak passphrase: ${output}"
    assertFile "${dir}/test.key"
    assertFile "${dir}/test.pub"
}

testStrongPassphraseAccepted() {
    local dir; dir="${ makeTempDir; }"
    local output; output="${ valtKeys "${strongPassphrase}" "${dir}"; }"
    assertEqual 0 $? "a strong passphrase must be accepted: ${output}"
    assertFile "${dir}/test.key"
}

# When the breach check cannot run, a strong passphrase is accepted with a warning; a weak one is still rejected.

testStrongPassphraseAcceptedOffline() {
    local dir; dir="${ makeTempDir; }"
    local -x rayvnTest_PwnedApiUrl="file://${fakeApiDir}/missing"
    local output; output="${ valtKeys "${strongPassphrase}" "${dir}"; }"
    assertEqual 0 $? "a strong passphrase must be accepted when breaches cannot be checked: ${output}"
    assertContains "unable to check for breaches" "${output}"
    assertFile "${dir}/test.key"
}

testWeakPassphraseRejectedOffline() {
    local dir; dir="${ makeTempDir; }"
    local -x rayvnTest_PwnedApiUrl="file://${fakeApiDir}/missing"
    local output; output="${ valtKeys "${weakPassphrase}" "${dir}"; }"
    assertContains "Passphrase rejected" "${output}"
    assertFileDoesNotExist "${dir}/test.key"
}

testForceKeepsKeysWhenRejected() {
    local dir; dir="${ makeTempDir; }"
    valtKeys "${strongPassphrase}" "${dir}" > /dev/null || fail "initial keys failed"
    local before; before="${ cat "${dir}/test.pub"; }"
    local output; output="${ valtKeys "${weakPassphrase}" "${dir}" --force; }"
    assertContains "Passphrase rejected" "${output}"
    assertEqual "${before}" "${ cat "${dir}/test.pub"; }" "existing keys must be kept when replacement fails"
    assertFile "${dir}/test.key"
    assertNoStagingDir "${dir}"
}

testForceReplacesKeys() {
    local dir; dir="${ makeTempDir; }"
    valtKeys "${strongPassphrase}" "${dir}" > /dev/null || fail "initial keys failed"
    local before; before="${ cat "${dir}/test.pub"; }"
    local output; output="${ valtKeys "${strongPassphrase}" "${dir}" --force; }"
    assertEqual 0 $? "--force must succeed: ${output}"
    assertNotEqual "${before}" "${ cat "${dir}/test.pub"; }" "--force must replace the keys"
    assertNoStagingDir "${dir}"
    [[ ${output} != *"Operation not permitted"* ]] || fail "replacing keys must not report errors: ${output}"
}

# The replaced keys are kept, renamed, since files encrypted to the old key need it.

testForceKeepsReplacedKeys() {
    local dir; dir="${ makeTempDir; }"
    valtKeys "${strongPassphrase}" "${dir}" > /dev/null || fail "initial keys failed"
    local oldKey; oldKey="${ cat "${dir}/test.key"; }"
    local oldPub; oldPub="${ cat "${dir}/test.pub"; }"
    echo 'old paper key' > "${dir}/test-key.pdf" # a stand-in for the old key's paper key
    local output; output="${ valtKeys "${strongPassphrase}" "${dir}" --force; }"
    assertEqual 0 $? "--force must succeed: ${output}"
    local -a keptKeys=("${dir}"/test-replaced-*.key) keptPubs=("${dir}"/test-replaced-*.pub)
    local -a keptPaperKeys=("${dir}"/test-replaced-*-key.pdf)
    assertFile "${keptPaperKeys[0]}"
    assertEqual 'old paper key' "${ cat "${keptPaperKeys[0]}"; }" "the old key's paper key must be kept with it"
    assertFileDoesNotExist "${dir}/test-key.pdf"
    assertEqual 1 ${#keptKeys[@]} "one replaced key must be kept"
    assertFile "${keptKeys[0]}"
    assertFile "${keptPubs[0]}"
    assertEqual "${oldKey}" "${ cat "${keptKeys[0]}"; }" "the kept key must be the old one"
    assertEqual "${oldPub}" "${ cat "${keptPubs[0]}"; }" "the kept public key must be the old one"
    assertContains "Kept the previous key" "${output}"
}

# Copies the Ed25519 key made by valt 0.5 (test/fixtures) into a new dir, as ed25519.key and .pub, setting the named
# var to the dir; and runs 'valt keys --update-signing' on it.

newEd25519KeyDir() {
    local -n edDirRef=$1
    edDirRef="${ makeTempDir; }"
    cp "${valtHome}/test/fixtures/ed25519.key" "${valtHome}/test/fixtures/ed25519.pub" "${edDirRef}/" || fail
}

updateSigning() {
    local dir="$1"; shift
    local -x rayvnTest_ValtKeyPassphrase='valt-test-passphrase-12345'
    valt keys --update-signing -n ed25519 -o "${dir}" --no-pdf "$@" 2>&1
}

testUpdateSigning() {
    local dir; newEd25519KeyDir dir
    local oldRecipient; oldRecipient="${ recipient "${dir}/ed25519.pub"; }"
    local output; output="${ updateSigning "${dir}"; }"
    assertEqual 0 $? "--update-signing must succeed: ${output}"
    output="${ stripAnsi "${output}"; }"
    assertContains "(post-quantum, SLH-DSA), replacing DC0E47FA730A43C0 (Ed25519)" "${output}"

    # The previous files are kept, unchanged; the new ones have the new signing key, the old public one and the age key

    local -a keptKeys=("${dir}"/ed25519-before-update-*.key) keptPubs=("${dir}"/ed25519-before-update-*.pub)
    assertEqual 1 ${#keptKeys[@]} "the previous key must be kept"
    assertTrue "the kept key must be the old one" cmp -s "${valtHome}/test/fixtures/ed25519.key" "${keptKeys[0]}"
    assertTrue "the kept public key must be the old one" cmp -s "${valtHome}/test/fixtures/ed25519.pub" "${keptPubs[0]}"
    assertTrue "the new public key must have the SLH-DSA key" grep -qF '# [minisign2.pub] ' "${dir}/ed25519.pub"
    assertTrue "the new public key must keep the Ed25519 key" \
        grep -qF '# [minisign.pub] RWTAQwpz+kcO3HJ3wCZIQgOEnCKR+TAt4oHamDmt1Y/ARE3DKjnJCk2V' "${dir}/ed25519.pub"
    assertEqual "${oldRecipient}" "${ recipient "${dir}/ed25519.pub"; }" "the age key must be unchanged"
    local -x rayvnTest_ValtKeyPassphrase='valt-test-passphrase-12345'
    assertTrue "the updated keys must verify" verifyValtKeys "${dir}/ed25519.pub" "${dir}/ed25519.key"
    assertEqual '' "${ compgen -G "${dir}/.ed25519-update-*"; }" "the staging directory must be removed"
}

testUpdateSigningKeepsSignaturesAndFiles() {
    local dir; newEd25519KeyDir dir
    local -x rayvnTest_ValtKeyPassphrase='valt-test-passphrase-12345'
    echo 'before the update' > "${dir}/old.txt"
    encrypt "${dir}/old.txt" -R "${dir}/ed25519.pub" -o "${dir}/old.txt.age" || fail
    signFile "${dir}/ed25519.key" "${dir}/old.txt.age"
    updateSigning "${dir}" > /dev/null || fail "--update-signing failed"

    # What was encrypted and signed before still decrypts and verifies, with either key file

    assertEqual 'before the update' "${ decrypt -i "${dir}/ed25519.key" "${dir}/old.txt.age"; }"
    verifyFileSignature "${dir}/ed25519.pub" "${dir}/old.txt.age"
    verifyFileSignature "${dir}/ed25519.key" "${dir}/old.txt.age"
    verifyFileSignature "${dir}/ed25519.pub" "${valtHome}/test/fixtures/ed25519-signed.txt"

    # New signatures are post-quantum

    echo 'after the update' > "${dir}/new.txt"
    signFile "${dir}/ed25519.key" "${dir}/new.txt"
    assertFile "${dir}/new.txt.minisig2"
    verifyFileSignature "${dir}/ed25519.pub" "${dir}/new.txt"
}

testUpdateSigningRefusesUpdatedKey() {
    local dir; newEd25519KeyDir dir
    updateSigning "${dir}" > /dev/null || fail "--update-signing failed"
    local before; before="${ makeTempFile; }"
    cp "${dir}/ed25519.key" "${before}" || fail
    local output; output="${ updateSigning "${dir}"; }"
    assertContains "already signs with a post-quantum key" "${output}"
    assertTrue "the key must be unchanged" cmp -s "${before}" "${dir}/ed25519.key"
    local -a kept=("${dir}"/ed25519-before-update-*.key)
    assertEqual 1 ${#kept[@]} "no further copy must be kept"

    # Without its public key, the private key says so

    rm "${dir}/ed25519.pub" || fail
    output="${ updateSigning "${dir}"; }" && fail "updating an updated key must fail: ${output}"
    assertContains "already has a post-quantum signing key" "${ stripAnsi "${output}"; }"
    return 0
}

testUpdateSigningRejectsCreationOptions() {
    local dir; newEd25519KeyDir dir
    local output; output="${ updateSigning "${dir}" --force; }" && fail "--force must be rejected"
    assertContains "--force cannot be used with --update-signing" "${output}"
    assertTrue "the key must be unchanged" cmp -s "${valtHome}/test/fixtures/ed25519.key" "${dir}/ed25519.key"
    return 0
}

# A key must not be written unless age-keygen made one

testFailedKeygenLeavesNothing() {
    local bin dir body output; bin="${ makeTempDir; }"
    for body in 'echo "flag provided but not defined: -pq" >&2; exit 2' 'exit 0' \
                'echo "# created: 2026-12-23T00:00:00Z"; echo "# public key: age1pqtest"'; do
        dir="${ makeTempDir; }"
        printf '#!/usr/bin/env bash\n%s\n' "${body}" > "${bin}/age-keygen"
        chmod +x "${bin}/age-keygen"
        output="${ PATH="${bin}:${PATH}" rayvnTest_ValtKeyPassphrase="${strongPassphrase}" bash -c \
            'source rayvn.up "valt/keys"; newValtKeys test "$1"' - "${dir}" 2>&1; }"
        assertNotEqual 0 $? "must fail when age-keygen does: ${body}"
        assertContains "age-keygen" "${output}"
        assertEqual '' "${ ls -A "${dir}"; }"
    done
}

testUnwritablePublicKeyLeavesNothing() {
    local dir; dir="${ makeTempDir; }"
    mkdir "${dir}/test.pub" # so that it cannot be written
    local output; output="${ rayvnTest_ValtKeyPassphrase="${strongPassphrase}" bash -c \
        'source rayvn.up "valt/keys"; newValtKeys test "$1"' - "${dir}" 2>&1; }"
    assertNotEqual 0 $?
    assertContains "could not write" "${output}"
    assertEqual 'test.pub' "${ ls -A "${dir}"; }" "only the directory made here may be there"
}

testExistingKeySuggestsName() {
    local dir output; dir="${ makeTempDir; }"
    touch "${dir}/work.key"
    output="${ rayvnTest_ValtKeyPassphrase="${strongPassphrase}" valt keys -o "${dir}" -n work -q --no-pdf 2>&1; }"
    assertNotEqual 0 $?
    assertContains 'give it a name of its own with --name' "${output}"
}

# If the check of a new key stops (here, as minisign fails then), the key is kept, and what is left to do is said

testUncheckedKeySaysWhatIsLeft() {
    local dir bin output; dir="${ makeTempDir; }"; bin="${ makeTempDir; }"
    printf '%s\n' '#!/usr/bin/env bash' '[[ $1 == --decrypt || $1 == -d ]] && exit 1' "exec ${ type -P age; } \"\$@\"" > "${bin}/age"
    chmod +x "${bin}/age"
    output="${ PATH="${bin}:${PATH}" rayvnTest_ValtKeyPassphrase="${strongPassphrase}" \
        valt keys -o "${dir}" -n work --no-advice --default 2>&1; }"
    assertNotEqual 0 $? "${output}"
    assertFile "${dir}/work.key"
    output="${ stripAnsi "${output}"; }"
    assertContains 'The key was made, but the rest was not done' "${output}"
    assertContains "valt default-key ${dir}/work.key" "${output}"
    assertContains "valt verify -i ${dir}/work.key" "${output}"
    assertContains "valt paper ${dir}/work.key" "${output}"

    output="${ PATH="${bin}:${PATH}" rayvnTest_ValtKeyPassphrase="${strongPassphrase}" \
        valt keys -o "${dir}" -n other --no-advice --no-default --no-pdf 2>&1; }"
    assertContains 'valt verify -i' "${output}"
    [[ ${output} != *'valt default-key'* && ${output} != *'valt paper'* ]] || fail "only what was asked for is left: ${output}"
}

source rayvn.up 'rayvn/test' 'valt/keys'
main "$@"

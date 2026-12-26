#!/usr/bin/env bash

main() {
    init "$@"

    testVerifyDefaultPublicKey
    testVerifyWithoutPublicKey
    testVerifyMismatchedPublicKey
    testVerifyWrongPassphrase
    testVerifyIgnoresAgeProgressNotes
    testVerifyArchive
    testVerifyArchiveFromAnotherKey
    testVerifyFromSomeoneElse
    testVerifySignedFile
    testVerifyUnsignedArmoredFile
    testVerifyFileForAnotherKey
    testVerifyFileWithBadSignature
    testVerifyChangedFile
    testVerifyDecryptsWhatItChecked
    testVerifyUncheckedSignature
    testVerifyUncheckedArchive
    testVerifyChangedArchive
    testVerifyRejectsOtherFiles

    return 0
}

init() {
    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done

    declare -gx rayvnTest_ValtKeyPassphrase='valt-test-passphrase-12345'
    skipKeyPassphraseAdvice=1
    allowWeakKeyPassphrase=1

    declare -g keyDir pubFile keyFile otherPubFile otherKeyFile
    keyDir="${ makeTempDir; }"
    newValtKeys 'test' "${keyDir}" pubFile keyFile
    newValtKeys 'other' "${keyDir}" otherPubFile otherKeyFile
}

# Creates a secure archive signed with the given key, setting the named var to its path.

newArchive() {
    local -n archiveRef=$1
    local signingKey="$2" recipientFile="$3"
    local inputDir; inputDir="${ makeTempDir; }"
    echo 'content' > "${inputDir}/file.txt"
    local outputDir; outputDir="${ makeTempDir; }"
    archiveRef="${ newSecureArchive -C "${inputDir}" file.txt -i "${signingKey}" -R "${recipientFile}" -n test -o "${outputDir}"; }"
}

testVerifyDefaultPublicKey() {
    local output; output="${ valt verify -i "${keyFile}" 2>&1; }"
    assertEqual 0 $? "verify must succeed: ${output}"
    assertContains "decrypts with its passphrase" "${output}"
    assertContains "test.pub matches the private key" "${output}"
}

testVerifyWithoutPublicKey() {
    local dir; dir="${ makeTempDir; }"
    cp "${keyFile}" "${dir}/lonely.key" || fail
    local output; output="${ valt verify -i "${dir}/lonely.key" 2>&1; }"
    assertEqual 0 $? "verify of a key with no public key must succeed: ${output}"
    assertContains "decrypts with its passphrase" "${output}"
    assertContains "No public key was found" "${output}"
}

testVerifyMismatchedPublicKey() {
    local output; output="${ valt verify -i "${keyFile}" "${otherPubFile}" 2>&1; }"
    assertNotEqual 0 $? "verify against another public key must fail"
    assertContains "does not match" "${output}"
}

testVerifyWrongPassphrase() {
    local output; output="${ rayvnTest_ValtKeyPassphrase='wrong-passphrase' valt verify -i "${keyFile}" 2>&1; }"
    assertNotEqual 0 $? "verify with the wrong passphrase must fail"
    assertContains "incorrect passphrase" "${output}"
}

# age prints "age: waiting on batchpass plugin..." when its passphrase plugin is slow (e.g. on a busy machine); that
# must not fail the operation. A stand-in age prints it, then runs the real one.

testVerifyIgnoresAgeProgressNotes() {
    local binDir; binDir="${ makeTempDir; }"
    local realAge; realAge="${ command -v age; }"
    printf '%s\n' '#!/usr/bin/env bash' "echo 'age: waiting on batchpass plugin...' >&2" "exec '${realAge}' \"\$@\"" \
        > "${binDir}/age" || fail
    chmod +x "${binDir}/age" || fail
    local output; output="${ PATH="${binDir}:${PATH}" valt verify -i "${keyFile}" 2>&1; }"
    assertEqual 0 $? "a slow plugin note must not fail verify: ${output}"
    assertContains "decrypts with its passphrase" "${output}"
}

testVerifyArchive() {
    local archive; newArchive archive "${keyFile}" "${pubFile}"
    local output; output="${ valt verify -i "${keyFile}" "${archive}" 2>&1; }"
    assertEqual 0 $? "verify of an archive must succeed: ${output}"
    assertContains "matches the private key" "${output}"
    assertContains "Signatures verified for" "${output}"
}

testVerifyArchiveFromAnotherKey() {
    local archive; newArchive archive "${otherKeyFile}" "${pubFile}"
    local output; output="${ valt verify -i "${keyFile}" "${archive}" 2>&1; }"
    assertNotEqual 0 $? "verify of an archive signed with another key must fail"
    [[ ${output} != *"Signatures verified"* ]] || fail "an archive signed with another key must not verify"
}

testVerifyFromSomeoneElse() {
    local archive; newArchive archive "${otherKeyFile}" "${pubFile}"
    local file; newEncryptedFile file "${pubFile}" secret.txt.age
    signFile "${otherKeyFile}" "${file}"
    local output; output="${ valt verify -i "${keyFile}" --from "${otherPubFile}" "${archive}" "${file}" 2>&1; }"
    assertEqual 0 $? "verify --from must succeed: ${output}"
    output="${ stripAnsi "${output}"; }"
    assertContains "Signatures verified for" "${output}"
    assertContains "its signature verifies: made with the key of" "${output}"
}

# Creates a file encrypted to recipientFile, setting the named var to its path. Optional args are passed to encrypt.

newEncryptedFile() {
    local -n encryptedRef=$1
    local recipientFile="$2" name="$3"; shift 3
    local dir; dir="${ makeTempDir; }"
    echo 'secret content' > "${dir}/plain.txt"
    encrypt "${dir}/plain.txt" -R "${recipientFile}" "$@" -o "${dir}/${name}" || fail
    encryptedRef="${dir}/${name}"
}

testVerifySignedFile() {
    local file; newEncryptedFile file "${pubFile}" secret.txt.age
    signFile "${keyFile}" "${file}"
    local output; output="${ valt verify -i "${keyFile}" "${file}" 2>&1; }"
    assertEqual 0 $? "verify of a signed file must succeed: ${output}"
    assertContains "decrypts with the private key, and its signature verifies" "${output}"
}

testVerifyUnsignedArmoredFile() {
    local file; newEncryptedFile file "${pubFile}" secret.enc --armor
    local output; output="${ valt verify -i "${keyFile}" "${file}" 2>&1; }"
    assertEqual 0 $? "verify of an unsigned file must succeed: ${output}"
    assertContains "No signature found" "${output}"
    assertContains "secret.enc decrypts with the private key." "${output}"
}

testVerifyFileForAnotherKey() {
    local file; newEncryptedFile file "${otherPubFile}" other.age
    local output; output="${ valt verify -i "${keyFile}" "${file}" 2>&1; }"
    assertNotEqual 0 $? "verify of a file encrypted to another key must fail"
    [[ ${output} != *"decrypts with the private key"* ]] || fail "a file for another key must not be reported as decrypting"
}

testVerifyFileWithBadSignature() {
    local file; newEncryptedFile file "${pubFile}" signed.age
    signFile "${otherKeyFile}" "${file}"
    local output; output="${ valt verify -i "${keyFile}" "${file}" 2>&1; }"
    assertNotEqual 0 $? "verify of a file signed with another key must fail"
    output="${ stripAnsi "${output}"; }"
    assertContains "not signed with your key" "${output}"
    assertContains "--from THEIR.pub" "${output}" "it must say what to do"
}

testVerifyChangedFile() {
    local file; newEncryptedFile file "${pubFile}" signed.age
    signFile "${keyFile}" "${file}"
    echo 'more' >> "${file}"
    local output; output="${ valt verify -i "${keyFile}" "${file}" 2>&1; }"
    assertNotEqual 0 $? "verify of a changed file must fail"
    output="${ stripAnsi "${output}"; }"
    assertContains "has changed since it was signed" "${output}"
    assertContains "Signature verification failed" "${output}"
}

# If the file is replaced once its signature is checked, e.g. by one that cannot be decrypted, that must not matter

testVerifyDecryptsWhatItChecked() {
    local file; newEncryptedFile file "${pubFile}" signed.age
    signFile "${keyFile}" "${file}"
    local shimDir; shimDir="${ makeTempDir; }"
    cat > "${shimDir}/minisign" << EOF
#!/usr/bin/env bash
"${ command -v minisign; }" "\$@"; status=\$?
[[ " \$* " == *" -V "*signed.age* ]] && echo replaced > "${file}"
exit \${status}
EOF
    chmod +x "${shimDir}/minisign"
    local output; output="${ PATH="${shimDir}:${PATH}" valt verify -i "${keyFile}" "${file}" 2>&1; }"
    assertEqual 0 $? "it must succeed: ${output}"
    assertEqual 'replaced' "${ cat "${file}"; }" "it must have been replaced, or this tests nothing"
    assertContains "its signature verifies" "${ stripAnsi "${output}" | tr '\n' ' '; }"
}

# minisign 0.12 cannot check a post-quantum signature, here one that is wrong, so valt must not say that it verifies

testVerifyUncheckedSignature() {
    local file; newEncryptedFile file "${pubFile}" signed.age
    signFile "${otherKeyFile}" "${file}"
    local bin; bin="${ makeTempDir; }"
    printf '#!/usr/bin/env bash\necho "minisign 0.12"\n' > "${bin}/minisign"
    chmod +x "${bin}/minisign" || fail
    local lonely; lonely="${ makeTempDir; }/lonely.key" # without its .pub, which minisign would be needed to check
    cp "${keyFile}" "${lonely}" || fail
    local output; output="${ PATH="${bin}:${PATH}" valt verify -i "${lonely}" "${file}" 2>&1; }"
    output="${ stripAnsi "${output}"; }"
    assertContains "was not verified" "${output}"
    assertContains "decrypts with the private key, but its signature was not checked." "${output}"
    [[ ${output} != *"signature verifies"* ]] || fail "the signature was not checked: ${output}"
}

# If an archive's signatures cannot be checked, it must not be said that they are wrong

testVerifyUncheckedArchive() {
    local archive; newArchive archive "${keyFile}" "${pubFile}"
    local bin; bin="${ makeTempDir; }"
    printf '#!/usr/bin/env bash\necho "minisign 0.12"\n' > "${bin}/minisign"
    chmod +x "${bin}/minisign" || fail
    local output; output="${ PATH="${bin}:${PATH}" valt archive verify -i "${keyFile}" "${archive}" 2>&1; }"
    assertNotEqual 0 $? "verify of an archive that cannot be checked must fail"
    output="${ stripAnsi "${output}"; }"
    assertContains "needs minisign 2.0 or later" "${output}"
    assertContains "could not verify the signatures of ${archive}" "${output}"
    [[ ${output} != *"not verify for"* && ${output} != *changed* ]] || fail "nothing is known to be wrong: ${output}"
}

# A changed archive is refused with a reason, naming the archive

testVerifyChangedArchive() {
    local archive; newArchive archive "${keyFile}" "${pubFile}"
    local dir; dir="${ makeTempDir; }"
    tar xJf "${archive}" -C "${dir}" || fail
    echo 'more' >> "${dir}/encrypted.tar.xz.age"
    tar cJf "${dir}/changed.valt" -C "${dir}" encrypted.tar.xz.age encrypted.tar.xz.age.minisig2 minisign2.pub age.pub README.txt || fail
    local output; output="${ valt verify -i "${keyFile}" "${dir}/changed.valt" 2>&1; }"
    assertNotEqual 0 $? "verify of a changed archive must fail"
    output="${ stripAnsi "${output}"; }"
    assertContains "has changed since it was signed" "${output}"
    assertContains "could not verify the signatures of ${dir}/changed.valt" "${output}"
}

testVerifyRejectsOtherFiles() {
    local file; file="${ makeTempFile notes.txt; }"
    echo 'plain text' > "${file}"
    local output; output="${ valt verify -i "${keyFile}" "${file}" 2>&1; }"
    assertContains "not a public key (.pub), encrypted file or secure archive (.valt)" "${output}"
}

source rayvn.up 'rayvn/test' 'valt/keys' 'valt/archive' 'valt/encrypt' 'valt/sign'
main "$@"

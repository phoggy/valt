#!/usr/bin/env bash

main() {
    init "$@"

    testSignFile
    testVerifyFileSignature
    testVerifyWithPublicKey
    testVerifyFailsOnModifiedFile
    testVerifyFailsOnMissingSignature
    testCustomSignatureFile
    testSignatureIsPostQuantum
    testEd25519KeySignsAndVerifies
    testVerifyEd25519Fixture
    testVerifyWithKeyOfOtherKindFails
    testFindSignatureFilePrefersPostQuantum
    testRemoveSignatureFiles
    testOldMinisignCannotCheckPostQuantum
    testSigningKeyIsNotWrittenToDisk
    testSigningLeavesNoTempDir

    return 0
}

init() {
    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done

    rayvnTest_ValtKeyPassphrase='valt-test-passphrase-12345'
    skipKeyPassphraseAdvice=1
    declare -g testKeyDir pubFile keyFile testFile fixturesDir
    fixturesDir="${valtHome}/test/fixtures"
    testKeyDir="${ makeTempDir; }"
    newValtKeys 'test' "${testKeyDir}" pubFile keyFile
    testFile="${ makeTempFile test.txt; }"
    echo 'The quick brown fox jumps over the lazy dog.' > "${testFile}"
}

testSignFile() {
    signFile "${keyFile}" "${testFile}"
    assertFile "${testFile}.minisig2"
    assertTrue "signature file must be non-empty" test -s "${testFile}.minisig2"
}

testVerifyFileSignature() {
    signFile "${keyFile}" "${testFile}"
    verifyFileSignature "${keyFile}" "${testFile}"
}

testVerifyWithPublicKey() {
    signFile "${keyFile}" "${testFile}"
    verifyFileSignature "${pubFile}" "${testFile}"
}

testVerifyFailsOnModifiedFile() {
    signFile "${keyFile}" "${testFile}"
    echo 'tampered' >> "${testFile}"
    ( verifyFileSignature "${keyFile}" "${testFile}" ) 2> /dev/null && fail "verification must fail on modified file"
    return 0
}

testVerifyFailsOnMissingSignature() {
    local unsignedFile; unsignedFile="${ makeTempFile unsigned.txt; }"
    echo 'unsigned content' > "${unsignedFile}"
    ( verifyFileSignature "${keyFile}" "${unsignedFile}" ) 2> /dev/null && fail "verification must fail with no signature file"
    return 0
}

testCustomSignatureFile() {
    local sigFile; sigFile="${ makeTempFile test.sig; }"
    signFile "${keyFile}" "${testFile}" "${sigFile}"
    assertFile "${sigFile}"
    verifyFileSignature "${keyFile}" "${testFile}" "${sigFile}"
}

testSignatureIsPostQuantum() {
    signFile "${keyFile}" "${testFile}"
    assertEqual 'slh-dsa' "${ minisignAlgorithm "${testFile}.minisig2"; }"
    local signingPubFile; publicSigningKeyToTempFile "${pubFile}" signingPubFile
    assertEqual 'slh-dsa' "${ minisignAlgorithm "${signingPubFile}"; }"
}

# A key made by valt 0.5 or earlier has an Ed25519 signing key, and makes FILE.minisig

testEd25519KeySignsAndVerifies() {
    local file; file="${ makeTempFile ed.txt; }"
    echo 'signed with an old key' > "${file}"
    signFile "${fixturesDir}/ed25519.key" "${file}"
    assertFile "${file}.minisig"
    assertFileDoesNotExist "${file}.minisig2"
    assertEqual 'ed25519' "${ minisignAlgorithm "${file}.minisig"; }"
    verifyFileSignature "${fixturesDir}/ed25519.pub" "${file}"
    verifyFileSignature "${fixturesDir}/ed25519.key" "${file}"
}

# A signature made with that key by minisign 0.12

testVerifyEd25519Fixture() {
    verifyFileSignature "${fixturesDir}/ed25519.pub" "${fixturesDir}/ed25519-signed.txt"
}

testVerifyWithKeyOfOtherKindFails() {
    local output
    output="${ ( verifyFileSignature "${pubFile}" "${fixturesDir}/ed25519-signed.txt" ) 2>&1; }" &&
        fail "verifying an Ed25519 signature with an SLH-DSA key must fail"
    assertContains "different key" "${output}"
    signFile "${keyFile}" "${testFile}"
    output="${ ( verifyFileSignature "${fixturesDir}/ed25519.pub" "${testFile}" ) 2>&1; }" &&
        fail "verifying an SLH-DSA signature with an Ed25519 key must fail"
    assertContains "different key" "${output}"
    return 0
}

testFindSignatureFilePrefersPostQuantum() {
    local file; file="${ makeTempFile find.txt; }"
    ( findSignatureFile "${file}" > /dev/null ) && fail "must find no signature file"
    touch "${file}.minisig"
    assertEqual "${file}.minisig" "${ findSignatureFile "${file}"; }"
    touch "${file}.minisig2"
    assertEqual "${file}.minisig2" "${ findSignatureFile "${file}"; }"
}

testRemoveSignatureFiles() {
    local file; file="${ makeTempFile remove.txt; }"
    touch "${file}.minisig" "${file}.minisig2"
    removeSignatureFiles "${file}"
    assertFileDoesNotExist "${file}.minisig"
    assertFileDoesNotExist "${file}.minisig2"
    assertFile "${file}"
}

# minisign 0.12 and earlier cannot check SLH-DSA signatures, which is said plainly, but can still check Ed25519 ones

testOldMinisignCannotCheckPostQuantum() {
    local shimDir; shimDir="${ makeTempDir; }"
    local realMinisign; realMinisign="${ command -v minisign; }"
    printf '#!/usr/bin/env bash
[[ $1 == -v ]] && { echo "minisign 0.12"; exit 0; }
exec "%s" "$@"
' "${realMinisign}"         > "${shimDir}/minisign"
    chmod +x "${shimDir}/minisign"
    signFile "${keyFile}" "${testFile}"
    local output
    output="${ ( PATH="${shimDir}:${PATH}"; verifyFileSignature "${keyFile}" "${testFile}" ) 2>&1; }" &&
        fail "checking an SLH-DSA signature with minisign 0.12 must fail"
    assertContains "needs minisign 2.0 or later" "${output}"
    assertContains "this is minisign 0.12" "${output}"
    ( PATH="${shimDir}:${PATH}"; verifyFileSignature "${fixturesDir}/ed25519.pub" "${fixturesDir}/ed25519-signed.txt" ) ||
        fail "minisign 0.12 must still check Ed25519 signatures"
    ( PATH="${shimDir}:${PATH}"; minisignSupports slh-dsa ) && fail "minisign 0.12 must not support SLH-DSA"
    return 0
}

# minisign must be given the private key in a pipe, not a file, and age's output, the decrypted key, must go to one

testSigningKeyIsNotWrittenToDisk() {
    local shimDir; shimDir="${ makeTempDir; }"
    local log="${shimDir}/log"
    # lint-skip-start (scripts)
    cat > "${shimDir}/minisign" << EOF
#!/usr/bin/env bash
for (( i = 1; i < \$#; i++ )); do
    [[ \${!i} == -S ]] && signing=1
    [[ \${!i} == -s ]] && { n=\$(( i + 1 )); key="\${!n}"; }
done
if [[ -n \${signing:-} ]]; then [[ -p \${key} ]] && echo "key in a pipe" >> "${log}" || echo "KEY IN A FILE: \${key}" >> "${log}"; fi
exec "${ type -P minisign; }" "\$@"
EOF
    cat > "${shimDir}/age" << EOF
#!/usr/bin/env bash
[[ -f /dev/fd/1 ]] && echo "AGE OUTPUT IN A FILE" >> "${log}"
exec "${ type -P age; }" "\$@"
EOF
    # lint-skip-end
    chmod +x "${shimDir}"/* || fail
    ( PATH="${shimDir}:${PATH}"; signFile "${keyFile}" "${testFile}" ) || fail "could not sign"
    assertEqual 'key in a pipe' "${ cat "${log}"; }"
    verifyFileSignature "${pubFile}" "${testFile}"
}

# On disk, where nothing sweeps them, no session temp directory may be left, e.g. one made in a subshell

testSigningLeavesNoTempDir() {
    local dir; dir="${ makeTempDir; }"
    # lint-skip-start (a script)
    cat > "${dir}/mktemp" << EOF
#!/usr/bin/env bash
"${ type -P mktemp; }" "\$@" | tee -a "${dir}/made"
EOF
    # lint-skip-end
    chmod +x "${dir}/mktemp" || fail
    env PATH="${dir}:${PATH}" RAYVN_TMP_PATH="${dir}/none" rayvnTest_ValtKeyPassphrase="${rayvnTest_ValtKeyPassphrase}" \
        bash -c "source rayvn.up 'valt/sign'; signFile \"\$@\"" sign "${keyFile}" "${testFile}" > /dev/null 2>&1 ||
        fail "could not sign"
    assertFile "${dir}/made"
    local made
    while IFS= read -r made; do
        [[ ! -e ${made} ]] || fail "left behind: ${made}"
    done < "${dir}/made"
}

source rayvn.up 'rayvn/test' 'valt/sign'
main "$@"

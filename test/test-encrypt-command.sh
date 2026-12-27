#!/usr/bin/env bash

main() {
    init "$@"

    # encrypt
    testEncryptDefaults
    testEncryptRemindsPaperKey
    testEncryptRecipientBeforeFile
    testEncryptRecipientFiles
    testEncryptNoSelf
    testEncryptRejectsMixedRecipients
    testEncryptIgnoresDuplicateRecipients
    testEncryptNoSelfRequiresRecipient
    testEncryptMissingSelfPublicKey
    testRefusesChangedPublicKey
    testEncryptRejectsDirectory
    testEncryptRefusesExistingOutput
    testEncryptForceOverwrites
    testEncryptNoSign
    testEncryptStandardOutput
    testEncryptStandardOutputRequiresNoSign
    testEncryptArmor
    testEncryptVerifyAndDelete
    testEncryptVerifyStoresNothing
    testEncryptVerifyFailureKeepsOriginal
    testEncryptDeleteRequiresVerify
    testEncryptVerifyRejectsNoSelf
    testDashNames
    testControlCharacterNames
    testFailedSigningLeavesNothing
    testInterruptedSigningLeavesNothing
    testForceRemovesOtherSignature
    testForceReplacesReadOnlySignature
    testSigningNeedsFile
    testInterruptedArchiveLeavesNothing

    # archive
    testArchiveRequiresSubcommand
    testArchiveCreateRequiresInput
    testArchiveCreateVerifyExtract
    testArchiveOddNames
    testMistypedOptions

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
    skipReadPasswordStrength=1

    declare -g keyDir pubFile keyFile otherPubFile otherKeyFile otherRecipient
    keyDir="${ makeTempDir; }"
    newValtKeys 'test' "${keyDir}" pubFile keyFile
    newValtKeys 'other' "${keyDir}" otherPubFile otherKeyFile
    otherRecipient="${ recipient "${otherPubFile}"; }"
}

# Creates secret.txt in a new directory, setting the named var to its path.

newPlainFile() {
    local -n plainFileRef=$1
    local dir; dir="${ makeTempDir; }"
    echo 'secret content' > "${dir}/secret.txt"
    plainFileRef="${dir}/secret.txt"
}

# Succeeds if keyFile decrypts encryptedFile to 'secret content'.

decryptsWith() {
    local keyFile="$1" encryptedFile="$2"
    local decrypted; decrypted="${ ( decrypt -i "${keyFile}" "${encryptedFile}" ) 2> /dev/null; }" || return 1
    [[ ${decrypted} == 'secret content' ]]
}

# ---- encrypt ----

testEncryptDefaults() {
    local file; newPlainFile file
    local output; output="${ valt encrypt -i "${keyFile}" "${file}" 2>&1; }"
    assertEqual 0 $? "encrypt must succeed: ${output}"
    assertFile "${file}.age"
    assertFile "${file}.age.minisig2"
    assertFile "${file}"
    assertTrue "self must be a recipient by default" decryptsWith "${keyFile}" "${file}.age"
    assertTrue "signature must verify with own key" verifyFileSignature "${keyFile}" "${file}.age"

    rm "${file}" || fail
    output="${ valt decrypt -i "${keyFile}" "${file}.age" 2>&1; }"
    assertEqual 0 $? "valt decrypt must succeed: ${output}"
    [[ ${output} != *"No signature found"* ]] || fail "signed file must not warn about a missing signature"
    assertEqual 'secret content' "${ cat "${file}"; }"
}

# The default key's missing paper key is reported to someone at a terminal (the answers hook stands in for one), but not
# in a script.

testEncryptRemindsPaperKey() {
    local file; newPlainFile file
    local output; output="${ VALT_KEY_FILE="${keyFile}" rayvnTest_PaperKeyAnswers='yes' valt encrypt "${file}" 2>&1; }"
    assertContains "No paper key backup exists" "${output}"

    newPlainFile file
    output="${ VALT_KEY_FILE="${keyFile}" valt encrypt "${file}" 2>&1; }"
    [[ ${output} != *"paper key"* ]] || fail "a script must not be reminded about the paper key: ${output}"
}

testEncryptRecipientBeforeFile() {
    local file; newPlainFile file
    local output; output="${ valt encrypt -i "${keyFile}" -r "${otherRecipient}" "${file}" 2>&1; }"
    assertEqual 0 $? "encrypt with -r before FILE must succeed: ${output}"
    assertTrue "self must be a recipient" decryptsWith "${keyFile}" "${file}.age"
    assertTrue "-r recipient must be a recipient" decryptsWith "${otherKeyFile}" "${file}.age"
}

testEncryptRecipientFiles() {
    local file; newPlainFile file
    local output; output="${ valt encrypt -i "${keyFile}" --no-self -R "${pubFile}" -R "${otherPubFile}" "${file}" 2>&1; }"
    assertEqual 0 $? "encrypt with repeated -R must succeed: ${output}"
    assertTrue "first -R must be a recipient" decryptsWith "${keyFile}" "${file}.age"
    assertTrue "second -R must be a recipient" decryptsWith "${otherKeyFile}" "${file}.age"
}

testEncryptNoSelf() {
    local file; newPlainFile file
    local output; output="${ valt encrypt -i "${keyFile}" --no-self -r "${otherRecipient}" "${file}" 2>&1; }"
    assertEqual 0 $? "encrypt --no-self must succeed: ${output}"
    assertFalse "self must not be a recipient" decryptsWith "${keyFile}" "${file}.age"
    assertTrue "-r recipient must be a recipient" decryptsWith "${otherKeyFile}" "${file}.age"
    assertTrue "--no-self must still sign with the identity" verifyFileSignature "${keyFile}" "${file}.age"
}

# age refuses to mix post-quantum (valt) and classic keys; valt must say so before encrypting anything.

testEncryptRejectsMixedRecipients() {
    local file; newPlainFile file
    local dir; dir="${ makeTempDir; }"
    age-keygen -o "${dir}/classic.txt" 2> /dev/null || fail
    local classic; classic="${ age-keygen -y "${dir}/classic.txt"; }"
    local output; output="${ valt encrypt -i "${keyFile}" -r "${classic}" "${file}" 2>&1; }"
    assertNotEqual 0 $? "mixing post-quantum and classic recipients must fail"
    assertContains "Cannot encrypt to both post-quantum keys" "${output}"
    assertFileDoesNotExist "${file}.age"
}

# Naming your own key as well as the automatic self (or any key twice) must work: age warns about duplicates.

testEncryptIgnoresDuplicateRecipients() {
    local file; newPlainFile file
    local output; output="${ valt encrypt -i "${keyFile}" -R "${pubFile}" -r "${ recipient "${pubFile}"; }" "${file}" 2>&1; }"
    assertEqual 0 $? "duplicate recipients must be ignored: ${output}"
    [[ ${output} != *"duplicate recipient"* ]] || fail "age must not see a duplicate recipient: ${output}"
    assertTrue "the file must decrypt" decryptsWith "${keyFile}" "${file}.age"
}

testEncryptNoSelfRequiresRecipient() {
    local file; newPlainFile file
    local output; output="${ valt encrypt -i "${keyFile}" --no-self "${file}" 2>&1; }"
    assertContains "requires at least one --recipient" "${output}"
    assertFileDoesNotExist "${file}.age"
}

testEncryptMissingSelfPublicKey() {
    local dir; dir="${ makeTempDir; }"
    cp "${keyFile}" "${dir}/lonely.key" || fail
    local file; newPlainFile file
    local output; output="${ valt encrypt -i "${dir}/lonely.key" "${file}" 2>&1; }"
    assertContains "No public key found" "${output}"
    assertContains "valt public-key" "${output}" "a missing .pub must point to valt public-key"
}

# A public key file that someone replaced, or added their own key to, must not be used; one that they change back once it
# has been read, e.g. while the passphrase is typed, makes no difference

testRefusesChangedPublicKey() {
    local dir; dir="${ makeTempDir; }"
    cp "${keyFile}" "${dir}/mine.key" || fail
    local file; newPlainFile file
    local how output
    for how in replaced added; do
        cp "${otherPubFile}" "${dir}/mine.pub" || fail
        [[ ${how} == added ]] && { echo "${otherRecipient}"; cat "${pubFile}"; } > "${dir}/mine.pub"
        output="${ valt encrypt -i "${dir}/mine.key" "${file}" 2>&1; }" && fail "encrypt must fail: ${how}"
        assertContains "is not the public key of" "${output}"
        assertContains "valt public-key --force" "${output}"
        assertFileDoesNotExist "${file}.age"
        output="${ valt archive create -i "${dir}/mine.key" -o "${dir}" "${file}" 2>&1; }" && fail "archive must fail: ${how}"
        assertContains "is not the public key of" "${output}"
        [[ -z ${ compgen -G "${dir}/*.valt*"; } ]] || fail "no archive must be made: ${how}"
    done

    output="${ valt public-key --force "${dir}/mine.key" 2>&1; }" || fail "public-key failed: ${output}"
    output="${ valt encrypt -i "${dir}/mine.key" "${file}" 2>&1; }" || fail "the recreated key must work: ${output}"
    printf '%s  \n' "${ cat "${dir}/mine.pub"; }" > "${dir}/spaces" && mv "${dir}/spaces" "${dir}/mine.pub" || fail
    output="${ valt encrypt -f -i "${dir}/mine.key" "${file}" 2>&1; }" || fail "trailing spaces must not matter: ${output}"

    local archive
    cp "${otherPubFile}" "${dir}/mine.pub" || fail
    archive="${ rayvnTest_ModifiableFunctions=1 bash -c 'source rayvn.up "valt/archive"
        eval "_prepareKey() { cp \"${1}\" \"${2}/mine.pub\"; }"
        newSecureArchive -i "$2/mine.key" -R "$2/mine.pub" -o "$2" "$3"' - "${pubFile}" "${dir}" "${file}"; }" || fail
    ( verifySecureArchive "${archive}" -i "${dir}/mine.key" ) || fail "the archive must open with its maker's key"
}

testEncryptRejectsDirectory() {
    local dir; dir="${ makeTempDir; }"
    local output; output="${ valt encrypt -i "${keyFile}" "${dir}" 2>&1; }"
    assertContains "valt archive create" "${output}"
}

testEncryptRefusesExistingOutput() {
    local file; newPlainFile file
    echo 'existing' > "${file}.age"
    local output; output="${ valt encrypt -i "${keyFile}" "${file}" 2>&1; }"
    assertContains "already exists" "${output}"
    assertEqual 'existing' "${ cat "${file}.age"; }"
}

testEncryptForceOverwrites() {
    local file; newPlainFile file
    echo 'existing' > "${file}.age"
    echo 'existing' > "${file}.age.minisig2"
    echo 'existing' > "${file}.age.minisig"
    local output; output="${ valt encrypt -f -i "${keyFile}" "${file}" 2>&1; }"
    assertEqual 0 $? "encrypt --force must succeed: ${output}"
    assertTrue "forced output must decrypt" decryptsWith "${keyFile}" "${file}.age"
    assertTrue "forced signature must verify" verifyFileSignature "${keyFile}" "${file}.age"
    assertFileDoesNotExist "${file}.age.minisig" # a signature of what was replaced
}

testEncryptNoSign() {
    local file; newPlainFile file
    local output; output="${ valt encrypt -i "${keyFile}" --no-sign "${file}" 2>&1; }"
    assertEqual 0 $? "encrypt --no-sign must succeed: ${output}"
    assertFile "${file}.age"
    assertFileDoesNotExist "${file}.age.minisig2"
}

testEncryptStandardOutput() {
    local file; newPlainFile file
    local dir; dir="${ makeTempDir; }"
    valt encrypt -i "${keyFile}" --no-sign -o - "${file}" > "${dir}/piped.age" 2> /dev/null || fail "encrypt to stdout failed"
    assertTrue "stdout output must decrypt" decryptsWith "${keyFile}" "${dir}/piped.age"
    assertFileDoesNotExist "${file}.age"
}

testEncryptStandardOutputRequiresNoSign() {
    local file; newPlainFile file
    local output; output="${ valt encrypt -i "${keyFile}" -o - "${file}" 2>&1; }"
    assertContains "Signing requires an output file" "${output}"
}

testEncryptArmor() {
    local file; newPlainFile file
    local output; output="${ valt encrypt -i "${keyFile}" --armor "${file}" 2>&1; }"
    assertEqual 0 $? "encrypt --armor must succeed: ${output}"
    assertEqual '-----BEGIN AGE ENCRYPTED FILE-----' "${ head -n 1 "${file}.age"; }"
    assertTrue "armored output must decrypt" decryptsWith "${keyFile}" "${file}.age"
}

testEncryptVerifyAndDelete() {
    local file; newPlainFile file
    local output; output="${ valt encrypt -i "${keyFile}" --verify --delete "${file}" 2>&1; }"
    assertEqual 0 $? "encrypt --verify --delete must succeed: ${output}"
    assertContains "Verified" "${output}"
    assertFileDoesNotExist "${file}"
    assertTrue "verified output must decrypt" decryptsWith "${keyFile}" "${file}.age"
}

# --verify must not store the decrypted file, which may be larger than secure temp storage (64 MB on a Mac)

testEncryptVerifyStoresNothing() {
    local dir; dir="${ makeTempDir; }"
    head -c 70000000 /dev/zero > "${dir}/large" || fail
    local output; output="${ env rayvnTest_NoRamTemp=1 valt encrypt -i "${keyFile}" --verify --delete "${dir}/large" 2>&1; }"
    assertEqual 0 $? "encrypt --verify must succeed: ${output}"
    assertContains "Verified" "${output}"
    [[ ${output} != *'on disk'* ]] || fail "it must not be decrypted on disk: ${output}"
    assertFileDoesNotExist "${dir}/large"
}

# If the encrypted file cannot be decrypted, or cannot be hashed, or is not the same, the original must be kept

testEncryptVerifyFailureKeepsOriginal() {
    local file; newPlainFile file
    local bin; bin="${ makeTempDir; }"
    local output what script
    local -A scripts=(
        [decrypt]='[[ " $* " == *" -i "* ]] && exit 1; exec "REAL" "$@"'
        [late]='"REAL" "$@" || exit; [[ " $* " != *" -i "* ]]' # after all of the output
        [differ]='cat > /dev/null; echo "${RANDOM}${RANDOM}  -"'
        [hash]='exit 1'
        [empty]='cat > /dev/null'
    )
    for what in "${!scripts[@]}"; do
        local command=sha256sum
        [[ ${what} == decrypt || ${what} == late ]] && command=age
        rm -f "${bin}"/*
        script="${scripts[${what}]/REAL/"${ type -P age; }"}"
        printf '#!/usr/bin/env bash\n%s\n' "${script}" > "${bin}/${command}"
        chmod +x "${bin}/${command}" || fail
        output="${ PATH="${bin}:${PATH}" valt encrypt -i "${keyFile}" --force --no-sign --verify --delete "${file}" 2>&1; }" &&
            fail "it must fail (${what}): ${output}"
        assertFile "${file}"
        [[ ${output} != *Verified* ]] || fail "it must not be reported as verified (${what}): ${output}"
    done
}

testEncryptDeleteRequiresVerify() {
    local file; newPlainFile file
    local output; output="${ valt encrypt -i "${keyFile}" --delete "${file}" 2>&1; }"
    assertContains "--delete requires --verify" "${output}"
    assertFile "${file}"
}

testEncryptVerifyRejectsNoSelf() {
    local file; newPlainFile file
    local output; output="${ valt encrypt -i "${keyFile}" --verify --no-self -r "${otherRecipient}" "${file}" 2>&1; }"
    assertContains "--verify cannot be combined with --no-self" "${output}"
}

# ---- archive ----

testArchiveRequiresSubcommand() {
    local output; output="${ valt archive 2>&1; }"
    assertContains "archive requires a subcommand" "${output}"
}

testArchiveCreateRequiresInput() {
    local output; output="${ valt archive create -i "${keyFile}" 2>&1; }"
    assertContains "missing required argument: INPUT" "${output}"
}

testArchiveCreateVerifyExtract() {
    local inputDir; inputDir="${ makeTempDir; }"
    echo 'first' > "${inputDir}/a.txt"
    mkdir "${inputDir}/sub" || fail
    echo 'nested' > "${inputDir}/sub/b.txt"
    local archiveDir; archiveDir="${ makeTempDir; }"

    local output; output="${ valt archive create -i "${keyFile}" -C "${inputDir}" a.txt sub -n test -o "${archiveDir}" 2>&1; }"
    assertEqual 0 $? "archive create must succeed: ${output}"
    assertContains "Created secure archive" "${output}"
    local archive; archive="${ ls "${archiveDir}"/test-*.valt; }"
    assertFile "${archive}"
    assertFile "${archive}.pub"

    output="${ valt archive verify -i "${keyFile}" "${archive}" 2>&1; }"
    assertEqual 0 $? "archive verify must succeed: ${output}"
    assertContains "Signatures verified" "${output}"

    local destDir; destDir="${ makeTempDir; }"
    output="${ valt archive extract -i "${keyFile}" -o "${destDir}" "${archive}" 2>&1; }"
    assertEqual 0 $? "archive extract must succeed: ${output}"
    assertEqual 'first' "${ cat "${destDir}/a.txt"; }"
    assertEqual 'nested' "${ cat "${destDir}/sub/b.txt"; }"
}

# After a '--', a name that starts with '-' is a file's name

testDashNames() {
    local dir; dir="${ makeTempDir; }"
    echo 'secret content' > "${dir}/-x.txt"
    local output; output="${ cd "${dir}" && valt encrypt -i "${keyFile}" --verify --delete -- -x.txt 2>&1; }"
    assertEqual 0 $? "encrypt: ${output}"
    assertFileDoesNotExist "${dir}/-x.txt"
    assertFile "${dir}/-x.txt.age.minisig2"
    output="${ cd "${dir}" && valt --debug-tty /dev/null verify -i "${keyFile}" -- -x.txt.age 2>&1; }"
    assertEqual 0 $? "verify: ${output}"
    output="${ cd "${dir}" && valt decrypt -i "${keyFile}" -- -x.txt.age 2>&1; }"
    assertEqual 0 $? "decrypt: ${output}"
    assertEqual 'secret content' "${ cat "${dir}/-x.txt"; }"
    output="${ cd "${dir}" && valt decrypt -i "${keyFile}" -o -y.txt -- -x.txt.age 2>&1; }"
    assertEqual 0 $? "decrypt to a name with a dash: ${output}"
    assertEqual 'secret content' "${ cat "${dir}/-y.txt"; }"
}

testControlCharacterNames() {
    local dir name output; dir="${ makeTempDir; }"
    for name in $'two\nlines.txt' $'a\rreturn.txt'; do
        echo 'secret content' > "${dir}/${name}"
        output="${ valt encrypt "${dir}/${name}" -i "${keyFile}" 2>&1; }"
        assertEqual 0 $? "encrypt: ${output}"
        rm "${dir}/${name}"
        output="${ valt decrypt "${dir}/${name}.age" -i "${keyFile}" 2>&1; }"
        assertEqual 0 $? "decrypt: ${output}"
        assertEqual 'secret content' "${ cat "${dir}/${name}"; }"
    done
}

# Makes a minisign that runs a command instead of signing, setting the named var to its directory, for PATH.

newSigningStandIn() {
    local -n standInRef=$1
    standInRef="${ makeTempDir; }"
    printf '#!/usr/bin/env bash\n[[ $1 == -S ]] && { %s; }\nexec "%s" "$@"\n' "$2" "${ command -v minisign; }" \
        > "${standInRef}/minisign"
    chmod +x "${standInRef}/minisign"
}

testFailedSigningLeavesNothing() {
    local file; newPlainFile file
    local dir="${file%/*}" bin output
    newSigningStandIn bin 'echo "signing failed" >&2; exit 2'
    output="${ PATH="${bin}:${PATH}" valt encrypt "${file}" -i "${keyFile}" 2>&1; }"
    assertNotEqual 0 $?
    assertContains "signing failed" "${output}"
    assertEqual 'secret.txt' "${ ls -A "${dir}"; }"

    # With --force, what was there must stay, and still verify

    valt encrypt "${file}" -i "${keyFile}" > /dev/null || fail
    local before; before="${ cat "${file}.age" "${file}.age.minisig2" | sha256sum; }"
    output="${ PATH="${bin}:${PATH}" valt encrypt "${file}" --force -i "${keyFile}" 2>&1; }"
    assertNotEqual 0 $?
    assertEqual "${before}" "${ cat "${file}.age" "${file}.age.minisig2" | sha256sum; }"
    assertEqual $'secret.txt\nsecret.txt.age\nsecret.txt.age.minisig2' "${ ls -A "${dir}"; }"
}

testInterruptedSigningLeavesNothing() {
    command -v expect > /dev/null || { echo "expect is not installed: skipped"; return 0; }
    local file; newPlainFile file
    local bin output
    newSigningStandIn bin 'echo SIGNING > /dev/tty; exec sleep 20'
    # lint-skip-start (an expect script)
    cat > "${bin}/interrupt.exp" << 'EOF'
set timeout 60
spawn -noecho {*}$argv
expect {
    SIGNING { send "\x03"; exp_continue }
    eof { puts "ended" }
    timeout { puts "TIMED OUT" }
}
EOF
    # lint-skip-end
    output="${ PATH="${bin}:${PATH}" expect "${bin}/interrupt.exp" valt encrypt "${file}" -i "${keyFile}" 2>&1; }"
    assertContains "SIGNING" "${output}"
    assertContains "ended" "${output}"
    assertEqual 'secret.txt' "${ ls -A "${file%/*}"; }"
}

# With --force, a signature of the other kind is for what was replaced

testForceRemovesOtherSignature() {
    local file; newPlainFile file
    touch "${file}.age" "${file}.age.minisig"
    valt encrypt "${file}" --force -i "${keyFile}" > /dev/null || fail
    assertFileDoesNotExist "${file}.age.minisig"
    assertFile "${file}.age.minisig2"
    valt verify "${file}.age" -i "${keyFile}" > /dev/null || fail
}

testForceReplacesReadOnlySignature() {
    local file; newPlainFile file
    valt encrypt "${file}" -i "${keyFile}" > /dev/null || fail
    chmod 444 "${file}.age.minisig2"
    echo 'changed' > "${file}"
    valt encrypt "${file}" --force -i "${keyFile}" > /dev/null || fail "must replace a read-only signature"
    valt verify "${file}.age" -i "${keyFile}" > /dev/null || fail

    # What cannot be replaced must fail, and change nothing

    rm -f "${file}.age.minisig2"
    mkdir "${file}.age.minisig2"
    local before; before="${ sha256sum < "${file}.age"; }"
    local output; output="${ valt encrypt "${file}" --force -i "${keyFile}" 2>&1; }"
    assertNotEqual 0 $?
    assertContains "is a directory" "${output}"
    assertEqual "${before}" "${ sha256sum < "${file}.age"; }"
    assertEqual '' "${ ls -A "${file}.age.minisig2"; }"
}

testSigningNeedsFile() {
    local file; newPlainFile file
    mkfifo "${file%/*}/pipe"
    local name output
    for name in /dev/null "${file%/*}/pipe"; do
        output="${ valt encrypt "${file}" --force -i "${keyFile}" -o "${name}" 2>&1; }"
        assertNotEqual 0 $?
        assertContains "Signing requires an output file" "${output}"
        [[ -e ${name} && ! -f ${name} ]] || fail "${name} was replaced"
    done
    valt encrypt "${file}" --force --no-sign -i "${keyFile}" -o /dev/null > /dev/null || fail
}

testInterruptedArchiveLeavesNothing() {
    command -v expect > /dev/null || { echo "expect is not installed: skipped"; return 0; }
    local file; newPlainFile file
    local bin outDir output; bin="${ makeTempDir; }"; outDir="${ makeTempDir; }"
    # lint-skip-start (scripts for other programs to run)
    cat > "${bin}/tar" << EOF
#!/usr/bin/env bash
[[ \$1 == cJ && " \$* " == *" encrypted.tar.xz.age "* ]] && { echo partial; echo "MAKING \$(ls -A "${outDir}")" > /dev/tty; exec sleep 20; }
exec "${ command -v tar; }" "\$@"
EOF
    cat > "${bin}/interrupt.exp" << 'EOF'
set timeout 60
spawn -noecho {*}$argv
expect {
    MAKING { send "\x03"; exp_continue }
    eof { puts "ended" }
    timeout { puts "TIMED OUT" }
}
EOF
    # lint-skip-end
    chmod +x "${bin}/tar"
    output="${ PATH="${bin}:${PATH}" expect "${bin}/interrupt.exp" valt archive create "${file}" -i "${keyFile}" -o "${outDir}" 2>&1; }"
    assertContains "MAKING .valt-" "${output}"
    assertContains "ended" "${output}"
    assertEqual '' "${ ls -A "${outDir}"; }"
}

# After a '--', every input is archived as a file, whatever its name; before it, '-C DIR' still changes directory

testArchiveOddNames() {
    local dir outDir extractDir name output
    dir="${ makeTempDir; }"; outDir="${ makeTempDir; }"; extractDir="${ makeTempDir; }"
    local -a names=(-f -P -x.txt --no-public -C @old.tar 'a\101' 'plain.txt' 'with space')
    for name in "${names[@]}"; do echo "in ${name}" > "${dir}/${name}"; done
    output="${ valt archive create -i "${keyFile}" -n odd -o "${outDir}" -C "${dir}" -- "${names[@]}" 2>&1; }"
    assertEqual 0 $? "archive create: ${output}"
    local -a archives=("${outDir}"/*.valt)
    output="${ valt archive extract "${archives[0]}" -i "${keyFile}" -o "${extractDir}" 2>&1; }"
    assertEqual 0 $? "archive extract: ${output}"
    for name in "${names[@]}"; do assertEqual "in ${name}" "${ cat "${extractDir}/${name}"; }"; done
    assertEqual "${#names[@]}" "${ ls -A "${extractDir}" | wc -l | tr -d ' '; }"
}

# A mistyped option is said to be one, rather than taken for the name of a file or a source

testMistypedOptions() {
    local outDir output command
    outDir="${ makeTempDir; }"
    for command in 'archive create' 'archive verify' 'archive extract' backup restore encrypt decrypt verify; do
        output="${ valt ${command} --no-slef name -i "${keyFile}" 2>&1 < /dev/null; }"
        assertEqual 1 $? "valt ${command}: ${output}"
        assertContains "unknown option: --no-slef" "${output}" "valt ${command}"
    done

    # Of the short ones, 'archive create' takes only -C, which needs a directory

    output="${ valt archive create -x "${keyFile}" -i "${keyFile}" -o "${outDir}" 2>&1 < /dev/null; }"
    assertEqual 1 $? "${output}"
    assertContains "unknown option: -x" "${output}"
    output="${ valt archive create "${keyFile}" -i "${keyFile}" -o "${outDir}" -C 2>&1 < /dev/null; }"
    assertEqual 1 $? "${output}"
    assertContains "missing value for -C" "${output}"
    assertEqual '' "${ ls -A "${outDir}"; }"
}

source rayvn.up 'rayvn/test' 'valt/keys' 'valt/sign' 'valt/archive'
main "$@"

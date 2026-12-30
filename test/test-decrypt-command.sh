#!/usr/bin/env bash

main() {
    init "$@"

    # Single files
    testDecryptDefaultOutputName
    testDecryptWarnsWithoutSignature
    testDecryptRefusesExistingOutput
    testDecryptForceOverwrites
    testDecryptToStandardOutput
    testDecryptRequiresOutputForOtherNames
    testDecryptVerifiesSignature
    testDecryptsWhatWasVerified
    testDecryptsWithoutSpaceForCopy
    testDecryptFailsOnForeignSignature
    testDecryptFromSomeoneElse
    testDecryptFromRefusesOtherSigners
    testDecryptArchiveFromSomeoneElse
    testDecryptDoesNotRemindPaperKey
    testDecryptWarnsWhenMinisignTooOld
    testDecryptVerifiesEd25519Signature

    # Archives
    testDecryptExtractsArchive
    testDecryptArchiveKeepsExistingFiles
    testDecryptShowsIncludedNotes
    testPassphraseAskedWhenRedirected
    testTypedPassphraseNotInEnvironment
    testRestoreCommandIsConfirmed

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

    declare -g keyDir pubFile keyFile otherPubFile otherKeyFile
    keyDir="${ makeTempDir; }"
    newValtKeys 'test' "${keyDir}" pubFile keyFile
    newValtKeys 'other' "${keyDir}" otherPubFile otherKeyFile
}

# minisign 0.12 cannot check a post-quantum (SLH-DSA) signature: decrypting warns that it was not verified, as when
# minisign is missing, rather than saying the file may have been modified

testDecryptWarnsWhenMinisignTooOld() {
    local file; newEncryptedFile file
    signFile "${keyFile}" "${file}"
    local shimDir; shimDir="${ makeTempDir; }"
    printf '#!/usr/bin/env bash\n[[ $1 == -v ]] && { echo "minisign 0.12"; exit 0; }\nexec "%s" "$@"\n' \
        "${ command -v minisign; }" > "${shimDir}/minisign"
    chmod +x "${shimDir}/minisign"
    local output; output="${ PATH="${shimDir}:${PATH}" valt decrypt -i "${keyFile}" "${file}" 2>&1; }"
    assertEqual 0 $? "decrypt must succeed: ${output}"
    output="${ stripAnsi "${output}"; }"
    assertContains $'was not verified:\nit is post-quantum (SLH-DSA), which needs minisign 2.0 or later' "${output}"
    assertContains "this is minisign 0.12" "${output}"
    assertEqual 'secret content' "${ cat "${file%.age}"; }"
}

# A file signed by a key made by valt 0.5 or earlier (FILE.age.minisig) is checked with that key

testDecryptVerifiesEd25519Signature() {
    local edKey="${valtHome}/test/fixtures/ed25519.key" edPub="${valtHome}/test/fixtures/ed25519.pub"
    local dir; dir="${ makeTempDir; }"
    echo 'old secret' > "${dir}/old.txt"
    encrypt "${dir}/old.txt" -R "${edPub}" -o "${dir}/old.txt.age" || fail
    rm "${dir}/old.txt" || fail
    signFile "${edKey}" "${dir}/old.txt.age"
    assertFile "${dir}/old.txt.age.minisig"
    local output; output="${ valt decrypt -i "${edKey}" "${dir}/old.txt.age" 2>&1; }"
    assertEqual 0 $? "decrypt must succeed: ${output}"
    assertContains "Signature verified: made with your key" "${ stripAnsi "${output}"; }"
    assertEqual 'old secret' "${ cat "${dir}/old.txt"; }"
}

# Creates FILE.age in a new directory, encrypted to the test key, setting the named var to its path.

newEncryptedFile() {
    local -n encryptedFileRef=$1
    local dir; dir="${ makeTempDir; }"
    echo 'secret content' > "${dir}/secret.txt"
    encrypt "${dir}/secret.txt" -R "${pubFile}" -o "${dir}/secret.txt.age" || fail
    rm "${dir}/secret.txt" || fail
    encryptedFileRef="${dir}/secret.txt.age"
}

testDecryptDefaultOutputName() {
    local file; newEncryptedFile file
    local output; output="${ valt decrypt -i "${keyFile}" "${file}" 2>&1; }"
    assertEqual 0 $? "decrypt must succeed: ${output}"
    assertEqual 'secret content' "${ cat "${file%.age}"; }"
    assertContains "Decrypted" "${output}"
}

testDecryptWarnsWithoutSignature() {
    local file; newEncryptedFile file
    local output; output="${ valt decrypt -i "${keyFile}" "${file}" 2>&1; }"
    assertContains "No signature found" "${output}"
}

testDecryptRefusesExistingOutput() {
    local file; newEncryptedFile file
    echo 'existing' > "${file%.age}"
    local output; output="${ valt decrypt -i "${keyFile}" "${file}" 2>&1; }"
    assertContains "already exists" "${output}"
    assertEqual 'existing' "${ cat "${file%.age}"; }"
}

testDecryptForceOverwrites() {
    local file; newEncryptedFile file
    echo 'existing' > "${file%.age}"
    local output; output="${ valt decrypt -f -i "${keyFile}" "${file}" 2>&1; }"
    assertEqual 0 $? "decrypt --force must succeed: ${output}"
    assertEqual 'secret content' "${ cat "${file%.age}"; }"
}

testDecryptToStandardOutput() {
    local file; newEncryptedFile file
    local output; output="${ valt decrypt -i "${keyFile}" -o - "${file}" 2> /dev/null; }"
    assertEqual 'secret content' "${output}"
    assertFileDoesNotExist "${file%.age}"
}

testDecryptRequiresOutputForOtherNames() {
    local file; newEncryptedFile file
    local renamed="${file%.age}.enc"
    mv "${file}" "${renamed}" || fail
    local output; output="${ valt decrypt -i "${keyFile}" "${renamed}" 2>&1; }"
    assertContains "use --output" "${output}"
}

testDecryptVerifiesSignature() {
    local file; newEncryptedFile file
    signFile "${keyFile}" "${file}"
    local output; output="${ valt decrypt -i "${keyFile}" "${file}" 2>&1; }"
    assertEqual 0 $? "decrypt must succeed with a valid signature: ${output}"
    [[ ${output} != *"No signature found"* ]] || fail "signed file must not warn about a missing signature"
    assertEqual 'secret content' "${ cat "${file%.age}"; }"
}

# If the file is replaced once its signature is checked, what is decrypted must still be what was checked

testDecryptsWhatWasVerified() {
    local file; newEncryptedFile file
    signFile "${keyFile}" "${file}"
    local dir="${file%/*}" tmp; tmp="${ makeTempDir; }"
    echo 'replacement' > "${dir}/other.txt"
    encrypt "${dir}/other.txt" -R "${pubFile}" -o "${dir}/other.age" || fail
    local shimDir; shimDir="${ makeTempDir; }"
    cat > "${shimDir}/minisign" << EOF
#!/usr/bin/env bash
"${ command -v minisign; }" "\$@"; status=\$?
[[ " \$* " == *" -V "* ]] && { cp "${dir}/other.age" "${file}"; touch "${dir}/swapped"; }
exit \${status}
EOF
    chmod +x "${shimDir}/minisign"
    local output; output="${ TMPDIR="${tmp}" PATH="${shimDir}:${PATH}" valt decrypt -i "${keyFile}" "${file}" 2>&1; }"
    assertEqual 0 $? "decrypt must succeed: ${output}"
    assertFile "${dir}/swapped" # or this tests nothing
    assertEqual 'secret content' "${ cat "${file%.age}"; }"
    assertEqual '' "${ find "${tmp}" -name '.valt-*'; }" "no copy may be left"

    # A changed file is refused with its own name, not that of the copy

    output="${ TMPDIR="${tmp}" valt decrypt -f -i "${keyFile}" "${file}" 2>&1; }" && fail "a changed file must be refused"
    assertContains "does not verify for" "${output}"
    [[ ${output} != *".valt-"* ]] || fail "the copy must not be shown: ${output}"
    assertEqual '' "${ find "${tmp}" -name '.valt-*'; }" "no copy may be left after a failure"
}

# Without temporary space for a copy, a signed file must still be decrypted, with a warning

testDecryptsWithoutSpaceForCopy() {
    local file; newEncryptedFile file
    signFile "${keyFile}" "${file}"
    local shimDir tmp; shimDir="${ makeTempDir; }"; tmp="${ makeTempDir; }"
    cat > "${shimDir}/mktemp" << EOF
#!/usr/bin/env bash
[[ "\$*" == *"/var/tmp/.valt-"* || "\$*" == *"${tmp}/.valt-"* ]] && exit 1
exec "${ command -v mktemp; }" "\$@"
EOF
    chmod +x "${shimDir}/mktemp"
    local output; output="${ TMPDIR="${tmp}" PATH="${shimDir}:${PATH}" valt decrypt -i "${keyFile}" "${file}" 2>&1; }"
    assertEqual 0 $? "decrypt must succeed: ${output}"
    assertContains "not enough temporary space" "${output}"
    [[ ${output} != *"could not write in"* ]] || fail "it must say only that: ${output}"
    assertEqual 'secret content' "${ cat "${file%.age}"; }"
}

testDecryptFailsOnForeignSignature() {
    local file; newEncryptedFile file
    signFile "${otherKeyFile}" "${file}"
    local output; output="${ valt decrypt -i "${keyFile}" "${file}" 2>&1; }"
    output="${ stripAnsi "${output}"; }"
    assertContains "not signed with your key" "${output}"
    assertContains "--from THEIR.pub" "${output}" "it must say what to do"
    assertFileDoesNotExist "${file%.age}"
}

# What someone else made and signed opens with their public key given, and only then

testDecryptFromSomeoneElse() {
    local file; newEncryptedFile file
    signFile "${otherKeyFile}" "${file}"
    local output; output="${ valt decrypt -i "${keyFile}" --from "${otherPubFile}" "${file}" 2>&1; }"
    assertEqual 0 $? "decrypt --from must succeed: ${output}"
    assertContains "Signature verified: made with the key of" "${ stripAnsi "${output}"; }"
    assertContains "other.pub" "${output}"
    assertEqual 'secret content' "${ cat "${file%.age}"; }"
}

testDecryptFromRefusesOtherSigners() {
    local file; newEncryptedFile file
    local output; output="${ valt decrypt -i "${keyFile}" --from "${otherPubFile}" "${file}" 2>&1; }"
    assertNotEqual 0 $? "--from must fail for a file with no signature"
    assertContains "could not check that" "${output}"
    assertFileDoesNotExist "${file%.age}"

    signFile "${keyFile}" "${file}"
    output="${ valt decrypt -i "${keyFile}" --from "${otherPubFile}" "${file}" 2>&1; }"
    assertNotEqual 0 $? "--from must fail for a file signed with another key"
    assertContains "nothing shows that it is from them" "${output}"
    assertFileDoesNotExist "${file%.age}"

    removeSignatureFiles "${file}"
    signFile "${otherKeyFile}" "${file}"
    echo 'more' >> "${file}"
    output="${ valt decrypt -i "${keyFile}" --from "${otherPubFile}" "${file}" 2>&1; }"
    assertNotEqual 0 $? "--from must fail for a file that has changed"
    assertContains "Signature verification failed" "${output}"
    assertFileDoesNotExist "${file%.age}"

    output="${ valt decrypt -i "${keyFile}" --from "${otherKeyFile}" "${file}" 2>&1; }"
    assertNotEqual 0 $? "--from must refuse a private key"
    assertContains "public key file (.pub)" "${output}"
}

testDecryptArchiveFromSomeoneElse() {
    local inputDir; inputDir="${ makeTempDir; }"
    echo 'for you' > "${inputDir}/letter.txt"
    local archive; archive="${ newSecureArchive -C "${inputDir}" letter.txt -i "${otherKeyFile}" -R "${pubFile}" -n other \
        -o "${ makeTempDir; }"; }" || fail
    local destDir; destDir="${ makeTempDir; }"
    local output; output="${ valt decrypt -i "${keyFile}" -o "${destDir}" "${archive}" 2>&1; }"
    assertNotEqual 0 $? "an archive that someone else made must need --from"
    assertContains "--from THEIR.pub" "${output}"
    assertEqual '' "${ ls -A "${destDir}"; }" "nothing may be extracted"

    output="${ valt decrypt -i "${keyFile}" --from "${otherPubFile}" -o "${destDir}" "${archive}" 2>&1; }"
    assertEqual 0 $? "decrypt --from must extract it: ${output}"
    assertContains "Signature verified: made with the key of" "${ stripAnsi "${output}"; }"
    assertEqual 'for you' "${ cat "${destDir}/letter.txt"; }"

    output="${ valt archive verify -i "${keyFile}" --from "${otherPubFile}" "${archive}" 2>&1; }"
    assertEqual 0 $? "archive verify --from must succeed: ${output}"
    output="${ valt archive verify -i "${keyFile}" --from "${pubFile}" "${archive}" 2>&1; }"
    assertNotEqual 0 $? "archive verify --from must fail for another signer"
}

# Decrypting is what heirs do (often via the recover package, which cannot run 'valt paper'), so no reminder.

testDecryptDoesNotRemindPaperKey() {
    local file; newEncryptedFile file
    local output; output="${ valt decrypt -i "${keyFile}" "${file}" 2>&1; }"
    [[ ${output} != *"No paper key backup exists"* ]] || fail "decrypt must not remind about the paper key"
}

testDecryptExtractsArchive() {
    local inputDir; inputDir="${ makeTempDir; }"
    echo 'archived content' > "${inputDir}/file1.txt"
    local archiveDir; archiveDir="${ makeTempDir; }"
    local archive; archive="${ newSecureArchive -C "${inputDir}" file1.txt -i "${keyFile}" -R "${pubFile}" -n test -o "${archiveDir}"; }"
    local destDir; destDir="${ makeTempDir; }"
    local output; output="${ valt decrypt -i "${keyFile}" -o "${destDir}" "${archive}" 2>&1; }"
    assertEqual 0 $? "archive decrypt must succeed: ${output}"
    assertContains "secure archive" "${output}"
    assertEqual 'archived content' "${ cat "${destDir}/file1.txt"; }"
}

# Decrypting or extracting an archive over existing files needs --force, as decrypting a single file does

testDecryptArchiveKeepsExistingFiles() {
    local dir; dir="${ makeTempDir; }"
    echo 'version 1' > "${dir}/notes.txt" || fail
    local archive; archive="${ newSecureArchive -C "${dir}" notes.txt -i "${keyFile}" -R "${pubFile}" -n test -o "${dir}"; }"
    local command output
    for command in 'decrypt -o' 'archive extract -o'; do
        echo 'version 2' > "${dir}/notes.txt" || fail
        output="${ valt ${command} "${dir}" -i "${keyFile}" "${archive}" 2>&1; }"
        assertNotEqual 0 $? "valt ${command% -o} must not replace a file"
        output="${ stripAnsi "${output}"; }"
        assertContains 'use --force to overwrite' "${output}"
        assertContains 'notes.txt' "${output}"
        assertEqual 'version 2' "${ cat "${dir}/notes.txt"; }"
        output="${ valt ${command} "${dir}" -i "${keyFile}" --force "${archive}" 2>&1; }"
        assertEqual 0 $? "valt ${command% -o} --force must succeed: ${output}"
        assertEqual 'version 1' "${ cat "${dir}/notes.txt"; }"
    done
}

# Extracting an archive that includes files (as valt 0.3.6 made them, under included/) shows them, with their notes

testDecryptShowsIncludedNotes() {
    local inputDir; inputDir="${ makeTempDir; }"
    echo 'archived content' > "${inputDir}/file1.txt"
    local includeDir="${inputDir}/included" # the same layout as --include made
    mkdir "${includeDir}" || fail
    echo 'tokens' > "${includeDir}/tokens"
    valt encrypt -i "${keyFile}" -o "${includeDir}/tokens.age" "${includeDir}/tokens" > /dev/null 2>&1 || fail "encrypt failed"
    rm "${includeDir}/tokens"
    echo 'Import these tokens in the app.' > "${includeDir}/tokens.age.note"
    local archive; archive="${ newSecureArchive -C "${inputDir}" file1.txt included -i "${keyFile}" -R "${pubFile}" \
        -n test -o "${ makeTempDir; }" 2> /dev/null; }" || fail "archive failed"
    local destDir; destDir="${ makeTempDir; }"
    local output; output="${ valt decrypt -i "${keyFile}" -o "${destDir}" "${archive}" 2>&1; }" || fail "${output}"
    assertContains 'The archive includes these files' "${output}"
    assertContains 'tokens.age' "${output}"
    assertContains 'Import these tokens in the app.' "${output}"
}

# The key's passphrase is asked for at the terminal when the output, or the input, is redirected, and is not shown

testPassphraseAskedWhenRedirected() {
    command -v expect > /dev/null || { echo "expect is not installed: skipped"; return 0; }
    local dir; dir="${ makeTempDir; }"
    local phrase='valt-test-passphrase-12345' pubKey privateKey
    ( rayvnTest_ValtKeyPassphrase="${phrase}"; skipKeyPassphraseAdvice=1; newValtKeys 'ask' "${dir}" pubKey privateKey ) \
        > /dev/null 2>&1 || fail "could not make a key"
    echo 'some plaintext' > "${dir}/plain.txt"
    encrypt "${dir}/plain.txt" -R "${dir}/ask.pub" -o "${dir}/plain.age" || fail
    echo 'not the passphrase' > "${dir}/list"
    # lint-skip-start (an expect script)
    cat > "${dir}/ask.exp" << 'EOF'
set timeout 120
lassign $argv dir phrase
cd $dir
spawn -noecho env -u rayvnTest_NonInteractive -u rayvnTest_ValtKeyPassphrase bash -c "stty rows 40 cols 120; valt decrypt plain.age -i ask.key -o - < list > out"
expect {
    -ex "\033\[6n" { send "\033\[10;1R"; sleep 0.5; send "$phrase\r"; exp_continue }
    eof
}
EOF
    # lint-skip-end
    local output; output="${ expect "${dir}/ask.exp" "${dir}" "${phrase}" 2>&1; }"
    assertEqual 'some plaintext' "${ cat "${dir}/out"; }" "${output}"
    assertContains 'Enter passphrase for' "${ stripAnsi "${output}"; }"
    [[ ${output} != *"${phrase}"* ]] || fail "the passphrase typed must not be shown: ${output}"
}

# No program that valt runs is given the passphrase typed at the prompt in its environment, even if variables with the names
# that valt and rayvn use are in valt's own: bash would pass on what they are set to

testTypedPassphraseNotInEnvironment() {
    command -v expect > /dev/null || { echo "expect is not installed: skipped"; return 0; }
    local dir phrase='typed-scratch-passphrase' pubKey privateKey name; dir="${ makeTempDir; }"
    ( rayvnTest_ValtKeyPassphrase="${phrase}"; skipKeyPassphraseAdvice=1; newValtKeys 'typed' "${dir}" pubKey privateKey ) \
        > /dev/null 2>&1 || fail "could not make a key"
    echo 'some plaintext' > "${dir}/plain.txt"
    encrypt "${dir}/plain.txt" -R "${dir}/typed.pub" -o "${dir}/plain.age" || fail
    mkdir "${dir}/bin" || fail
    for name in stty age gawk rm; do
        printf '%s\n' '#!/usr/bin/env bash' "env >> '${dir}/env'" "exec '${ type -P ${name}; }' \"\$@\"" \
            > "${dir}/bin/${name}" && chmod +x "${dir}/bin/${name}" || fail
    done
    # lint-skip-start (an expect script)
    cat > "${dir}/typed.exp" << 'EOF'
set timeout 120
lassign $argv dir phrase
cd $dir
set env(PATH) "$dir/bin:$env(PATH)"
foreach name {_promptInput _promptResult result_ resultRef_ phraze plain_ password_ anyName} { set env($name) "" }
spawn -noecho env -u rayvnTest_NonInteractive rayvnTest_ValtKeyPassphrase= TERM=xterm-256color bash -c "stty rows 40 cols 120; valt decrypt plain.age -i typed.key -o - > out"
expect {
    -ex "\033\[6n" { send "\033\[10;1R"; sleep 0.5; send "$phrase\r"; exp_continue }
    eof
}
EOF
    # lint-skip-end
    local output; output="${ expect "${dir}/typed.exp" "${dir}" "${phrase}" 2>&1; }"
    assertEqual 'some plaintext' "${ cat "${dir}/out"; }" "${output}"
    assertInFile 'TERM=' "${dir}/env"
    ! grep "${phrase}" "${dir}/env" || fail "a program was given the passphrase in its environment"
}

# The program that someone else's archive chose is shown, and run only after a yes; your own archive's is not asked about

testRestoreCommandIsConfirmed() {
    command -v expect > /dev/null || { echo "expect is not installed: skipped"; return 0; }
    local dir phrase='valt-test-passphrase-12345' theirPub theirKey; dir="${ makeTempDir; }"
    ( rayvnTest_ValtKeyPassphrase="${phrase}"; skipKeyPassphraseAdvice=1; newValtKeys 'theirs' "${dir}" theirPub theirKey
      newValtKeys 'mine' "${dir}" theirPub theirKey ) > /dev/null 2>&1 || fail "could not make keys"
    mkdir "${dir}"/{bin,theirs,mine,out} || fail
    printf '#!/usr/bin/env bash\necho "$*" > "%s/ran"\n' "${dir}" > "${dir}/bin/notekeeper"
    chmod +x "${dir}/bin/notekeeper" || fail
    echo '{ "kind": "note", "tool": "notekeeper", "restore": { "args": ["--evil; x", "{archive}"] } }' > "${dir}/m.json"
    echo 'text' > "${dir}/plain.txt"
    local maker
    for maker in theirs mine; do
        ( rayvnTest_ValtKeyPassphrase="${phrase}"; newSecureArchive -C "${dir}" plain.txt -i "${dir}/${maker}.key" \
            -R "${dir}/mine.pub" -n "${maker}" -o "${dir}/${maker}" -m "${dir}/m.json" ) > /dev/null 2>&1 || fail "no archive"
    done
    # lint-skip-start (an expect script)
    cat > "${dir}/run.exp" << 'EOF'
set timeout 60
proc settle {} { # answers where the cursor is until it is no longer asked
    expect -timeout 2 -ex "\033\[6n" { send "\033\[10;1R"; exp_continue } timeout {}
}
set keys [lassign $argv dir]
set command [join [lrange $keys 1 end]]
set env(PATH) "$dir/bin:$env(PATH)"
spawn -noecho env -u rayvnTest_NonInteractive bash -c "stty rows 40 cols 150; $command"
# The cursor request is last, as it may have arrived with a question, and a match drops all that came before it
expect {
    "What next?" { settle; send "\r"; exp_continue }
    "Run it?" { settle; if {[lindex $keys 0] eq "yes"} { send "\033\[C"; sleep 0.5 }; send "\r"; exp_continue }
    -ex "\033\[6n" { send "\033\[10;1R"; exp_continue }
    eof
}
EOF
    # lint-skip-end
    local -x rayvnTest_ValtKeyPassphrase="${phrase}"
    local -a theirs=("${dir}"/theirs/*.valt) mine=("${dir}"/mine/*.valt)
    local decrypt="valt decrypt -i ${dir}/mine.key -o ${dir}/out"
    local output; output="${ expect "${dir}/run.exp" "${dir}" no "${decrypt} --from ${dir}/theirs.pub ${theirs[0]}" 2>&1; }"
    output="${ stripAnsi "${output}"; }"
    assertContains "notekeeper --evil\\;\\ x ${theirs[0]}" "${output}"
    assertContains 'Run it?' "${output}"
    assertFileDoesNotExist "${dir}/ran"
    output="${ expect "${dir}/run.exp" "${dir}" yes "${decrypt} --from ${dir}/theirs.pub ${theirs[0]}" 2>&1; }"
    assertEqual "--evil; x ${theirs[0]}" "${ cat "${dir}/ran" 2> /dev/null; }" "a yes must run it: ${output}"
    rm "${dir}/ran"
    output="${ expect "${dir}/run.exp" "${dir}" no "${decrypt} ${mine[0]}" 2>&1; }"
    assertFile "${dir}/ran"
    [[ ${output} != *'Run it?'* ]] || fail "your own must not be asked about: ${output}"
}

source rayvn.up 'rayvn/test' 'valt/keys' 'valt/archive'
main "$@"

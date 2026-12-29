#!/usr/bin/env bash

main() {
    init "$@"

    testNewValtKeys
    testInterruptedNewKeyLeavesNothing
    testNewValtKeysDefaultName
    testAdviceCounterInValtConfigDir
    testVerifyValtKeys
    testKeyType
    testRecipientFromPub
    testRecipientFromKey
    testNewRecipientsFile
    testPublicSigningKeyToTempFile
    testNewSigningKeyIsNeverInAFile
    testNewSigningKeyFailure
    testSecretsNotInEnvironment
    testSigningKeyToTempFile
    testCallersVariableNames
    testNewKeyIsPostQuantum
    testEd25519KeyStillWorks
    testNewKeyNeedsMinisign2
    testVerifyUpdatedValtKey
    testArmorKeyFile
    testValtReleaseTag
    testValtCommand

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
    declare -g testKeyDir pubFile keyFile
    testKeyDir="${ makeTempDir; }"
    newValtKeys 'test' "${testKeyDir}" pubFile keyFile
}

testNewValtKeys() {
    assertFile "${pubFile}"
    assertFile "${keyFile}"
    assertEqual "${testKeyDir}/test.pub" "${pubFile}"
    assertEqual "${testKeyDir}/test.key" "${keyFile}"
}

# The results must reach variables with names that the functions could well use themselves

testCallersVariableNames() {
    local dir; dir="${ makeTempDir; }"
    local keyFile keyDir tempFile valtKeyFile
    newValtKeys 'names' "${dir}" keyDir keyFile
    assertEqual "${dir}/names.pub ${dir}/names.key" "${keyDir} ${keyFile}" "newValtKeys"
    publicSigningKeyToTempFile "${dir}/names.key" tempFile; assertFile "${tempFile}"
    signingKeyToTempFile "${dir}/names.key" valtKeyFile; assertFile "${valtKeyFile}"
}

testNewValtKeysDefaultName() {
    local dir; dir="${ makeTempDir; }"
    local defaultPubFile defaultKeyFile
    newValtKeys - "${dir}" defaultPubFile defaultKeyFile
    assertEqual "${dir}/alex.pub" "${defaultPubFile}"
    assertEqual "${dir}/alex.key" "${defaultKeyFile}"
    assertFile "${defaultPubFile}"
    assertFile "${defaultKeyFile}"
}

testAdviceCounterInValtConfigDir() {
    assertEqual "${HOME}/.config/valt/advice.count" "${_adviceCounterFile}"
}

# Interrupted while the private key is encrypted, no file may be left: an empty key file would be taken for a key

testInterruptedNewKeyLeavesNothing() {
    command -v expect > /dev/null || { echo "expect is not installed: skipped"; return 0; }
    local dir; dir="${ makeTempDir; }"
    mkdir "${dir}/bin" "${dir}/keys" || fail
    # lint-skip-start (scripts for other programs to run)
    cat > "${dir}/bin/age" << 'EOF'
#!/usr/bin/env bash
[[ $1 == --encrypt ]] && { echo started > /dev/tty; exec sleep 20; }
exit 1
EOF
    cat > "${dir}/new.sh" << 'EOF'
source rayvn.up 'valt/keys'
rayvnTest_ValtKeyPassphrase=test skipKeyPassphraseAdvice=1
newValtKeys test "$1"
EOF
    cat > "${dir}/interrupt.exp" << 'EOF'
set timeout 60
spawn -noecho bash [lindex $argv 0] [lindex $argv 1]
expect {
    started { send "\x03"; exp_continue }
    eof { puts "ended" }
    timeout { puts "TIMED OUT" }
}
EOF
    # lint-skip-end
    chmod +x "${dir}/bin/age" || fail
    local output; output="${ PATH="${dir}/bin:${PATH}" expect "${dir}/interrupt.exp" "${dir}/new.sh" "${dir}/keys" 2>&1; }"
    assertContains "started" "${output}"
    assertContains "ended" "${output}"
    assertEqual '' "${ ls -A "${dir}/keys"; }" "nothing may be left: ${output}"
}

testVerifyValtKeys() {
    assertTrue "key pair verification must succeed" verifyValtKeys "${pubFile}" "${keyFile}"
}

testKeyType() {
    local t
    t="${ keyType "${pubFile}"; }"
    assertEqual 'pub' "${t}"
    t="${ keyType "${keyFile}"; }"
    assertEqual 'key' "${t}"

    local dir="${testKeyDir}/USB DISK"
    mkdir "${dir}" || fail
    cp "${keyFile}" "${dir}/alex.key" && cp "${pubFile}" "${dir}/alex.pub" || fail
    assertEqual 'key' "${ keyType "${dir}/alex.key"; }" "a space in the path must not matter"
    assertEqual 'pub' "${ keyType "${dir}/alex.pub"; }" "a space in the path must not matter"
}

testRecipientFromPub() {
    local r
    r="${ recipient "${pubFile}"; }"
    assertEqual 'age' "${r:0:3}" "recipient from pub should start with 'age'"
}

testRecipientFromKey() {
    local rPub rKey
    rPub="${ recipient "${pubFile}"; }"
    rKey="${ recipient "${keyFile}"; }"
    assertEqual "${rPub}" "${rKey}" "recipient from key should match recipient from pub"
}

testNewRecipientsFile() {
    local recipientsFile; recipientsFile="${ makeTempFile; }"
    local r; r="${ recipient "${pubFile}"; }"
    newRecipientsFile "${recipientsFile}" "${pubFile}"
    assertTrue "recipients file must contain recipient" grep -qF "${r}" "${recipientsFile}"
}

testPublicSigningKeyToTempFile() {
    local signingKeyFile
    publicSigningKeyToTempFile "${keyFile}" signingKeyFile
    assertFile "${signingKeyFile}"
    local lineCount; lineCount=${ gawk 'END{print NR}' "${signingKeyFile}"; }
    assertEqual '2' "${lineCount}"
}

# New keys sign with post-quantum (SLH-DSA) keys, tagged as minisign 2 names them

testNewKeyIsPostQuantum() {
    assertTrue "the public key must have an SLH-DSA signing key" \
        grep -qF '# [minisign2.pub] untrusted comment: minisign2 public key' "${pubFile}"
    assertFalse "the public key must have no Ed25519 signing key" grep -qF '# [minisign.pub]' "${pubFile}"
    local signingKeyFile
    signingKeyToTempFile "${keyFile}" signingKeyFile
    assertEqual 'slh-dsa' "${ minisignAlgorithm "${signingKeyFile}"; }"
}

# A key made by valt 0.5 or earlier, with an Ed25519 signing key, still works

testEd25519KeyStillWorks() {
    local edKey="${valtHome}/test/fixtures/ed25519.key" edPub="${valtHome}/test/fixtures/ed25519.pub"
    assertTrue "the Ed25519 key pair must verify" verifyValtKeys "${edPub}" "${edKey}"
    local signingKeyFile
    publicSigningKeyToTempFile "${edPub}" signingKeyFile
    assertEqual 'ed25519' "${ minisignAlgorithm "${signingKeyFile}"; }"
    local rewritten; rewritten="${ makeTempFile rewritten-XXXXXX.pub; }"
    writeValtPublicKey "${edKey}" "${rewritten}"
    assertTrue "the rewritten public key must match" cmp -s "${edPub}" "${rewritten}"
}

# Making a key needs minisign 2.0 or later, which is checked before asking for a passphrase

testNewKeyNeedsMinisign2() {
    local shimDir; shimDir="${ makeTempDir; }"
    printf '#!/usr/bin/env bash\necho "minisign 0.12"\n' > "${shimDir}/minisign"
    chmod +x "${shimDir}/minisign"
    local dir; dir="${ makeTempDir; }"
    local output; output="${ ( PATH="${shimDir}:${PATH}"; newValtKeys 'old' "${dir}" ) 2>&1; }" &&
        fail "making a key with minisign 0.12 must fail"
    assertContains "needs minisign 2.0 or later" "${output}"
    assertFileDoesNotExist "${dir}/old.key"
    return 0
}

# An updated key passes verifyUpdatedValtKey, and keys that are wrong in each way it checks do not
# lint-skip-start (fixtures built in single quotes and subshells)

testVerifyUpdatedValtKey() {
    local edKey="${valtHome}/test/fixtures/ed25519.key"
    local dir; dir="${ makeTempDir; }"
    updateValtSigningKey "${edKey}" "${dir}/updated.key" "${dir}/updated.pub"
    assertTrue "an updated key must verify" verifyUpdatedValtKey "${edKey}" "${dir}/updated.key" "${dir}/updated.pub"

    assertUpdateCheckFails "different age key" "${edKey}" "${keyFile}" "${pubFile}"
    assertUpdateCheckFails "did not make a post-quantum" "${edKey}" "${edKey}" "${valtHome}/test/fixtures/ed25519.pub"

    local -a edLines=()
    _valtKeyLines "${edKey}" false edLines
    rewriteKey "${dir}/updated.key" "${dir}/kept-ed" \
        'printf "%s\n" "${lines[@]}"; printf "%s\n" "${edLines[@]}" | grep -F "${_ed25519PrivateKeyPrefix}"'
    assertUpdateCheckFails "still has the previous private Ed25519 key" "${edKey}" "${dir}/kept-ed.key" "${dir}/kept-ed.pub"

    rewriteKey "${dir}/updated.key" "${dir}/changed" 'printf "%s\n" "${lines[@]}" | gsed "1s/\$/ changed/"'
    assertUpdateCheckFails "changed more than its signing key" "${edKey}" "${dir}/changed.key" "${dir}/changed.pub"
}

# Writes NAME.key and NAME.pub, a copy of a private key whose lines are changed by a command that reads the array
# 'lines' and prints the new lines. Args: keyFile namePath command

rewriteKey() {
    local keyFile="$1" namePath="$2" command="$3"
    local -a lines=()
    _valtKeyLines "${keyFile}" false lines
    eval "${command}" | _age --encrypt --passphrase-var rayvnTest_ValtKeyPassphrase > "${namePath}.key" || fail
    writeValtPublicKey "${namePath}.key" "${namePath}.pub"
}

# Args: expectedError keyFile newKeyFile newPubFile

assertUpdateCheckFails() {
    local expected="$1"; shift
    local output; output="${ ( verifyUpdatedValtKey "$@" ) 2>&1; }" && fail "the update check must fail: ${expected}"
    assertContains "${expected}" "${output}"
}
# lint-skip-end

testSigningKeyToTempFile() {
    local signingKeyFile
    signingKeyToTempFile "${keyFile}" signingKeyFile
    assertFile "${signingKeyFile}"
    assertTrue "signing key file must be non-empty" test -s "${signingKeyFile}"

    # With no RAM backed storage, it is on disk, which must be said

    local output; output="${ ( rayvnTest_NoRamTemp=1; signingKeyToTempFile "${keyFile}" signingKeyFile ) 2>&1; }" || fail "${output}"
    assertContains "the signing key, which is not encrypted, is on disk" "${ stripAnsi "${output}" | tr -s ' \n' ' '; }"
}

# minisign must be told to write a new signing key, which is not encrypted, to a pipe rather than a file

testNewSigningKeyIsNeverInAFile() {
    local dir; dir="${ makeTempDir; }"
    mkdir "${dir}/bin" || fail
    cat > "${dir}/bin/minisign" << EOF
#!/usr/bin/env bash
if [[ \$1 == -G ]]; then
    while (( \$# )); do
        [[ \$1 == -s ]] && { [[ -p \$2 ]] && echo pipe || echo "not a pipe: \$2"; } >> "${dir}/log"
        shift
    done
fi
EOF
    gsed -i '1a args=("$@")' "${dir}/bin/minisign"
    echo "exec '${ type -P minisign; }' \"\${args[@]}\"" >> "${dir}/bin/minisign"
    chmod +x "${dir}/bin/minisign" || fail
    local output; output="${ ( PATH="${dir}/bin:${PATH}"; newValtKeys 'pipe' "${dir}" ) 2>&1; }" || fail "${output}"
    assertEqual 'pipe' "${ cat "${dir}/log"; }"
    verifyValtKeys "${dir}/pipe.pub" "${dir}/pipe.key" || fail
}

# A minisign that writes a whole key but fails must be reported, and leave no key

testNewSigningKeyFailure() {
    local dir; dir="${ makeTempDir; }"
    local realMinisign; realMinisign="${ type -P minisign; }"
    local output; output="${ ( minisign() { "${realMinisign}" "$@"; [[ $1 != -G ]]; }; newValtKeys 'bad' "${dir}" ) 2>&1; }" &&
        fail "a failure of minisign must be reported"
    assertContains 'minisign could not make a key' "${output}"
    assertEqual '' "${ find "${dir}" -name 'bad*'; }"
}

# Neither the passphrase nor the private key may be in the environment of the programs that valt runs, even if variables with
# the names it uses are in its own: bash exports those, local ones too

testSecretsNotInEnvironment() {
    local dir; dir="${ makeTempDir; }"
    local name phrase='entered-scratch-passphrase'
    mkdir "${dir}/bin" || fail
    for name in age age-keygen minisign gawk; do
        printf '%s\n' '#!/usr/bin/env bash' "env >> '${dir}/env'" "exec '${ type -P ${name}; }' \"\$@\"" \
            > "${dir}/bin/${name}" && chmod +x "${dir}/bin/${name}" || fail
    done
    # lint-skip-start (a script for another shell)
    local output; output="${ env rayvnTest_ValtKeyPassphrase= phraze= newKeyPassphrase= first_= second_= key_= plain_= line= signingLine= \
        skipKeyPassphraseAdvice=1 PATH="${dir}/bin:${PATH}" bash -c '
        source rayvn.up "valt/keys"
        rayvnTest_ValtKeyPassphrase="$1"
        newValtKeys env "$2"
        echo hello > "$2/file.txt"
        signFile "$2/env.key" "$2/file.txt"
        encrypt -R "$2/env.pub" -o "$2/file.age" "$2/file.txt"
        decrypt -i "$2/env.key" "$2/file.age"' _ "${phrase}" "${dir}" 2>&1; }"
    # lint-skip-end
    assertContains 'hello' "${output}"
    assertInFile 'signingLine=' "${dir}/env"
    ! grep -E "${phrase}|AGE-SECRET-KEY|^(signingLine|key_|plain_)=.|^line=([^a]|a[^g])" "${dir}/env" ||
        fail "a program was given a secret in its environment"
}

testArmorKeyFile() {
    local armored
    armored="${ armorKeyFile "${keyFile}"; }"
    assertContains '-----BEGIN AGE ENCRYPTED FILE-----' "${armored}"
    assertContains '-----END AGE ENCRYPTED FILE-----' "${armored}"
    assertArmorFormat "${armored}" "with the system base64"

    # GNU base64 wraps its output at 76 columns, which must not change the armor

    base64() { command base64 "$@" | fold -w 76; }
    armored="${ armorKeyFile "${keyFile}"; }"
    unset -f base64
    assertArmorFormat "${armored}" "with a base64 that wraps at 76 columns"

    # age accepts it: the armored key decrypts with its passphrase

    local armoredKeyFile="${testKeyDir}/armored.key"
    echo "${armored}" > "${armoredKeyFile}"
    local output; output="${ rayvnTest_ValtKeyPassphrase="${rayvnTest_ValtKeyPassphrase}" valt verify -i "${armoredKeyFile}" 2>&1; }"
    assertEqual 0 $? "the armored key must decrypt: ${output}"
}

# Fails unless the armored text is in age's format: base64 lines of exactly 64 characters but the last, which decode to
# the key file.

assertArmorFormat() {
    local armored="$1" context="$2"
    local -a lines=()
    mapfile -t lines <<< "${armored}"
    local last=$(( ${#lines[@]} - 2 )) i
    for (( i = 1; i < last; i++ )); do
        (( ${#lines[${i}]} == 64 )) || fail "armor line ${i} is ${#lines[${i}]} characters, not 64, ${context}"
    done
    (( ${#lines[${last}]} >= 1 && ${#lines[${last}]} <= 64 )) || fail "the last armor line is ${#lines[${last}]} characters, ${context}"
    local decoded; decoded="${ printf '%s\n' "${lines[@]:1:${last}}" | base64 -d | sha256sum; }"
    assertEqual "${ sha256sum < "${keyFile}"; }" "${decoded}" "the armor must decode to the key file, ${context}"
}

# A release (no '+', with a release date) pins recovery to itself; a development version (e.g. 0.2.0+) to the release
# before it

testValtReleaseTag() {
    local pkg; pkg="${ makeTempFile; }"
    printf '%s\n' "projectVersion='0.2.0'" "projectReleaseDate='2026-11-07 10:00:00 PST'" > "${pkg}"
    assertEqual 'v0.2.0' "${ valtReleaseTag "${pkg}"; }"
    printf '%s\n' "projectVersion='0.2.0+'" "projectReleaseDate=''" > "${pkg}"
    assertEqual 'v0.2.0' "${ valtReleaseTag "${pkg}"; }" "a development version must give the release before it"
    printf '%s\n' "projectVersion='0.2.0'" "projectReleaseDate=''" > "${pkg}"
    assertEqual '' "${ valtReleaseTag "${pkg}"; }" "a version without a release date has no tag"
}

# Run by Nix without being installed (its wrapper then puts only the store's valt on the PATH), valt is not 'valt'

testValtCommand() {
    local pkg; pkg="${ makeTempFile; }"
    echo "projectVersion='0.11.0'" > "${pkg}"
    assertEqual 'valt' "${ valtCommand "${pkg}"; }"
    echo "projectNixRun='github:phoggy/valt/v0.11.0#recover'" >> "${pkg}"
    local output; output="${ (
        local features
        type() { printf '%s\n' "${found[@]}"; }
        nix() { (( features )); }
        run() { valtCommand "${pkg}"; }
        local -a found=(/nix/store/abc-valt-recover-0.11.0/bin/valt)
        features=1; run
        features=0; run
        found+=(/Users/alex/.nix-profile/bin/valt)
        features=1; run
    ); }"
    assertEqual "nix run github:phoggy/valt/v0.11.0#recover --
nix --extra-experimental-features 'nix-command flakes' run github:phoggy/valt/v0.11.0#recover --
valt" "${output}" "with features, without them, and with another valt installed"
}

declare -gx USER='alex' # so that the default key name is alex
source rayvn.up 'rayvn/test' 'valt/keys'
main "$@"

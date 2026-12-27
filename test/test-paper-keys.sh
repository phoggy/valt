#!/usr/bin/env bash

main() {
    init "$@"

    # paperKeyCommand
    testPaperKeyCommandDefaultKey
    testPaperKeyCommandOtherKey

    # remindPaperKey
    testRemindIgnoresNonValtKey
    testRemindMissingPaperKey
    testRemindCurrentPaperKey
    testRemindKeyNewerThanPaperKey
    testRemindKeyInfoNewerThanPaperKey

    # paper command
    testPaperGeneratesPdf
    testPaperReplacesPdf
    testPaperRelativePaths
    testKeysRelativePaths
    testPaperUsesTemplate
    testPaperUsesStyle
    testPaperDocumentData
    testPaperKeyFileCommands
    testRecoverQrtool
    testPaperPathWithSpace
    testTypstVersionCheck
    testWarnsWhatIsOnDisk
    testPaperIncompleteKeyInfo
    testRemindUsesKeysOwnInfo
    testPaperUsesKeysOwnInfo
    testPaperRejectsNameAndKeyFile
    testPaperMissingKeyFile

    # keys command
    testKeysDefaultName
    testKeysDefersPdfWhenKeyInfoIncomplete
    testKeysHelp

    # valt command
    testValtVersion
    testValtHelp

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

    declare -g testDir keyFile pubFile incompleteInfoFile completedInfoFile
    testDir="${ makeTempDir; }"
    testDir="${ cd "${testDir}" && pwd -P; }" # physical, as valt reports paths (e.g. /private/var/... on macOS)
    newValtKeys 'test' "${testDir}" pubFile keyFile

    incompleteInfoFile="${testDir}/incomplete.json"
    echo '{"greeting":"Hi"}' > "${incompleteInfoFile}" || fail
    completedInfoFile="${testDir}/completed.json"
    # lint-skip-start (JSON, not tests)
    cat > "${completedInfoFile}" <<'INFO' || fail
{
  "greeting": "Greetings,",
  "closing": "I hope you never need this!",
  "author": "Bob Barker",
  "contacts": [
    { "name": "Aunt Martha", "ways": [ { "type": "phone", "value": "+44 791 112 4456" } ] },
    { "name": "Sam Ortiz", "ways": [ { "type": "email", "value": "sam@ortiz.dev" } ] }
  ],
  "notes": []
}
INFO
    # lint-skip-end
}

# Copies the test key into a new directory, so that each test has its own paper key path.

newKeyCopy() {
    local -n keyCopyRef=$1
    local dir; dir="${ makeTempDir; }"
    cp "${keyFile}" "${dir}/test.key" || fail
    keyCopyRef="${dir}/test.key"
}

# Sets file modification times from YYYYMMDDhhmm values, in order: key, key info, paper key.

setTimes() {
    local key="$1" info="$2" pdf="$3"
    touch -t "$4" "${key}" || fail
    touch -t "$5" "${info}" || fail
    touch -t "$6" "${pdf}" || fail
}

# ---- paperKeyCommand ----

testPaperKeyCommandDefaultKey() {
    local command; command="${ paperKeyCommand "${ defaultValtKeyFile; }"; }"
    assertEqual 'valt paper' "${command}" "the default key (wherever it is set) needs no path"
}

testPaperKeyCommandOtherKey() {
    local command; command="${ paperKeyCommand "${keyFile}"; }"
    assertEqual "valt paper ${ tildePath "${keyFile}"; }" "${command}"
}

# ---- remindPaperKey ----

testRemindIgnoresNonValtKey() {
    local file="${testDir}/not-a-key.txt"
    echo 'hello' > "${file}"
    local output; output="${ remindPaperKey "${file}" 2>&1; }"
    assertEqual 0 $? "remindPaperKey must succeed"
    assertEqual '' "${output}"
}

testRemindMissingPaperKey() {
    local key; newKeyCopy key
    local output; output="${ remindPaperKey "${key}" "${completedInfoFile}" 2>&1; }"
    assertEqual 0 $? "remindPaperKey must succeed"
    assertContains "No paper key backup exists" "${output}"
    assertContains "${ paperKeyCommand "${key}"; }" "${output}"
}

testRemindCurrentPaperKey() {
    local key; newKeyCopy key
    local pdf; pdf="${ _paperKeyFile "${key}"; }"
    local info="${testDir}/current.json"
    cp "${completedInfoFile}" "${info}" || fail
    setTimes "${key}" "${info}" "${pdf}" 202001010000 202001020000 202001030000
    local output; output="${ remindPaperKey "${key}" "${info}" 2>&1; }"
    assertEqual 0 $? "remindPaperKey must succeed when the paper key is current"
    assertEqual '' "${output}"
}

testRemindKeyNewerThanPaperKey() {
    local key; newKeyCopy key
    local pdf; pdf="${ _paperKeyFile "${key}"; }"
    local info="${testDir}/key-newer.json"
    cp "${completedInfoFile}" "${info}" || fail
    setTimes "${key}" "${info}" "${pdf}" 202001040000 202001010000 202001030000
    local output; output="${ remindPaperKey "${key}" "${info}" 2>&1; }"
    assertContains "is older than the key" "${output}"
}

testRemindKeyInfoNewerThanPaperKey() {
    local key; newKeyCopy key
    local pdf; pdf="${ _paperKeyFile "${key}"; }"
    local info="${testDir}/info-newer.json"
    cp "${completedInfoFile}" "${info}" || fail
    setTimes "${key}" "${info}" "${pdf}" 202001010000 202001040000 202001030000
    local output; output="${ remindPaperKey "${key}" "${info}" 2>&1; }"
    assertContains "key info has changed" "${output}"
}

# ---- paper command ----

testPaperGeneratesPdf() {
    declare -g paperTestKey; newKeyCopy paperTestKey
    local output; output="${ valt paper -k "${completedInfoFile}" "${paperTestKey}" 2>&1; }"
    assertEqual 0 $? "paper must succeed: ${output}"
    assertFile "${ _paperKeyFile "${paperTestKey}"; }"
    assertContains "Paper key file:" "${output}"
    [[ ${output} != *"previous paper key"* ]] || fail "first paper key must not report a replacement"
    assertContains "1. Print at least one copy." "${ stripAnsi "${output}"; }"
    assertContains "3. Store copies in secure locations" "${ stripAnsi "${output}"; }"
    assertContains "4. Back up your private key file" "${ stripAnsi "${output}"; }"
}

testPaperReplacesPdf() {
    local output; output="${ valt paper -k "${completedInfoFile}" "${paperTestKey}" 2>&1; }"
    assertEqual 0 $? "paper must succeed: ${output}"
    assertContains "5. Destroy any printed copies of the previous paper key" "${ stripAnsi "${output}"; }"
}

testPaperRelativePaths() {
    local key; newKeyCopy key
    cp "${completedInfoFile}" "${ dirName "${key}"; }/relative.json" || fail
    local output; output="${ cd "${ dirName "${key}"; }" && valt paper -k relative.json "${ baseName "${key}"; }" 2>&1; }"
    assertEqual 0 $? "paper with relative paths must succeed: ${output}"
    assertFile "${ _paperKeyFile "${key}"; }"
}

# Making the new key the default must not change where relative paths are looked for

testKeysRelativePaths() {
    local home; home="${ makeTempDir; }"
    local dir; dir="${ makeTempDir; }"
    cp "${completedInfoFile}" "${dir}/relative.json" || fail
    mkdir "${dir}/keys" || fail
    local output; output="${ cd "${dir}" && HOME="${home}" valt keys -n new -o keys -q -d -k relative.json 2>&1; }"
    assertEqual 0 $? "keys with relative paths must succeed: ${output}"
    assertContains "Default key set to" "${output}"
    assertFile "${dir}/keys/new-key.pdf"
    assertInFile "/keys/new.key" "${home}/.config/valt/valt.conf"
}

testPaperUsesTemplate() {
    local key; newKeyCopy key
    local template="${testDir}/template.typ"
    echo '#let data = json("data.json")
#data.undefinedTestVar' > "${template}"
    local output; output="${ valt paper -k "${completedInfoFile}" -t "${template}" "${key}" 2>&1; }"
    assertNotEqual 0 $? "a template using an undefined value must fail"
    assertContains "undefinedTestVar" "${output}" "custom template must be used"
    assertContains "could not generate the paper key PDF from ${ tildePath "${template}"; }" "${output}"
}

testPaperUsesStyle() {
    local key; newKeyCopy key
    local style="${testDir}/style.typ"
    echo '#let style(doc) = { set text(fill: undefinedTestColor); doc }' > "${style}"
    local output; output="${ valt paper -k "${completedInfoFile}" -c "${style}" "${key}" 2>&1; }"
    assertNotEqual 0 $? "a style using an undefined value must fail"
    assertContains "undefinedTestColor" "${output}" "the style file must be used"
    assertContains "style.typ is ${ tildePath "${style}"; }" "${output}"

    echo '#let style(doc) = { show heading: set text(fill: rgb("#7852ee")); doc }' > "${style}"
    output="${ valt paper -k "${completedInfoFile}" -c "${style}" "${key}" 2>&1; }"
    assertEqual 0 $? "a valid style must succeed: ${output}"
    assertFile "${ _paperKeyFile "${key}"; }"
}

testPaperPathWithSpace() {
    local dir="${testDir}/My Keys"
    mkdir "${dir}" || fail
    cp "${keyFile}" "${dir}/test.key" || fail
    local output; output="${ valt paper -k "${completedInfoFile}" "${dir}/test.key" 2>&1; }"
    assertEqual 0 $? "paper must succeed for a key in a directory with a space in its name: ${output}"
    assertFile "${dir}/test-key.pdf"
}

# The commands printed on the paper key must give the printed checksum, for the key file (as decoded from the QR code) and
# for the one converted from its PEM text, which must then open a file, however a scanning app changes the spaces and
# line endings

testPaperKeyFileCommands() {
    local template="${valtHome}/etc/key-doc-template.typ"
    local convert check; convert="${ grep 'base64 -d' "${template}"; }"
    check="${ grep '^sha256sum' "${template}" | sort -u; }"
    assertEqual 1 "${ wc -l <<< "${convert}" | tr -d ' '; }" "one command must convert the PEM text"
    assertEqual 1 "${ wc -l <<< "${check}" | tr -d ' '; }" "the same command must check either key file"
    local dir; dir="${ makeTempDir; }"
    local key; newKeyCopy key
    echo '#panic("checksum=" + json("data.json").generated.checksum)' > "${dir}/template.typ" || fail
    local output; output="${ valt paper -k "${completedInfoFile}" -t "${dir}/template.typ" "${key}" 2>&1; }"
    [[ ${output} =~ checksum=([0-9a-f]{16}) ]] || fail "could not get the printed checksum: ${output}"
    local checksum="${BASH_REMATCH[1]}"

    cp "${keyFile}" "${dir}/KEY_FILE" || fail
    assertEqual "${checksum}" "${ cd "${dir}" && bash -c "${check}"; }" "the key file's checksum"

    local pem; pem="${ armorKeyFile "${keyFile}"; }"
    local body="${pem#*$'\n'}"
    local first="${pem%%$'\n'*}" last="${pem##*$'\n'}"
    body="${body%$'\n'*}"
    local -A forms=(
        [exact]="${pem}"
        [crlf]="${pem//$'\n'/$'\r\n'}"
        [indented]="  ${pem//$'\n'/$' \n  '}"
        [blankLines]="${pem//$'\n'/$'\n\n'}"
        [oneBodyLine]="${first}"$'\n'"${body//$'\n'/ }"$'\n'"${last}"
        [badHeader]="${pem/BEGIN/BEG1N}"
    )
    echo 'secret' > "${dir}/file" || fail
    encrypt "${dir}/file" -R "${pubFile}" -o "${dir}/file.age" || fail
    local form
    for form in "${!forms[@]}"; do
        rm -f "${dir}/KEY_FILE" "${dir}/opened"
        printf '%s\n' "${forms[${form}]}" > "${dir}/TEXT_FILE" || fail
        ( cd "${dir}" && bash -c "${convert}" ) || fail "converting must succeed: ${form}"
        assertEqual "${checksum}" "${ cd "${dir}" && bash -c "${check}"; }" "the checksum of the PEM text: ${form}"
        output="${ valt decrypt "${dir}/file.age" -i "${dir}/KEY_FILE" -o "${dir}/opened" 2>&1; }"
        assertEqual 'secret' "${ cat "${dir}/opened"; }" "the converted key must open a file: ${form}: ${output}"
    done

    local wrong=A # a scanning error: the first character of the body, changed
    [[ ${body} == A* ]] && wrong=B
    printf '%s\n' "${first}" "${wrong}${body:1}" "${last}" > "${dir}/TEXT_FILE" || fail
    ( cd "${dir}" && bash -c "${convert}" ) || fail
    assertNotEqual "${checksum}" "${ cd "${dir}" && bash -c "${check}"; }" "a wrong character must change it"
}

# The recovery package's qrtool gives what qrtool does, but fails, saying what to try, if there is no code in the image

testRecoverQrtool() {
    local dir; dir="${ makeTempDir; }"
    local tool="${dir}/recover-qrtool"
    gsed "s|@qrtool@|${ command -v qrtool; }|" "${valtHome}/etc/recover-qrtool.sh" > "${tool}" && chmod +x "${tool}" || fail
    qrtool encode -r "${keyFile}" -l l -o "${dir}/key.png" || fail
    "${tool}" decode "${dir}/key.png" > "${dir}/key" || fail "a code must be decoded"
    cmp -s "${keyFile}" "${dir}/key" || fail "the key must be the same"

    printf 'P1 40 40\n%s\n' "${ printf '0 %.0s' {1..1600}; }" > "${dir}/blank.pbm" || fail
    qrtool encode -o "${dir}/small.png" 'x' && "${tool}" --version | grep -q qrtool || fail "other commands must be passed on"
    local output; output="${ "${tool}" decode "${dir}/blank.pbm" 2>&1 > "${dir}/key"; }"
    assertNotEqual 0 $? "an image without a code must fail"
    assertContains "No QR code could be read in the image" "${output}"
    assertContains "300 dpi" "${output}"
    assertEqual 0 "${ wc -c < "${dir}/key" | tr -d ' '; }"

    echo 'not an image' > "${dir}/photo.heic" || fail
    output="${ "${tool}" decode "${dir}/photo.heic" 2>&1 > "${dir}/key"; }"
    assertNotEqual 0 $? "a file that is not an image must fail"
    assertContains "often HEIC" "${output}"
}

# typst 0.15 or later is required, for the variable fonts.

testTypstVersionCheck() {
    local fakeVersion # not 'version', which the fake would see as _assertTypstVersion's own local
    for fakeVersion in 0.15.0 0.15.1 0.16.0 1.0.0; do
        typst() { echo "typst ${fakeVersion} (abcdef12)"; }
        ( _assertTypstVersion ) > /dev/null 2>&1 || fail "typst ${fakeVersion} must be accepted"
    done
    typst() { echo 'typst 0.14.2 (abcdef12)'; }
    local output; output="${ ( _assertTypstVersion ) 2>&1; }"
    assertNotEqual 0 $? "typst 0.14 must be rejected"
    assertContains 'typst 0.14.2 is too old' "${output}"
    unset -f typst
}

# The template's data: every key info value (notes always a list), plus generated values.

testPaperDocumentData() {
    local info="${testDir}/data.json"
    jq 'del(.notes) | .favoriteColor = "blue" | .pets = ["cat", "dog"]' "${completedInfoFile}" > "${info}" || fail
    local jsonFile="${testDir}/document-data.json"
    _writeDocumentData "${info}" 0123456789abcdef bob.key "${jsonFile}"
    assertEqual 'Bob Barker' "${ jq -r '.author' "${jsonFile}"; }"
    assertEqual 2 "${ jq '.contacts | length' "${jsonFile}"; }"
    assertEqual 'Sam Ortiz' "${ jq -r '.contacts[1].name' "${jsonFile}"; }"
    assertEqual '[]' "${ jq -c '.notes' "${jsonFile}"; }" "notes must always be a list"
    assertEqual 'blue' "${ jq -r '.favoriteColor' "${jsonFile}"; }"
    assertEqual '["cat","dog"]' "${ jq -c '.pets' "${jsonFile}"; }"
    assertEqual '0123456789abcdef' "${ jq -r '.generated.checksum' "${jsonFile}"; }"
    assertEqual 'bob.key' "${ jq -r '.generated.keyFile' "${jsonFile}"; }"
    assertEqual 'key.pem' "${ jq -r '.generated.armoredKey' "${jsonFile}"; }"
    assertEqual '' "${ jq -r '.generated.keyCreated' "${jsonFile}"; }" "with no public key, the created date is unknown"

    # The created date is from the public key next to the key; the key's name is without its directory

    local dir; dir="${ makeTempDir; }"
    touch "${dir}/bob.key" || fail
    printf '# created: 2026-03-07T16:57:47-07:00\n#\nage1pq1example\n' > "${dir}/bob.pub" || fail
    _writeDocumentData "${info}" 0123456789abcdef "${dir}/bob.key" "${jsonFile}"
    assertEqual 'bob.key' "${ jq -r '.generated.keyFile' "${jsonFile}"; }"
    assertEqual 'March 7, 2026' "${ jq -r '.generated.keyCreated' "${jsonFile}"; }"
}

# A key with its own key info file (see keyInfoFileFor) is reminded when that changes, not the shared one

testRemindUsesKeysOwnInfo() {
    local key; newKeyCopy key
    local pdf; pdf="${ _paperKeyFile "${key}"; }"
    local own; own="${ ownKeyInfoFile "${key}"; }"
    local shared; shared="${ sharedKeyInfoFile; }"
    mkdir -p "${ dirName "${shared}"; }" || fail
    cp "${completedInfoFile}" "${own}" || fail
    cp "${completedInfoFile}" "${shared}" || fail
    setTimes "${key}" "${own}" "${pdf}" 202001010000 202001020000 202001030000
    touch -t 202001040000 "${shared}" || fail
    local output; output="${ remindPaperKey "${key}" 2>&1 < /dev/null; }"
    [[ ${output} != *"key info has changed"* ]] || fail "a change to the shared key info must not matter: ${output}"
    touch -t 202001040000 "${own}" || fail
    output="${ remindPaperKey "${key}" 2>&1 < /dev/null; }"
    assertContains "key info has changed" "${output}"
    rm -f "${shared}"
}

# A key's paper key is made from its own key info file if it has one, otherwise from the shared one, which says how to
# give it its own

testPaperUsesKeysOwnInfo() {
    local key; newKeyCopy key
    key="${ cd "${ dirName "${key}"; }" && pwd -P; }/${ baseName "${key}"; }" # physical, as valt reports it (e.g. /private/var)
    local own; own="${ ownKeyInfoFile "${key}"; }"
    local shared; shared="${ sharedKeyInfoFile; }"
    mkdir -p "${ dirName "${shared}"; }" || fail
    cp "${completedInfoFile}" "${shared}" || fail
    local output; output="${ valt paper "${key}" 2>&1; }"
    assertEqual 0 $? "paper must succeed with the shared key info: ${output}"
    output="${ stripAnsi "${output}"; }"
    assertContains "Key info file:  ${ tildePath "${shared}"; }" "${output}"
    assertContains "--own" "${output}" "a key other than the default must be told how to give it its own key info"

    cp "${incompleteInfoFile}" "${own}" || fail
    output="${ valt paper "${key}" 2>&1; }"
    assertContains "is not complete yet" "${output}" "paper must use the key's own, incomplete, key info"

    cp "${completedInfoFile}" "${own}" || fail
    output="${ stripAnsi "${ valt paper "${key}" 2>&1; }"; }"
    assertContains "Key info file:  ${ tildePath "${own}"; }" "${output}"
    [[ ${output} != *"--own"* ]] || fail "a key with its own key info must not be told how to make some: ${output}"
    rm -f "${shared}"
}

testPaperIncompleteKeyInfo() {
    local key; newKeyCopy key
    local output; output="${ valt paper -k "${incompleteInfoFile}" "${key}" 2>&1; }"
    assertContains "is not complete yet" "${output}"
    assertContains "a closing line" "${output}" "what is missing must be listed"
    assertFileDoesNotExist "${ _paperKeyFile "${key}"; }"
}

testPaperRejectsNameAndKeyFile() {
    local output; output="${ valt paper -n test "${keyFile}" 2>&1; }"
    assertContains "not both" "${output}"
}

testPaperMissingKeyFile() {
    local output; output="${ valt paper "${testDir}/missing.key" 2>&1; }"
    assertContains "not found" "${output}"
}

# ---- keys command ----

testKeysDefaultName() {
    local dir; dir="${ makeTempDir; }"
    local output; output="${ valt keys -o "${dir}" -q --no-pdf 2>&1; }"
    assertEqual 0 $? "keys must succeed: ${output}"
    assertFile "${dir}/alex.key"
    assertFile "${dir}/alex.pub"
}

testKeysDefersPdfWhenKeyInfoIncomplete() {
    local dir; dir="${ makeTempDir; }"
    local output; output="${ valt keys -n test -o "${dir}" -q -k "${incompleteInfoFile}" 2>&1; }"
    assertEqual 0 $? "keys must succeed: ${output}"
    assertFile "${dir}/test.key"
    assertFileDoesNotExist "${dir}/test-key.pdf"
    assertContains "Paper key not generated" "${output}"
    assertContains "valt paper ${ tildePath "${dir}/test.key"; } -k ${ tildePath "${incompleteInfoFile}"; }" "${output}"
}

testValtVersion() {
    local output; output="${ valt -v 2>&1; }"
    assertEqual 0 $? "valt -v must succeed: ${output}"
    assertContains "valt " "${output}"
}

testValtHelp() {
    local output; output="${ valt --help 2>&1; }"
    assertContains "keys" "${output}"
    assertContains "paper" "${output}"
    assertContains "Print the version." "${output}"
}

testKeysHelp() {
    local output; output="${ valt keys --help 2>&1; }"
    assertContains "-q, --quick" "${output}"
    assertContains "Same as --no-advice --no-verify, and the default key is not offered" "${output}"
}

# Without RAM storage, it says what is on disk meanwhile: not the passphrase, which paper keys never contain

testWarnsWhatIsOnDisk() {
    local rayvnTest_NoRamTemp=1
    local dir output; output="${ _initSecureTempDir dir 2>&1; }"
    output="${ stripAnsi "${output}"; }"
    assertContains "key info" "${output}"
    [[ ${output} == *passphrase* ]] && fail "must not say that the passphrase is on disk: ${output}"
    return 0
}

declare -gx USER='alex' # so that the default key name is alex
declare -gx HOME; HOME="${ mktemp -d; }" # so that the real valt config (e.g. the shared key info file) is never touched
source rayvn.up 'rayvn/test' 'valt/paper-keys' 'valt/encrypt'
main "$@"

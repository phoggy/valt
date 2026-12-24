#!/usr/bin/env bash

# The paper key questions (printed, passphrase noted, stored) that remindPaperKey asks, then the key backup question,
# asked whatever the paper key's state, with answers given by rayvnTest_PaperKeyAnswers. HOME is a temp dir, so that
# the answers are recorded there rather than in the real valt config.

main() {
    init "$@"

    testAsksPrintedThenStored
    testStoredAsksBackupOnly
    testPrintedThenRemindAsksTheRest
    testNotedThenRemindAsksTheRest
    testRemindPostpones
    testNoAnswerRemindsTomorrow
    testRemindZeroDaysAsksNextTime
    testStopAsking
    testStopAskingAboutBackup
    testNoPaperKeyStillAsksBackup
    testPaperKeyBackedUpBeforeCounts
    testRegeneratedPaperKeyAsksAgain
    testNoQuestionsWithoutTerminal
    testNoQuestionsForOutOfDatePaperKey
    testEncryptAsks
    testAnyCommandAsks
    testCommandAsksAboutDefaultKeyOnly
    testNoRemindersWhenDisabled
    testClearPaperKeyState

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

    declare -g keyDir pubFile keyFile
    keyDir="${ makeTempDir; }"
    newValtKeys 'test' "${keyDir}" pubFile keyFile
}

# Sets up a key copy with a current paper key (a stand-in PDF newer than the key and key info), setting the named vars
# to the key, key info and PDF paths.

newPaperKeySetup() {
    local -n setupKeyRef=$1
    local -n setupInfoRef=$2
    local -n setupPdfRef=$3
    local dir; dir="${ makeTempDir; }"
    cp "${keyFile}" "${dir}/test.key" || fail
    cp "${pubFile}" "${dir}/test.pub" || fail
    echo '{}' > "${dir}/key-info.json"
    echo "paper key ${dir}" > "${dir}/test-key.pdf"
    touch -t 202001010000 "${dir}/test.key" "${dir}/test.pub" "${dir}/key-info.json" || fail
    touch -t 202101010000 "${dir}/test-key.pdf" || fail # not now, which a file touched next can have too
    setupKeyRef="${dir}/test.key"
    setupInfoRef="${dir}/key-info.json"
    setupPdfRef="${ _paperKeyFile "${dir}/test.key"; }" # the path as valt records it (symlinks resolved)
}

# Runs remindPaperKey with the given answers (separated by spaces), setting the named var to its output and
# leftoverRef to any answers it did not use.

remindWith() {
    local -n remindOutputRef=$1
    local -n remindLeftoverRef=$2
    local answers="$3" key="$4" info="$5"
    declare -g rayvnTest_PaperKeyAnswers="${answers}"
    remindOutputRef="${ remindPaperKey "${key}" "${info}" 2>&1; }"
    remindOutputRef="${ stripAnsi "${remindOutputRef}"; }" # compare the text, not its styling
    remindLeftoverRef="${rayvnTest_PaperKeyAnswers}"
    unset rayvnTest_PaperKeyAnswers
}

assertState() {
    local pdf="$1" expected="$2"
    local state remindAfter
    _readPaperKeyState "${pdf}" state remindAfter
    assertEqual "${expected}" "${state}" "paper key state is '${state}', not '${expected}', in ${FUNCNAME[1]}"
}

# The key backup's reminder, recorded under the key file's resolved path (unlike a paper key's, under its path as given)

assertKeyRemindInDays() {
    local key; setFileVar key "$1" "key file"
    assertRemindInDays "${key}" $2
}

# The key backup's state, recorded under the key file's resolved path

assertKeyState() {
    local key expected="$2" state remindAfter
    setFileVar key "$1" "key file"
    _readPaperKeyState "${key}" state remindAfter
    assertEqual "${expected}" "${state}" "key backup state is '${state}', not '${expected}', in ${FUNCNAME[1]}"
}

# Fails unless the reminder for a paper key is due about the given number of days from now. For a key's backup, use
# assertKeyRemindInDays.

assertRemindInDays() {
    local pdf="$1" days=$2
    local state remindAfter
    _readPaperKeyState "${pdf}" state remindAfter
    local expected=$(( EPOCHSECONDS + days * 86400 ))
    (( remindAfter >= expected - 60 && remindAfter <= expected + 60 )) \
        || fail "the reminder must be due in ${days} days: ${remindAfter} vs ${expected}"
}

testAsksPrintedThenStored() {
    local key info pdf output leftover; newPaperKeySetup key info pdf
    remindWith output leftover 'yes yes yes yes' "${key}" "${info}"
    assertEqual '' "${leftover}" "the three paper key questions and the backup question must be asked"
    assertContains "ready if ever needed" "${output}"
    assertContains "KEY BACKUP REMINDER" "${output}"
    assertContains "private key is backed up" "${output}"
    assertState "${pdf}" stored
    assertKeyState "${key}" backedUp

    remindWith output leftover 'yes' "${key}" "${info}"
    assertEqual 'yes' "${leftover}" "a stored paper key and a backed up key must not be asked about"
}

# A stored paper key is asked nothing more, and not told again that it is ready, but the key's backup still is.

testStoredAsksBackupOnly() {
    local key info pdf output leftover; newPaperKeySetup key info pdf
    _writePaperKeyState "${pdf}" stored 0
    remindWith output leftover 'remind:3' "${key}" "${info}"
    [[ ${output} == *"ready if ever needed"* ]] && fail "a stored paper key must not be called ready again"
    assertState "${pdf}" stored
    assertKeyState "${key}" new
    assertKeyRemindInDays "${key}" 3

    remindWith output leftover 'yes' "${key}" "${info}"
    assertEqual 'yes' "${leftover}" "nothing must be asked before the backup reminder is due"
}

testPrintedThenRemindAsksTheRest() {
    local key info pdf output leftover; newPaperKeySetup key info pdf
    remindWith output leftover 'yes remind:2 remind:2' "${key}" "${info}"
    assertContains "the next time you use valt after 2 days." "${output}"
    assertState "${pdf}" printed
    assertRemindInDays "${pdf}" 2
    assertKeyRemindInDays "${key}" 2

    remindWith output leftover 'yes' "${key}" "${info}"
    assertEqual 'yes' "${leftover}" "nothing must be asked before the reminders are due"

    _writePaperKeyState "${pdf}" printed 0 # the paper key reminder is now due
    remindWith output leftover 'yes yes yes' "${key}" "${info}"
    assertEqual 'yes' "${leftover}" "only the passphrase and stored questions must be asked"
    assertState "${pdf}" stored
}

testNotedThenRemindAsksTheRest() {
    local key info pdf output leftover; newPaperKeySetup key info pdf
    remindWith output leftover 'yes yes remind:1 remind:1' "${key}" "${info}"
    assertState "${pdf}" noted
    assertRemindInDays "${pdf}" 1

    _writePaperKeyState "${pdf}" noted 0 # the paper key reminder is now due
    remindWith output leftover 'yes yes' "${key}" "${info}"
    assertEqual 'yes' "${leftover}" "only the stored question must be asked"
    assertState "${pdf}" stored
}

testRemindPostpones() {
    local key info pdf output leftover; newPaperKeySetup key info pdf
    remindWith output leftover 'remind:5 remind:5' "${key}" "${info}"
    assertContains "after 5 days." "${output}"
    assertState "${pdf}" new
    assertRemindInDays "${pdf}" 5
}

testRemindZeroDaysAsksNextTime() {
    local key info pdf output leftover; newPaperKeySetup key info pdf
    remindWith output leftover 'yes remind:0 remind:0' "${key}" "${info}"
    assertContains "I'll ask again the next time you use valt." "${output}"
    assertState "${pdf}" printed
    remindWith output leftover 'yes yes yes' "${key}" "${info}"
    assertEqual '' "${leftover}" "0 days must ask again the next time"
    assertState "${pdf}" stored
    assertKeyState "${key}" backedUp
}

testNoAnswerRemindsTomorrow() {
    local key info pdf output leftover; newPaperKeySetup key info pdf
    remindWith output leftover 'timeout' "${key}" "${info}"
    assertContains "after 1 day." "${output}"
    assertRemindInDays "${pdf}" 1
}

testStopAsking() {
    local key info pdf output leftover; newPaperKeySetup key info pdf
    remindWith output leftover 'stop remind:3' "${key}" "${info}" # stop the paper key questions, postpone the backup
    assertContains "no more questions about this paper key" "${output}"
    assertState "${pdf}" stopped

    remindWith output leftover 'yes' "${key}" "${info}"
    assertEqual 'yes' "${leftover}" "nothing must be asked once stopped"
}

testRegeneratedPaperKeyAsksAgain() {
    local key info pdf output leftover; newPaperKeySetup key info pdf
    remindWith output leftover 'yes yes yes yes' "${key}" "${info}"
    assertState "${pdf}" stored

    echo "regenerated" > "${pdf}" # same path, new contents
    assertState "${pdf}" new
    remindWith output leftover 'yes yes yes yes' "${key}" "${info}"
    assertEqual 'yes' "${leftover}" "a regenerated paper key must be asked about again, but not the key's backup"
}

testStopAskingAboutBackup() {
    local key info pdf output leftover; newPaperKeySetup key info pdf
    remindWith output leftover 'stop stop' "${key}" "${info}"
    assertContains "no more questions about backing up this key" "${output}"
    assertKeyState "${key}" stopped
    remindWith output leftover 'yes' "${key}" "${info}"
    assertEqual 'yes' "${leftover}" "nothing must be asked once both are stopped"
}

# With no paper key yet, there are no paper key questions, only the warning, but the key's backup is still asked about

testNoPaperKeyStillAsksBackup() {
    local key info pdf output leftover; newPaperKeySetup key info pdf
    rm -f "${pdf}" || fail
    remindWith output leftover 'yes' "${key}" "${info}"
    assertContains "No paper key backup exists" "${output}"
    assertContains "private key is backed up" "${output}"
    assertEqual '' "${leftover}" "the backup question must be asked"
    assertKeyState "${key}" backedUp
}

# A paper key whose questions were answered when they included the key's backup (state backedUp) means it was backed up

testPaperKeyBackedUpBeforeCounts() {
    local key info pdf output leftover; newPaperKeySetup key info pdf
    _writePaperKeyState "${pdf}" backedUp 0
    remindWith output leftover 'yes' "${key}" "${info}"
    assertEqual 'yes' "${leftover}" "nothing must be asked"
    assertKeyState "${key}" backedUp
}

testNoQuestionsWithoutTerminal() {
    local key info pdf; newPaperKeySetup key info pdf
    unset rayvnTest_PaperKeyAnswers
    local output; output="${ remindPaperKey "${key}" "${info}" 2>&1 < /dev/null; }"
    assertEqual '' "${output}" "nothing must be asked without a terminal"
    assertState "${pdf}" new
}

testNoQuestionsForOutOfDatePaperKey() {
    local key info pdf output leftover; newPaperKeySetup key info pdf
    touch "${info}" # the key info is now newer than the paper key
    remindWith output leftover 'yes yes' "${key}" "${info}"
    assertEqual 'yes' "${leftover}" "an out of date paper key must not be asked about, only the key's backup"
    assertContains "key info has changed" "${output}"
}

# valt encrypt (which signs) asks once it has encrypted the file.

testEncryptAsks() {
    local key info pdf; newPaperKeySetup key info pdf
    local file; file="${ dirName "${key}"; }/secret.txt"
    echo 'secret' > "${file}"
    local output; output="${ VALT_KEY_FILE="${key}" rayvnTest_PaperKeyAnswers='yes remind:3' valt encrypt "${file}" 2>&1; }"
    assertEqual 0 $? "encrypt must succeed: ${output}"
    output="${ stripAnsi "${output}"; }"
    assertFile "${file}.age"
    assertContains "after 3 days." "${output}"
    assertState "${pdf}" printed
}

# Any command asks, not only those that sign: here, generating a passphrase.

testAnyCommandAsks() {
    local key info pdf; newPaperKeySetup key info pdf
    local output; output="${ VALT_KEY_FILE="${key}" rayvnTest_PaperKeyAnswers='remind:4' valt passphrase 2>&1; }"
    assertEqual 0 $? "passphrase must succeed: ${output}"
    assertContains "after 4 days." "${ stripAnsi "${output}"; }"
    assertState "${pdf}" new
}

# Only the default key is asked about: someone recovering files passes another's key with -i.

testCommandAsksAboutDefaultKeyOnly() {
    local key info pdf other otherInfo otherPdf
    newPaperKeySetup key info pdf
    newPaperKeySetup other otherInfo otherPdf
    local output; output="${ VALT_KEY_FILE="${key}" rayvnTest_PaperKeyAnswers='stop' valt verify -i "${other}" 2>&1; }"
    assertEqual 0 $? "verify must succeed: ${output}"
    assertState "${pdf}" stopped
    assertState "${otherPdf}" new
}

testNoRemindersWhenDisabled() {
    local key info pdf; newPaperKeySetup key info pdf
    local output; output="${ VALT_KEY_FILE="${key}" VALT_NO_PAPER_KEY_REMINDERS=1 rayvnTest_PaperKeyAnswers='stop' \
        valt passphrase 2>&1; }"
    assertEqual 0 $? "passphrase must succeed: ${output}"
    assertState "${pdf}" new
}

# Clearing a paper key's answers asks again, and leaves other paper keys' answers.

testClearPaperKeyState() {
    local key info pdf otherKey otherInfo otherPdf output leftover
    newPaperKeySetup key info pdf
    newPaperKeySetup otherKey otherInfo otherPdf
    remindWith output leftover 'stop' "${key}" "${info}"
    remindWith output leftover 'stop' "${otherKey}" "${otherInfo}"
    _clearPaperKeyState "${pdf}"
    assertState "${pdf}" new
    assertState "${otherPdf}" stopped
}

# Use a temp HOME, so that the paper key state file is not the real one

declare -gx HOME; HOME="${ mktemp -d; }"
source rayvn.up 'rayvn/test' 'valt/keys' 'valt/paper-keys'
main "$@"

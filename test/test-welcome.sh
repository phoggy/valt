#!/usr/bin/env bash

# The welcome ('valt welcome', and before the commands that need your own key while there is none), and the guide
# installed with valt that it points to. valt runs with a fresh home directory, so the real valt config is never
# touched, and without a terminal, so the welcome's questions are not asked.

main() {
    init "$@"

    testCommandWithoutKeyFails
    testIdentitySkipsWelcome
    testRecoverSkipsWelcome
    testCommandNeedingNoKeyRuns
    testKeysWithoutTerminalGoesAhead
    testWelcomeCreatesDefaultKey
    testWelcomeWithKeyKeepsIt
    testGuideCopy
    testGuideCommandWithoutDisplay
    testOpeningGuideMarksItSeen
    testKeyInfoPageLinksToGuide
    testSiteGuide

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
    declare -gx skipKeyPassphraseAdvice=1 allowWeakKeyPassphrase=1

    declare -g keyDir pubFile keyFile
    keyDir="${ makeTempDir; }"
    newValtKeys 'other' "${keyDir}" pubFile keyFile
}

# Sets testHome to a fresh home directory, with a file to encrypt in it.

newTestHome() {
    declare -g testHome; testHome="${ makeTempDir; }"
    echo 'secret' > "${testHome}/file.txt"
    unset VALT_KEY_FILE VALT_NO_PAPER_KEY_REMINDERS
}

# Runs valt in the test home, as user alex, without a terminal, outputting what it shows without colors.

valtInTestHome() {
    local -x HOME="${testHome}" USER=alex
    local output status
    output="${ cd "${testHome}" && valt "$@" < /dev/null 2>&1; }"
    status=$?
    stripAnsi "${output}"
    return ${status}
}

testCommandWithoutKeyFails() {
    newTestHome
    local output; output="${ valtInTestHome encrypt file.txt; }"
    assertNotEqual 0 $? "encrypt must fail with no key: ${output}"
    assertContains "There is no valt key yet. Run 'valt welcome' at a terminal" "${output}" # a warning, before the failure
    assertFileDoesNotExist "${testHome}/file.txt.age"
}

testIdentitySkipsWelcome() {
    newTestHome
    local output; output="${ valtInTestHome encrypt -i "${keyFile}" file.txt; }"
    assertEqual 0 $? "encrypt with --identity must succeed: ${output}"
    assertFile "${testHome}/file.txt.age"
    [[ ${output} != *welcome* ]] || fail "a key given with --identity needs no welcome: ${output}"
}

# The recover package sets VALT_NO_PAPER_KEY_REMINDERS: heirs decrypt with another's key, so never get the welcome

testRecoverSkipsWelcome() {
    newTestHome
    local output; output="${ VALT_NO_PAPER_KEY_REMINDERS=1 valtInTestHome encrypt file.txt; }"
    assertNotEqual 0 $? "encrypt must still fail with no key: ${output}"
    [[ ${output} != *"valt welcome"* ]] || fail "the recover package must not offer the welcome: ${output}"
}

testCommandNeedingNoKeyRuns() {
    newTestHome
    local output; output="${ valtInTestHome passphrase; }"
    assertEqual 0 $? "passphrase needs no key: ${output}"
    [[ ${output} != *welcome* ]] || fail "passphrase must not mention the welcome without a terminal: ${output}"
}

testKeysWithoutTerminalGoesAhead() {
    newTestHome
    local output; output="${ valtInTestHome keys --no-pdf; }"
    assertEqual 0 $? "keys must succeed: ${output}"
    assertFile "${testHome}/.config/valt/alex.key"
    [[ ${output} != *"Welcome to valt"* ]] || fail "keys without a terminal must not show the welcome: ${output}"
}

testWelcomeCreatesDefaultKey() {
    newTestHome
    local output; output="${ valtInTestHome welcome; }"
    assertEqual 0 $? "welcome must succeed: ${output}"
    assertContains "Welcome to valt" "${output}"
    assertContains "First, the essentials:" "${output}" # no terminal, so the guide is not offered
    assertContains "~/.config/valt/guide.html" "${output}" # the copy a browser can open
    assertContains "You're set up." "${output}"
    assertFile "${testHome}/.config/valt/alex.key"
    assertFileDoesNotExist "${testHome}/.config/valt/guide.seen" # only the essentials were shown: it is offered again
    assertContains "Default key: ~/.config/valt/alex.key" "${ valtInTestHome default-key; }" "the new key is the default"

    output="${ valtInTestHome encrypt file.txt; }"
    assertEqual 0 $? "encrypt must succeed once there is a key: ${output}"
}

testWelcomeWithKeyKeepsIt() {
    newTestHome
    valtInTestHome keys --no-pdf > /dev/null || fail "could not create a key"
    local before; before="${ cat "${testHome}/.config/valt/alex.key"; }"
    local output; output="${ valtInTestHome welcome; }"
    assertEqual 0 $? "welcome must succeed: ${output}"
    assertContains "Welcome back" "${output}"
    assertContains "Your default key is ~/.config/valt/alex.key." "${output}"
    assertContains "To create another key pair, run valt keys." "${output}"
    assertEqual "${before}" "${ cat "${testHome}/.config/valt/alex.key"; }" "the key must not change"
}

testGuideCopy() {
    local copy; copy="${ valtGuideCopy; }" # in the test's valt config dir
    assertEqual "${ configDirPath -p valt guide.html; }" "${copy}"
    assertEqual "${ cat "${valtHome}/etc/guide.html"; }" "${ cat "${copy}"; }" "a copy of the installed guide"
    echo 'an older guide' > "${copy}"
    valtGuideCopy > /dev/null
    assertEqual "${ cat "${valtHome}/etc/guide.html"; }" "${ cat "${copy}"; }" "a copy that differs is updated"
}

testGuideCommandWithoutDisplay() {
    newTestHome
    local output; output="${ rayvnTest_NoDisplay=1 valtInTestHome guide; }"
    assertEqual 0 $? "guide must succeed without a display: ${output}"
    assertContains '~/.config/valt/guide.html' "${output}" # the copy a browser can open
    assertContains 'https://rayvn.ink/valt/guide/' "${output}"
    assertFile "${testHome}/.config/valt/guide.html"
}

# Only opening the guide in a browser marks it seen, so that the welcome stops offering it; here the browser is a stub

testOpeningGuideMarksItSeen() {
    newTestHome
    local script='source rayvn.up rayvn/core valt/guide
        openLocalPage() { [[ ${stubOpens} == 1 ]]; }
        openValtGuide; valtGuideSeen && echo seen || echo unseen'
    local -x HOME="${testHome}" rayvnTest_ModifiableFunctions=1 rayvnTest_NonInteractive=1
    assertEqual unseen "${ stubOpens=0 "${BASH}" --noprofile --norc -c "${script}" 2>&1; }" "a guide that did not open"
    assertEqual seen "${ stubOpens=1 "${BASH}" --noprofile --norc -c "${script}" 2>&1; }" "a guide that opened"
}

testKeyInfoPageLinksToGuide() {
    local dir; dir="${ makeTempDir; }"
    local page keys
    newKeyInfoPage "${dir}/none.json" "${dir}" page keys $(( EPOCHSECONDS + 60 ))
    assertInFile 'href="guide.html#where-to-keep"' "${page}"
    assertEqual "${ cat "${valtHome}/etc/guide.html"; }" "${ cat "${dir}/guide.html"; }" "the guide beside the page"
    assertNotInFile 'GUIDE_URL' "${page}"
    assertNotInFile 'panel-strength' "${page}" # the explanations are in the guide
}

testSiteGuide() {
    local file; file="${ makeTempDir; }/guide/index.html"
    writeSiteGuide "${file}"
    assertInFile 'title: Guide' "${file}"
    local section
    for section in understand strength detail; do
        assertInFile "<section id=\"${section}\" class=\"valt-guide-section\">" "${file}"
    done
    assertNotInFile 'guide:begin' "${file}"
    assertNotInFile 'class="site-nav"' "${file}" # only the sections, not the local page around them
}

source rayvn.up 'rayvn/test' 'valt/keys' 'valt/guide' 'valt/key-info'
main "$@"

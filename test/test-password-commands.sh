#!/usr/bin/env bash

main() {
    init "$@"

    # passphrase
    testPassphraseDefault
    testPassphraseOptions
    testPassphraseWithoutSeparator
    testPassphraseHasNoCheck
    testPassphraseHasNoCount
    testPassphraseNeedsWholeTerminal
    testPassphraseListIsCleared
    testPassphraseListCancelled
    testClearedWithoutAlternateScreen
    testSmallWindowRefused
    testDifferentPassword
    testNewKeyListNeedsWholeTerminal

    # typed passphrases (the interactive path, with only the terminal input simulated)
    testTypedStrongPassphraseAccepted
    testTypedWeakPassphraseRejected
    testTypedKeyPassphraseMakesValidKey

    # password
    testPasswordOptions
    testPasswordHasNoCount
    testPasswordIsCleared

    # pass-check
    testPassCheckWeak
    testPassCheckStrongForFile
    testPassCheckDefaultsToAccount
    testPassCheckUnchecked

    # pass-check --breach-only
    testBreachOnlyFound
    testBreachOnlyFoundOnce
    testBreachOnlyNotFound
    testBreachOnlyApiError
    testBreachOnlyUnexpectedReplies
    testBreachOnlyHttpError
    testHashNotInArguments
    testSecretNotInEnvironment
    testGeneratedPassphraseNotInEnvironment
    testPassCheckNoInput
    testPassCheckOneUseCase

    return 0
}

init() {
    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done

    # Use a local copy of the HaveIBeenPwned range API, so that tests are offline and deterministic.

    declare -g fakeApiDir; fakeApiDir="${ makeTempDir; }"
    mkdir "${fakeApiDir}/range" || fail
    declare -gx rayvnTest_PwnedApiUrl="file://${fakeApiDir}"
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

# ---- passphrase ----

testPassphraseDefault() {
    local output; output="${ valt passphrase 2> /dev/null; }"
    assertEqual 0 $? "passphrase must succeed"
    local -a words; read -ra words <<< "${output}"
    assertEqual 5 "${#words[@]}" "default passphrase must have 5 words: ${output}"
}

testPassphraseOptions() {
    local -a lines; mapfile -t lines < <(valt passphrase -w 4 -s + 2> /dev/null)
    assertEqual 1 "${#lines[@]}" "one passphrase must be written when output is not a terminal"
    local -a words; IFS='+' read -ra words <<< "${lines[0]}"
    assertEqual 4 "${#words[@]}" "--words and --separator must be used: ${lines[0]}"
}

# An empty separator is none, rather than the default

testPassphraseWithoutSeparator() {
    local output arg
    for arg in -s --separator --separator=; do
        if [[ ${arg} == *= ]]; then
            output="${ valt passphrase -w 3 "${arg}" 2>&1; }"
        else
            output="${ valt passphrase -w 3 "${arg}" '' 2>&1; }"
        fi
        assertEqual 0 $? "${arg}: ${output}"
        [[ ${output} =~ ^[^[:space:]]{6,}$ ]] || fail "${arg}: the words must have nothing between them: ${output}"
    done

    # One that looks like an option is still a separator

    output="${ valt passphrase -w 2 -s -- 2>&1; }"
    assertEqual 0 $? "${output}"
    [[ ${output} =~ ^[a-z-]+--[a-z-]+$ ]] || fail "'--' must be between the words: ${output}"
}

# Checking moved to 'valt pass-check'.

testPassphraseHasNoCheck() {
    local output; output="${ valt passphrase --check 2>&1 < /dev/null; }"
    assertEqual 1 $? "a usage error must exit 1"
    assertContains "unknown option: --check" "${output}" "passphrase --check must no longer be accepted"
}

testPassphraseHasNoCount() {
    local output; output="${ valt passphrase --count 2 2>&1 < /dev/null; }"
    assertEqual 1 $? "a usage error must exit 1"
    assertContains "unknown option: --count" "${output}"
}

# Runs a shell command in a pseudo-terminal, sending the next of the keys each time a question is asked, and sets the
# named var to all that was written, ending with 'exit=STATUS'. Args: resultVar keys (as expect's send, separated by
# spaces) command [rows]

passphraseOnTerminal() {
    local -n _onTerminalRef=$1
    local dir; dir="${ makeTempDir; }"
    # lint-skip-start (an expect script)
    cat > "${dir}/passphrase.exp" << 'EOF'
set timeout 30
set stty_init "rows [lindex $argv 2] cols 120"
set keys [split [lindex $argv 0] " "]
set next 0
spawn env -u rayvnTest_NonInteractive VALT_NO_PAPER_KEY_REMINDERS=1 bash -c [lindex $argv 1]
expect {
    -ex "\x1b\[6n" {
        # A question asks where the cursor is, then hides it, and is then ready for a key
        send "\x1b\[30;1R"
        expect -ex "\x1b\[?25l" {}
        sleep 0.5
        send [subst -nocommands -novariables [lindex $keys $next]]
        incr next
        exp_continue
    }
    eof {}
    timeout { puts "TIMED OUT" }
}
puts "exit=[lindex [wait] 3]"
EOF
    # lint-skip-end
    _onTerminalRef="${ expect "${dir}/passphrase.exp" "$2" "$3" "${4:-40}" 2>&1; }"
}

hasExpect() {
    [[ -n ${ type -P expect; } ]] && return 0
    show warning "skipped: expect is not installed"
    return 1
}

# With only stdout a terminal, the list could not be cleared: nothing must be shown

testPassphraseNeedsWholeTerminal() {
    hasExpect || return 0
    local errors; errors="${ makeTempFile; }"
    local output; passphraseOnTerminal output '\r' "valt passphrase -s + 2> '${errors}'"
    assertContains 'exit=1' "${output}"
    assertInFile 'while output or error output is redirected' "${errors}"
    [[ ${output#*$'\n'} != *[a-z]+[a-z]* ]] || fail "a passphrase was left on the terminal: ${output}"
}

# On a terminal, passphrases must be shown only on the alternate screen, and never given to another program, even if
# the environment has variables of the same names or tells bash to export everything

testPassphraseListIsCleared() {
    hasExpect || return 0
    checkPassphraseListIsCleared "phrase='' line='' phrases='' REPLY=''"
    checkPassphraseListIsCleared "SHELLOPTS=allexport"
}

checkPassphraseListIsCleared() {
    local dir; dir="${ makeTempDir; }"
    mkdir "${dir}/bin" || fail
    printf '%s\n' '#!/usr/bin/env bash' "env >> '${dir}/env'" "'${ type -P phraze; }' \"\$@\" | tee -a '${dir}/made'" \
        > "${dir}/bin/phraze" && chmod +x "${dir}/bin/phraze" || fail
    local output; passphraseOnTerminal output '\r' \
        "env $1 PATH='${dir}/bin:${PATH}' bash '${ type -P valt; }' passphrase -w 3 -s +" # Enter: the first answer
    assertContains 'exit=0' "${output}"
    assertContains 'what you recorded is the only copy' "${output}"
    local enter=$'\e[?1049h' leave=$'\e[?1049l'
    assertContains "${enter}" "${output}"
    assertContains "${leave}" "${output}"
    local before="${output%%"${enter}"*}" after="${output##*"${leave}"}" during="${output#*"${enter}"}"
    local phrase shown=0
    while read -r phrase; do
        [[ ${during} == *"${phrase}"* ]] && (( shown++ ))
        [[ ${before}${after} != *"${phrase}"* ]] || fail "a passphrase was left on the terminal"
        ! grep -qF -- "${phrase}" "${dir}/env" || fail "a program was given a generated passphrase, with $1"
    done < "${dir}/made"
    (( shown > 1 )) || fail "the passphrases were not shown: ${output}"
}

testPassphraseListCancelled() {
    hasExpect || return 0
    local output; passphraseOnTerminal output '\x1b' 'valt passphrase -s +'
    assertContains 'exit=0' "${output}"
    [[ ${output} != *'only copy'* ]] || fail "a cancel must not say one was recorded: ${output}"
    [[ ${output##*$'\e[?1049l'} != *[a-z]+[a-z]* ]] || fail "a passphrase was left on the terminal: ${output}"
}

# On a terminal without an alternate screen (e.g. GNU screen, by default), what was shown must be erased

testClearedWithoutAlternateScreen() {
    hasExpect || return 0
    local output command
    for command in passphrase password; do
        passphraseOnTerminal output '\r' "valt ${command}"
        assertContains $'\e[999;999H\e[1J\e[H\e[?1049l' "${output}" "${command} must erase the screen, not only leave it"
        passphraseOnTerminal output '\x03' "valt ${command}"
        assertContains $'\e[999;999H\e[1J\e[H\e[?1049l' "${output}" "${command} must erase the screen on ctrl-c"
        assertContains 'exit=1' "${output}"
    done
}

# What does not fit would scroll into the scrollback of such a terminal

testSmallWindowRefused() {
    hasExpect || return 0
    local output command
    for command in 'passphrase -s +' password 'password --length 3000'; do
        local rows=10
        [[ ${command} == *3000 ]] && rows=30
        passphraseOnTerminal output '\r' "valt ${command}" ${rows}
        assertContains 'exit=1' "${output}" "${command}"
        assertContains 'this window is too small' "${output}" "${command}"
        [[ ${output} != *$'\e[?1049h'* ]] || fail "${command} must show nothing: ${output}"
    done
}

testDifferentPassword() {
    hasExpect || return 0
    local output; passphraseOnTerminal output '\x1b[B\r \r' 'valt password --length 40'
    assertContains 'exit=0' "${output}"
    assertEqual 2 "${ grep -c 'randomly generated password' <<< "${output}"; }" "a different one must be shown"
    assertEqual 2 "${ stripAnsi "${output}" | tr -d '\r' | grep -E '^  [^[:space:]]{40}$' | sort -u | wc -l | tr -d ' '; }"
}

# The list of passphrases for a new key must not be left on the terminal, nor go to a file, either

testNewKeyListNeedsWholeTerminal() {
    hasExpect || return 0
    local dir; dir="${ makeTempDir; }"
    printf '%s\n' '#!/usr/bin/env bash' 'main() { readNewKeyPassphraseFirst 1; }' "source rayvn.up 'valt/keys'" main \
        > "${dir}/new-key.sh" || fail
    local output redirect
    for redirect in "2> '${dir}/out'" "> '${dir}/out'"; do
        passphraseOnTerminal output '\r \x1b' "bash '${dir}/new-key.sh' ${redirect}"
        assertContains 'exit=1' "${output}"
        assertContains 'cannot show passphrases while' "${output}${ cat "${dir}/out"; }"
        [[ "${output}${ cat "${dir}/out"; }" != *'randomly generated'* ]] || fail "with ${redirect}, the list was shown"
    done
}

# ---- typed passphrases ----

# Simulates typing the given text at a passphrase prompt.

typePassphrase() {
    declare -g typedText="$1"
    secureRequest() { local -n _typedRef=$2; _typedRef="${typedText}"; }
    cursorUpToColumn() { :; }
}

testTypedStrongPassphraseAccepted() {
    local phrase='ribbon corridor gravel unbuckle mosaic salvage'
    addToFakeApi "${phrase}" 0
    typePassphrase "${phrase}"
    local entered; readPassword "Enter passphrase" entered file > /dev/null 2>&1
    assertEqual 0 $? "a strong typed passphrase must be accepted"
    assertEqual "${phrase}" "${entered}"

    # The strength report goes to the terminal, never stdout, which a caller may redirect (e.g. to a key file)
    local stdout; stdout="${ readPassword "Enter passphrase" entered file 2> /dev/null; }"
    assertEqual '' "${stdout}" "readPassword must not write to stdout"
    local confirmed; readConfirmedPassword "Enter passphrase" confirmed file > /dev/null 2>&1
    assertEqual 0 $? "a strong typed and confirmed passphrase must be accepted"
    assertEqual "${phrase}" "${confirmed}"
}

testTypedWeakPassphraseRejected() {
    addToFakeApi 'password123' 3
    typePassphrase 'password123'
    local stdout; stdout="${ readPassword "Enter passphrase" entered file 2> /dev/null; }"
    assertEqual '' "${stdout}" "readPassword must not write its report to stdout"
    local entered; readPassword "Enter passphrase" entered file > /dev/null 2>&1
    assertEqual 1 $? "a weak typed passphrase must be rejected"
    assertEqual '' "${entered}"
}

# Key creation with a typed (and so strength checked) passphrase must write a valid key, which then verifies.

testTypedKeyPassphraseMakesValidKey() {
    local phrase='ribbon corridor gravel unbuckle mosaic salvage'
    addToFakeApi "${phrase}" 0
    typePassphrase "${phrase}"
    cursorUpOneAndEraseLine() { :; }
    local dir; dir="${ makeTempDir; }"
    local pub key
    ( unset rayvnTest_ValtKeyPassphrase; skipKeyPassphraseAdvice=1; newValtKeys typed "${dir}" pub key ) > /dev/null 2>&1 \
        || fail "key creation with a typed passphrase failed"
    local firstLine; read -r firstLine < "${dir}/typed.key"
    [[ ${firstLine} == 'age-encryption.org/v1' || ${firstLine} == '-----BEGIN AGE ENCRYPTED FILE-----' ]] \
        || fail "the key file must start with the age header, not: ${firstLine}"
    ( unset rayvnTest_ValtKeyPassphrase; verifyValtKeys "${dir}/typed.pub" "${dir}/typed.key" ) > /dev/null 2>&1 \
        || fail "a key created with a typed passphrase must verify"
}

# ---- password ----

testPasswordOptions() {
    local -a lines
    mapfile -t lines < <(valt password 2> /dev/null)
    assertEqual 1 "${#lines[@]}" "one password must be written when output is not a terminal"
    assertEqual 20 "${#lines[0]}" "the default length"
    mapfile -t lines < <(valt password --length 12 2> /dev/null)
    assertEqual 12 "${#lines[0]}" "--length must set the length"
    local output arg
    for arg in '-_.' '--' '*'; do
        output="${ valt password -s "${arg}" 2>&1; }" || fail "${output}"
        [[ ${#output} == 20 && -z ${output//[a-zA-Z0-9"${arg}"]/} && ${output} == *["${arg}"]* ]] || \
            fail "--symbols '${arg}' must be used: ${output}"
    done
    output="${ valt password --symbols '' 2>&1; }" || fail "${output}"
    [[ ${output} =~ ^[a-zA-Z0-9]{20}$ ]] || fail "'' must be none: ${output}"
}

testPasswordHasNoCount() {
    local output; output="${ valt password --count 2 2>&1 < /dev/null; }"
    assertEqual 1 $? "a usage error must exit 1"
    assertContains "unknown option: --count" "${output}"
}

# On a terminal, the password must be shown only on the alternate screen

testPasswordIsCleared() {
    hasExpect || return 0
    local output; passphraseOnTerminal output '\r' 'valt password --length 40' # Enter: the first answer
    assertContains 'exit=0' "${output}"
    assertContains 'what you recorded is the only copy' "${output}"
    local leave=$'\e[?1049l'
    local during="${output#*$'\e[?1049h'}"
    [[ ${during} != "${output}" && ${during} == *"${leave}"* ]] || fail "the alternate screen was not used: ${output}"
    during="${ stripAnsi "${during%%"${leave}"*}"; }"
    local password; password="${ grep -oE '^  [^[:space:]]{40}' <<< "${during}"; }"
    password="${password#  }"
    assertEqual 40 "${#password}" "the password was not shown: ${output}"
    local rest="${output%%$'\e[?1049h'*}${output##*"${leave}"}"
    [[ ${rest} != *"${password}"* ]] || fail "the password was left on the terminal"

    passphraseOnTerminal output '\r' 'valt password 2> /dev/null'
    assertContains 'exit=1' "${output}" "a password that could not be cleared must not be shown"
    [[ ${output} != *$'\e[?1049h'* ]] || fail "${output}"
}

# ---- pass-check ----

testPassCheckWeak() {
    addToFakeApi 'password123' 3
    local output; output="${ echo 'password123' | valt pass-check 2>&1; }"
    assertEqual 1 $? "a weak, breached secret must fail the check"
    assertContains "Do NOT use" "${output}"
    assertContains "present in 3 breaches" "${output}"
}

testPassCheckStrongForFile() {
    local phrase; phrase="${ valt passphrase -w 6 2> /dev/null; }"
    addToFakeApi "${phrase}" 0
    local output; output="${ echo "${phrase}" | valt pass-check -u file 2>&1; }"
    assertEqual 0 $? "a strong, unbreached passphrase must pass the check: ${output}"
    assertContains "no known breaches" "${output}"
    assertContains "file attacker" "${output}"
}

testPassCheckDefaultsToAccount() {
    local password; password="${ valt password 2> /dev/null; }"
    addToFakeApi "${password}" 0
    local output; output="${ echo "${password}" | valt pass-check 2>&1; }"
    assertEqual 0 $? "a random password must pass the check: ${output}"
    assertContains "account attacker" "${output}"
}

testPassCheckUnchecked() {
    local phrase; phrase="${ valt passphrase -w 6 2> /dev/null; }"
    local output; output="${ echo "${phrase}" | rayvnTest_PwnedApiUrl="file://${fakeApiDir}/missing" valt pass-check -u file 2>&1; }"
    assertEqual 2 $? "a strong secret that cannot be checked for breaches must exit 2: ${output}"
    assertContains "but unable to check for breaches" "${output}"
}

# ---- pass-check --breach-only ----

testBreachOnlyFound() {
    addToFakeApi 'found-secret' 1234
    local output; output="${ echo 'found-secret' | valt pass-check -b 2>&1; }"
    assertEqual 1 $? "a breached secret must exit 1"
    assertContains "Found in 1,234 breaches" "${output}"
}

testBreachOnlyFoundOnce() {
    addToFakeApi 'found-once-secret' 1
    local output; output="${ echo 'found-once-secret' | valt pass-check -b 2>&1; }"
    assertContains "Found in 1 breach." "${output}"
}

testBreachOnlyNotFound() {
    addToFakeApi 'clean-secret' 0
    local output; output="${ echo 'clean-secret' | valt pass-check -b 2>&1; }"
    assertEqual 0 $? "an unbreached secret must exit 0: ${output}"
    assertContains "Not found in any known breach" "${output}"
}

testBreachOnlyApiError() {
    local output; output="${ echo 'secret-not-in-fake-api' | valt pass-check -b 2>&1; }"
    assertContains "Unable to check for breaches" "${output}"
}

testPassCheckNoInput() {
    local output; output="${ valt pass-check -b < /dev/null 2>&1; }"
    assertContains "no input" "${output}"
}

rayvnTest_ModifiableFunctions=1
# A reply that is not a list of hashes and counts, e.g. a proxy's error page, must not count as "not found"; nor may
# anything in it be run

testBreachOnlyUnexpectedReplies() {
    local secret='odd-reply-secret'
    local hash; hash="${ printf '%s' "${secret}" | sha1sum | cut -d' ' -f1 | tr '[:lower:]' '[:upper:]'; }"
    local rangeFile="${fakeApiDir}/range/${hash:0:5}" marker="${fakeApiDir}/ran"
    local other='0000000000000000000000000000000000A:7'
    local reply output
    for reply in '' $'\n' '<html><body>Too many requests</body></html>' "${other}"$'\r\n<html>' "${hash:5}:" \
                 "${hash:5}:x[\$(touch ${marker})]" "${hash:5}:99999999999999999999"; do
        printf '%s' "${reply}" > "${rangeFile}"
        output="${ echo "${secret}" | valt pass-check -b 2>&1; }"
        assertEqual 1 $? "must not pass with the reply '${reply}': ${output}"
        assertContains "Unable to check for breaches: unexpected reply from the server" "${output}"
    done
    assertFileDoesNotExist "${marker}"

    printf '%s' "${hash:5}:010" > "${rangeFile}" # no end of line, and not octal
    output="${ echo "${secret}" | valt pass-check -b 2>&1; }"
    assertContains "Found in 10 breaches" "${output}"
}

# Other users can see a program's arguments, so the part of the hash that is not sent must not be in any

testHashNotInArguments() {
    local dir; dir="${ makeTempDir; }"
    local secret='arguments-secret' hash name
    hash="${ printf '%s' "${secret}" | sha1sum | cut -d' ' -f1 | tr '[:lower:]' '[:upper:]'; }"
    mkdir -p "${dir}/api/range" "${dir}/bin" || fail
    printf '%s\n' '0000000000000000000000000000000000A:7' "${hash:5}:12" > "${dir}/api/range/${hash:0:5}" || fail
    for name in grep gawk cut tr sha1sum; do
        printf '%s\n' '#!/usr/bin/env bash' "printf '%s\\n' \"\$*\" >> '${dir}/args'" "exec '${ command -v ${name}; }' \"\$@\"" \
            > "${dir}/bin/${name}" && chmod +x "${dir}/bin/${name}" || fail
    done
    local output; output="${ echo "${secret}" | PATH="${dir}/bin:${PATH}" rayvnTest_PwnedApiUrl="file://${dir}/api" \
        valt pass-check -b 2>&1; }"
    assertContains "Found in 12 breaches" "${output}"
    assertFile "${dir}/args"
    ! grep -q "${hash:5}" "${dir}/args" || fail "the hash is in an argument"
}

# Nor may what is typed be in a program's environment, even if variables with the names that valt uses are in valt's

testSecretNotInEnvironment() {
    local dir; dir="${ makeTempDir; }"
    local secret='environment-secret' name hash
    hash="${ printf '%s' "${secret}" | sha1sum | cut -d' ' -f1 | tr '[:lower:]' '[:upper:]'; }"
    mkdir -p "${dir}/api/range" "${dir}/bin" || fail
    printf '%s\n' "${hash:5}:12" > "${dir}/api/range/${hash:0:5}" || fail
    for name in curl gawk tr sha1sum mrld jq; do
        printf '%s\n' '#!/usr/bin/env bash' "env >> '${dir}/env'" "exec '${ command -v ${name}; }' \"\$@\"" \
            > "${dir}/bin/${name}" && chmod +x "${dir}/bin/${name}" || fail
    done
    local -a names=(secret= password= password_= hash_= suffix_= result_=)
    echo "${secret}" | env "${names[@]}" PATH="${dir}/bin:${PATH}" rayvnTest_PwnedApiUrl="file://${dir}/api" \
        valt pass-check -b > /dev/null 2>&1
    echo "${secret}" | env "${names[@]}" PATH="${dir}/bin:${PATH}" rayvnTest_PwnedApiUrl="file://${dir}/api" \
        valt pass-check > /dev/null 2>&1
    assertInFile 'PATH=' "${dir}/env"
    ! grep -E "${secret}|${hash:5}" "${dir}/env" || fail "a program was given the secret in its environment"
}

# One generated passphrase must not be in the environment of the program that makes the next

testGeneratedPassphraseNotInEnvironment() {
    local dir; dir="${ makeTempDir; }"
    mkdir "${dir}/bin" || fail
    printf '%s\n' '#!/usr/bin/env bash' "env >> '${dir}/env'" "exec '${ type -P phraze; }' \"\$@\"" > "${dir}/bin/phraze" &&
        chmod +x "${dir}/bin/phraze" || fail
    printf '%s\n' '#!/usr/bin/env bash' \
        'main() { local +x phrase i; for i in 1 2; do generatePassphrase phrase; echo "${phrase}"; done; }' \
        "source rayvn.up 'valt/password'" 'main' > "${dir}/two.sh" || fail
    local output; output="${ phrase='' PATH="${dir}/bin:${PATH}" bash "${dir}/two.sh"; }" || fail
    ! grep -F "${ head -n 1 <<< "${output}"; }" "${dir}/env" || fail "a program was given a generated passphrase"

    # Nor when a script shows a list of them, twice

    # lint-skip-start (a script)
    cat > "${dir}/list.sh" << 'EOF'
#!/usr/bin/env bash
main() {
    local choices=("Yes") answer
    choosePassphrase choices answer
}
rayvnTest_ModifiableFunctions=1
source rayvn.up 'valt/password'
choose() { local -n _answerRef=$3; _answerRef=$(( ${asked:-0} ? 0 : 1 )); asked=1; }
main "$@"
EOF
    # lint-skip-end
    rm "${dir}/env"
    output="${ phrase='' line='' PATH="${dir}/bin:${PATH}" bash "${dir}/list.sh"; }" || fail
    local -a words; read -ra words <<< "${ grep -E '^  [a-z]' <<< "${output}" | tail -n 1; }"
    (( ${#words[@]} >= 5 )) || fail "no passphrases were shown: ${output}"
    local phrase
    while read -r phrase; do
        ! grep -qF -- "${phrase}" "${dir}/env" || fail "a program was given a passphrase from the list"
    done < <(grep -oE '^  [a-z-]+ [a-z-]+ [a-z-]+ [a-z-]+ [a-z-]+' <<< "${output}" | gsed 's/^  //')
}

# An HTTP error, whatever its body says, must not count as "not found"

testBreachOnlyHttpError() {
    local dir; dir="${ makeTempDir; }"
    # lint-skip-start (a script)
    cat > "${dir}/curl" << 'EOF'
#!/usr/bin/env bash
echo '0000000000000000000000000000000000A:7'
for arg in "$@"; do [[ ${arg} == --fail ]] && exit 22; done
exit 0
EOF
    # lint-skip-end
    chmod +x "${dir}/curl"
    local output; output="${ echo 'http-error-secret' | PATH="${dir}:${PATH}" bash -c \
        'source rayvn.up "valt/pwned"; read -r secret; hasNotBeenPwned secret code count; echo "status $? code ${code}"' 2>&1; }"
    assertContains "status 1 code 22" "${output}"
}

# Both use cases, as the help shows them, are not one of them

testPassCheckOneUseCase() {
    local output; output="${ valt pass-check --use-case 'account|file' 2>&1 < /dev/null; }"
    assertEqual 1 $? "a usage error must exit 1"
    assertContains "account|file must be one of: account|file" "${output}"
}

source rayvn.up 'rayvn/test' 'valt/password' 'valt/keys'
main "$@"

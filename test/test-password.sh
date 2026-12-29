#!/usr/bin/env bash

main() {
    testSecretsAreNotWrittenToDisk # these two before init replaces functions they use
    testStrengthCheckerProblemsFail
    init "$@"

    testReadPasswordDefaultsToNoStrengthCheck
    testReadPasswordChecksStrengthForUseCase
    testReadPasswordCallersUseCurrentSignature
    testReadConfirmedPasswordReturnsOnWeak
    testVisibleEntryCancelled
    testVisibleEntryTimesOut
    testPasswordTimeouts
    testVisibleConfirmCancelled
    testGeneratePassphrase
    testGeneratePassword
    testCallersVariableNames

    return 0
}

init() {
    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done

    # Simulate typed input and record strength checks, without a terminal or network access.

    declare -g typedPassword='typed-passphrase'
    declare -gi strengthChecks=0
    declare -g strengthUseCase=''
    declare -gi strengthResult=0
    secureRequest() { local -n _typedRef=$2; _typedRef="${typedPassword}"; }
    cursorUpToColumn() { :; }
    passwordStrength() {
        (( strengthChecks++ ))
        strengthUseCase="$2"
        local -n _reportRef=$5; _reportRef=('ok')
        return ${strengthResult}
    }
}

testReadPasswordDefaultsToNoStrengthCheck() {
    strengthChecks=0
    local password; readPassword "Enter passphrase" password > /dev/null
    assertEqual 0 $? "readPassword must succeed"
    assertEqual "${typedPassword}" "${password}"
    assertEqual 0 "${strengthChecks}" "strength must not be checked without a use case"
}

testReadPasswordChecksStrengthForUseCase() {
    strengthChecks=0
    local password; readPassword "Enter passphrase" password file > /dev/null
    assertEqual 0 $? "readPassword must succeed"
    assertEqual "${typedPassword}" "${password}"
    assertEqual 1 "${strengthChecks}" "strength must be checked once"
    assertEqual 'file' "${strengthUseCase}"
}

# A weak first entry must return 1 to the caller (which decides what to do), not exit.

testReadConfirmedPasswordReturnsOnWeak() {
    strengthResult=1
    local password result
    readConfirmedPassword "Enter passphrase" password file > /dev/null 2>&1; result=$?
    strengthResult=0
    assertEqual 1 "${result}" "a weak passphrase must return 1"
    assertEqual '' "${password}" "a weak passphrase must not be returned"
}

# The third argument was once the timeout; passing one there is treated as an unknown use case.

testReadPasswordCallersUseCurrentSignature() {
    local callers; callers="${ grep -rnE 'readPassword "[^"]*" [a-zA-Z_]+ [0-9$]' "${valtHome}/bin" "${valtHome}/lib"; }"
    assertEqual '' "${callers}" "readPassword callers must pass a use case (or nothing) as the third argument"
}

# ESC while entering a visible password must cancel it, not enter what was typed so far

testVisibleEntryCancelled() {
    local visibility typed entered
    for visibility in hide show; do
        for typed in $'abc\e' $'abc\n'; do
            local passwordVisibility="${visibility}" password='before'
            entered="${ makeTempFile; }"
            printf '%s' "${typed}" > "${entered}"
            eval "_readPasswordAtTerminal 'Enter password' password ${ttyFd}< '${entered}'" 2> /dev/null # what it shows is lost
            if [[ ${typed} == *$'\e' ]]; then
                assertEqual '' "${password}" "ESC must cancel (${visibility})"
            else
                assertEqual 'abc' "${password}" "enter must accept (${visibility})"
            fi
        done
    done
}

testVisibleEntryTimesOut() {
    local passwordVisibility='hide' password='before'
    eval "_readPasswordAtTerminal 'Enter password' password '' '' 1 ${ttyFd}< <(printf abc; sleep 3)" 2> /dev/null
    assertEqual '' "${password}" "a timeout must cancel"
}

# A passphrase may have to be fetched, so a prompt waits for 5 minutes, unless the prompts' timeout is set, or one is
# given. When it gives up, it says what to do

testPasswordTimeouts() {
    local password waited=''
    waitedFor() {
        ( secureRequest() { waited="$4"; return 124; }; eval "_readPasswordAtTerminal 'Enter' password '' '' '$1' ${ttyFd}>&1"; echo "status $?, waited ${waited}" )
    }
    local output; output="${ waitedFor ''; }"
    assertContains 'status 124, waited 300' "${output}"
    assertContains 'Nothing was typed for 5 minutes. Run the command again' "${ stripAnsi "${output}"; }"
    assertContains 'export RAYVN_PROMPT_TIMEOUT=900' "${ stripAnsi "${output}"; }"
    output="${ waitedFor 90; }"
    assertContains 'waited 90' "${output}"
    assertContains 'Nothing was typed for 90 seconds' "${ stripAnsi "${output}"; }"
    output="${ RAYVN_PROMPT_TIMEOUT=600 bash -c 'rayvnTest_ModifiableFunctions=1; source rayvn.up "valt/password"
        withTerminal() { "$@"; }; secureRequest() { echo "waited $4"; return 1; }
        readPassword Enter password' 2>&1; }"
    assertContains 'waited 600' "${output}"
    output="${ RAYVN_PROMPT_TIMEOUT=600 bash -c 'rayvnTest_ModifiableFunctions=1; source rayvn.up "valt/password"
        withTerminal() { "$@"; }; secureRequest() { echo "waited $4"; return 1; }
        readPassword Enter password "" "" 300' 2>&1; }"
    assertContains 'waited 600' "${output}" "the setting must win over a shorter time, such as setup's"

    # Giving up is not a weak password

    local status
    for status in 1 124 130; do # nothing entered, timed out, ESC
        output="${ ( secureRequest() { return ${status}; }; readConfirmedPassword 'Enter' password file || echo weak ) 2>&1; }"
        assertContains 'cancelled' "${output}"
        [[ ${output} != *weak* ]] || fail "status ${status} is not a weak password: ${output}"
    done
}

testVisibleConfirmCancelled() {
    local passwordVisibility='hide' password='' entered output
    entered="${ makeTempFile; }"
    printf 'abc\nab\e' > "${entered}"
    output="${ (
        withTerminal() { "$@"; } # so that the entries come from the file
        eval "readConfirmedPassword 'Enter password' password ${ttyFd}< '${entered}'"
    ) 2>&1; }" && fail "it must fail"
    assertContains "cancelled" "${output}"
    [[ ${output} != *"do not match"* ]] || fail "cancelling is not a mismatch: ${output}"
}

testGeneratePassphrase() {
    local phrase; generatePassphrase phrase 4 '-'
    local -a words; IFS='-' read -ra words <<< "${phrase}"
    assertEqual 4 "${#words[@]}" "passphrase must have the requested word count: ${phrase}"
}

testGeneratePassword() {
    local password other
    generatePassword password
    assertEqual 20 "${#password}" "the default length"
    generatePassword password 16
    assertEqual 16 "${#password}"
    generatePassword other 16
    [[ ${password} != "${other}" ]] || fail "two passwords must differ: ${password}"

    # One of each kind, even in the shortest, and no symbols but those given

    local i
    for (( i = 0; i < 20; i++ )); do
        generatePassword password 4
        [[ ${password} == *[a-z]* && ${password} == *[A-Z]* && ${password} == *[0-9]* && ${password} == *['!@#$%^&*']* ]] || \
            fail "one of each kind must be used: ${password}"
        generatePassword password 5 '-]\\*'
        [[ ${#password} == 5 && ${password} =~ ^[]a-zA-Z0-9*\\-]+$ && ${password} == *[^a-zA-Z0-9]* ]] || \
            fail "only the symbols given must be used, and one of them: ${password}"
        generatePassword password 3 ''
        [[ ${password} =~ ^[a-zA-Z0-9]{3}$ ]] || fail "no symbols must be used: ${password}"
    done

    local output bad
    output="${ ( generatePassword password 3; echo made ) 2>&1; }" && fail "too short for one of each kind"
    assertContains "at least 4 characters" "${output}"
    output="${ ( generatePassword password 2 ''; echo made ) 2>&1; }" && fail "too short for one of each kind"
    assertContains "at least 3 characters" "${output}"
    for bad in '!a' '7' '! ' $'!\n' $'\t' '§'; do
        output="${ ( generatePassword password 20 "${bad}"; echo made ) 2>&1; }" && fail "not symbols: '${bad}'"
        assertContains "not a symbol" "${output}" "'${bad}'"
    done
}

# A password must reach the caller's variable whatever its name is, even one that the functions could well use themselves.

testCallersVariableNames() {
    local _name
    for _name in password confirmed prompt list separator length chars index i result hash prefix suffix count; do
        _testCallersVariableName ${_name}
    done
}

_testCallersVariableName() {
    local _case="with a variable named $1"
    local $1=''; local -n _varRef=$1
    generatePassword $1 20; assertEqual 20 "${#_varRef}" "generatePassword ${_case}"
    generatePassphrase $1 3 -; [[ ${_varRef} == *-*-* ]] || fail "generatePassphrase ${_case}: '${_varRef}'"
    _varRef=''; readPassword 'Enter' $1 > /dev/null; assertEqual "${typedPassword}" "${_varRef}" "readPassword ${_case}"
    _varRef=''; readConfirmedPassword 'Enter' $1 > /dev/null
    assertEqual "${typedPassword}" "${_varRef}" "readConfirmedPassword ${_case}"
}

rayvnTest_ModifiableFunctions=1
# What holds a password must go to a pipe, not to the unnamed file in TMPDIR that bash gives ${ } on macOS

testSecretsAreNotWrittenToDisk() {
    local bin; bin="${ makeTempDir; }"
    # lint-skip-start (scripts)
    cat > "${bin}/watched" << 'EOF'
#!/usr/bin/env bash
name="${0##*/}"
links() { stat -L -c %h "$1" 2> /dev/null || stat -L -f %l "$1"; }
exec 9>&1 # within $( ), 1 is its pipe
[[ -f /dev/fd/9 && $(links /dev/fd/9) == 0 ]] && echo "${name}" >> "${0%/*}/in-files"
case "${name}" in
    phraze) echo "made up words" ;;
    mrld) cat > /dev/null; echo '{"level": 4, "description": "strong", "report": [{"time": "a day", "actor": "for", "detail": "x", "primary": true}]}' ;;
    curl) echo "0000000000000000000000000000000000A:1" ;; # nothing goes to the network
    tr) exec /usr/bin/tr "$@" ;;
esac
EOF
    # lint-skip-end
    local name; for name in phraze mrld curl tr; do cp "${bin}/watched" "${bin}/${name}" || fail; done
    chmod +x "${bin}"/* || fail
    (
        PATH="${bin}:${PATH}"
        generatePassphrase phrase
        assertEqual 'made up words' "${phrase}"
        passwordStrength phrase file '' score report || fail "must be strong"
        assertEqual 4 "${score}"
    ) || fail
    local found; found="${ grep -v curl "${bin}/in-files" 2> /dev/null; }" # curl is only given 5 characters of the hash
    assertEqual '' "${found}" "output captured in a file"
}

# A checker that breaks, or says something else, must not pass for one that says a password is strong

testStrengthCheckerProblemsFail() {
    local bin; bin="${ makeTempDir; }"
    local item='{"time": "a day", "actor": "for", "detail": "x", "primary": true}'
    local rest='"description": "strong", "report": ['"${item}"']'
    local good='{"level": 4, '"${rest}"'}'
    # lint-skip-start (scripts)
    printf '%s\n' '#!/usr/bin/env bash' 'cat > /dev/null; cat "${0%/*}/report"; exit "$(< "${0%/*}/status")"' > "${bin}/mrld"
    printf '%s\n' '#!/usr/bin/env bash' 'echo "0000000000000000000000000000000000A:1"' > "${bin}/curl"
    # lint-skip-end
    chmod +x "${bin}"/* || fail
    local PATH="${bin}:${PATH}"
    local phrase='made up words' score='' report=() out result

    _checkWith() { # status report
        echo "$1" > "${bin}/status"; echo "$2" > "${bin}/report"
        out="${ ( passwordStrength phrase file '' score report && echo accepted ) 2>&1; }"; result=$?
    }

    _checkWith 0 "${good}"; assertEqual 0 "${result}" "${out}"
    _checkWith 101 "${good}"; assertContains 'mrld failed' "${out}"
    (( result != 0 )) || fail "accepted though mrld failed"

    local bad; for bad in '' 'thread panicked' "${good}${good}" "[${good}]" '{}' 'null' "${good%\}}" \
        "{\"level\": 3.5, ${rest}}" "{\"level\": 5, ${rest}}" "{\"level\": 0, ${rest}}" "{\"level\": \"4\", ${rest}}" \
        "{\"level\": null, ${rest}}" "{${rest}}" "{\"level\": [4], ${rest}}" \
        '{"level": 4, "description": "strong", "report": []}' '{"level": 4, "description": "strong"}' \
        '{"level": 4, "report": ['"${item}"']}' "${good/true/false}"; do
        _checkWith 0 "${bad}"
        (( result != 0 )) || fail "accepted: ${bad}"
        assertContains 'not as expected' "${out}" "${bad}"
        [[ ${out} != *accepted* ]] || fail "accepted: ${bad}"
    done
}

source rayvn.up 'rayvn/test' 'valt/password'
main "$@"

#!/usr/bin/env bash

# Password/phrase generation.
# Use via: require 'valt/password'

# ◇ Generates a random password of letters, digits and symbols, with at least one lowercase letter, capital, digit and
#   symbol. Fails if it is too short for that.
#
# · ARGS
#
#   resultVarName (stringRef)  Name of the variable to receive the password.
#   [length] (int)             Password length (default: 20).
#   [symbols] (string)         The symbols that may be used, '' for none (default: '!@#$%^&*').

generatePassword() {
    local -n generatePasswordRef=$1
    generatePasswordRef="${| _generatePassword "${@:2}"; }"
}

# ◇ Generates a random passphrase using the Orchard Street Long word list (17,576 words) via phraze.
#
# · ARGS
#
#   resultVarName (stringRef)  Name of the variable to receive the passphrase.
#   [wordCount] (int)          Number of words in the passphrase (default: 5).
#   [separator] (string)       String placed between words, '' for none (default: ' ').

generatePassphrase() {
    local -n generatePassphraseRef=$1
    generatePassphraseRef="${| _generatePassphrase "${@:2}"; }"
}

# ◇ Shows random passphrases on the terminal for the user to choose one of and record, then asks whether they have. The
#   list is on the terminal's alternate screen, so that it never goes into the scrollback, and is gone once answered.
#   As many as fit are shown, up to 32, in columns. "Show me different ones" and "Cancel" are added to the choices.
#   Fails unless interactive, or if the window is too small: nothing else keeps the list out of the scrollback.
#
# · ARGS
#
#   choicesVar (arrayRef)    Name of the array var containing the answers that mean one was recorded.
#   resultVar (stringRef)    Name of the variable to receive the index of the answer given.
#   [afterwards] (string)    What happens once the list is cleared, to end "This list is then cleared," (default: '').
#   [reason] (string)        Text to show first, e.g. why one that was entered was rejected (default: '').
#   [wordCount] (int)        Number of words in each passphrase (default: 5).
#   [separator] (string)     String placed between words, '' for none (default: ' ').
#
# · RETURNS
#
#   0    the user recorded one
#   124  no answer in 5 minutes (time to record one)
#   130  cancelled

choosePassphrase() {
    local -n choosePassphraseChoicesRef=$1
    _choosePassphrase "${choosePassphraseChoicesRef[@]}" -- "${@:3}" || return
    local -n choosePassphraseRef=$2
    choosePassphraseRef=${REPLY}
}

# ◇ Shows a random password on the terminal for the user to record, then asks whether they have. Like the list shown by
#   choosePassphrase, it is on the terminal's alternate screen, so that it never goes into the scrollback, and is gone
#   once answered. Fails unless interactive, or if the window is too small.
#
# · ARGS
#
#   [length] (int)      Password length (default: 20).
#   [symbols] (string)  The symbols that may be used, '' for none (default: '!@#$%^&*').
#
# · RETURNS
#
#   0    the user recorded it
#   124  no answer in 5 minutes (time to record it)
#   130  cancelled

showNewPassword() {
    local choices=("Yes, I've recorded it" "Show me a different one" "Cancel") choiceIndex status
    local +x password
    while true; do
        generatePassword password "$@"
        _assertCanClear "a password" ${#password}
        enterAlternateScreen
        show nl "Here is a randomly generated password:" nl
        show accent literal "  ${password}"
        show nl "Record it before going on, e.g. in your password manager. It is then cleared." nl
        choiceIndex=2
        choose "Have you recorded it?" choices choiceIndex false 0 0 0 300; status=$?
        leaveAlternateScreen
        password=''
        (( status == 0 )) || return ${status}
        case ${choiceIndex} in
            0) return 0 ;;
            1) ;;
            *) return 130 ;;
        esac
    done
}

# ◇ Interactively prompts for a password twice and stores the confirmed result in resultVarRef.
#   Fails if the first entry is empty or the two entries do not match. Returns 1 if the strength test (when requested)
#   finds the first entry unsafe, after showing why.
#
# · ARGS
#
#   prompt (string)                                                         Label displayed before the first entry; 'Confirm' is shown, aligned, before the second.
#   resultVarRef (stringRef)                                                Name of the variable to receive the confirmed password.
#   [testUseCase] ('account'|'file')                                        Test the first entry's strength and breach status if provided (default: '').
#   [testThreatLevel] ('casual'|'motivated'|'professional'|'nation-state')  How much guessing power to judge strength against (default: 'professional').
#   [timeout] (int)                                                         Seconds to wait for each entry (default: as readPassword).

readConfirmedPassword() {
    local -n readConfirmedPasswordRef=$2
    readConfirmedPasswordRef="${| _readConfirmedPassword "$1" "${@:3}"; }"
}

# ◇ Interactively prompts for a password, storing the result in resultVarRef.
#
# · ARGS
#
#   prompt (string)             Label displayed before the input field.
#   resultVarRef (stringRef)    Name of the variable to receive the entered password.
#   [strengthUseCase] (string)  If provided, estimates password strength and breach status; either 'account'
#                               (online/offline attacks against a service whose password hashing you don't
#                               control) or 'file' (offline attacks against an Age-encrypted file or private
#                               key, at Age's default scrypt work factor).
#   [threatLevel] (string)      Guessing power to judge the strength verdict against: 'casual', 'motivated',
#                               'professional', or 'nation-state' (default: 'professional').
#   [timeout] (int)             Seconds to wait for a key press (default: the rayvn promptTimeout setting, if set, else
#                               300: a passphrase may have to be fetched, e.g. from a password manager). The setting is
#                               also used if it is longer than the timeout given.
#
# · ENV VARS
#
#   passwordVisibility        Controls input display: 'none' hides input, 'hide' masks it, 'show' reveals it (default: 'none'). [R/W]
#   skipReadPasswordStrength  When set and non-zero, disables strength checking.
#
# · RETURNS
#
#   0  password accepted (with a warning shown if known breaches could not be checked)
#   1  password is unsafe: too weak, or found in a known breach
#   124, 130  when input is hidden: nothing was entered in time, or cancelled (ESC, or nothing entered)

readPassword() {
    withTerminal _readPasswordAtTerminal "$@" # even when output is redirected, e.g. 'valt decrypt FILE -o - > out'
}

# ◇ Evaluates password strength and breach status, populating a formatted report array: element 0 is a summary, and
#   later elements give more detail.
#
# · ARGS
#
#   passVar (stringRef)        Name of the variable holding the password to check.
#   useCase (string)           'account' (online/offline attacks against a service whose password hashing you don't
#                              control) or 'file' (offline attacks against an Age-encrypted file or private key, at
#                              Age's default scrypt work factor).
#   threatLevel (string)       Guessing power to judge the strength verdict against: 'casual', 'motivated',
#                              'professional', or 'nation-state' (default: 'professional').
#   scoreRef (intRef)          Name of the variable to receive the 1-4 strength score.
#   resultArrayRef (arrayRef)  Name of the array variable to populate with the formatted strength report.
#
# · RETURNS
#
#   0  Password appears safe to use.
#   1  Password is unsafe: present in a known breach, or strength score is below 3.
#   2  Password is strong enough but breach status could not be checked (e.g. offline).
#
# · NOTES
#
#   Fails if the strength could not be checked, i.e. mrld failed or its report is not as expected.

passwordStrength() {
    local -n passwordRef_="$1"
    local +x password_="${passwordRef_}"
    local useCase_="$2"
    local threatLevel_="${3:-professional}"
    local -n scoreRef_="$4"
    local -n reportRef_="$5"
    local breached_ apiError_=0 breachCount_=0 breachInfo_ breachSummary_ sourcesInfo_
    local score_ scoreDesc_ strengthSummary_ crackSummary_ crackTimes_ primaryCount_ summary_ info_
    local time_ actor_ detail_ primary_ json_
    local status_=0
    local context_="against ${threatLevel_} ${useCase_} attacker"

    [[ ${useCase_} == account || ${useCase_} == file ]] || \
        fail "unknown use case: '${useCase_}' (expected 'account' or 'file')"
    [[ ${threatLevel_} == casual || ${threatLevel_} == motivated || ${threatLevel_} == professional || ${threatLevel_} == nation-state ]] || \
        fail "unknown threat level: '${threatLevel_}' (expected 'casual', 'motivated', 'professional', or 'nation-state')"

    # Check pwned database and summarize

    hasNotBeenPwned password_ apiError_ breachCount_; breached_=$?
    if (( breached_ == 0 )); then
        breachSummary_="${ show success "no known breaches"; }"
    elif (( breached_ == 1 )); then
        local apiErrorMessage_; apiErrorMessage_=${ _curlErrorMessage "${apiError_}"; }
        breachSummary_="${ show warning "unable to check for breaches:" italic literal "${apiErrorMessage_}" ; }"
    elif (( breached_ == 2 )); then
        local breachCountText_; breachCountText_="${ printf "%'d" "${breachCount_}"; }"
        breachSummary_="${ show error "present in ${breachCountText_} ${ plural -n "${breachCount_}" breach breaches; }"; }"
    fi
    breachInfo_="${ show "See" url "https://haveibeenpwned.com/Passwords" "for more on password breaches."; }"
    sourcesInfo_="${ show "See" url "https://github.com/phoggy/mrld#methodology-and-sources" "for how these estimates are calculated."; }"

    # Check strength and summarize — mrld itself now owns crack-time scenario selection,
    # attacker-type labeling, and collapsing for the given use case (see its --use-case flag
    # and --verbose "report" field), so there's nothing left to do here but ask it and render
    # what it returns.

    captureSecret json_ _strengthReportJson "${password_}" "${useCase_}" "${threatLevel_}" || \
        fail "could not check the strength: mrld failed"
    _isStrengthReport "${json_}" || fail "could not check the strength: mrld's report is not as expected"
    score_="${ printf '%s' "${json_}" | jq -r '.level'; }"
    scoreDesc_="${ printf '%s' "${json_}" | jq -r '.description'; }"

    local weak_=0
    if (( score_ < 3 )); then
        weak_=1
        strengthSummary_="${ show error "${scoreDesc_}" "(" glue error "${score_}/4" glue ")" error "${context_}"; }"
    else
        strengthSummary_="${ show success "${scoreDesc_}" "(" glue success "${score_}/4" glue ")" success "${context_}"; }"
    fi

    # Create final summary

    if (( breached_ == 2 )); then
        summary_="⛔ ${ show bold error "Do NOT use:" "${breachSummary_}, ${strengthSummary_}"; }"
        status_=1
    elif (( weak_ )); then
        summary_="⚠️ ${ show bold warning "Not safe to use:" "${strengthSummary_}, ${breachSummary_}"; }"
        status_=1
    elif (( breached_ == 1 )); then
        summary_="⚠️ ${strengthSummary_}, but ${breachSummary_}"
        status_=2
    else
        summary_="✅ ${strengthSummary_}, ${breachSummary_}"
    fi

    # Build crack times

    primaryCount_=0
    crackTimes_=()
    crackSummary_="Strength score based on the underlined crack time scenario"
    while IFS=$'\t' read -r time_ actor_ detail_ primary_; do
        if [[ ${primary_} == true ]]; then
            (( primaryCount_++ )); (( primaryCount_ == 2 )) && crackSummary_+="s"
            info_="${ show bold underline "${time_}" "to crack ${actor_} (" glue italic "${detail_}" glue ")"; }"
        else
            info_="${ show bold "${time_}" "to crack ${actor_} (" glue italic "${detail_}" glue ")"; }"
        fi
        crackTimes_+=("- ${info_}")
    done < <(printf '%s' "${json_}" | jq -r '.report[] | [.time, .actor, .detail, .primary] | @tsv')

    # Finalize results

    reportRef_=("${summary_}" "" "${crackSummary_}:" "" "${crackTimes_[@]}" "" "${breachInfo_}" "${sourcesInfo_}")
    scoreRef_=${score_}
    return ${status_}
}


PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'valt/password' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_valt_password() {
    require 'rayvn/prompt' 'valt/pwned'

    declare -gr _passwordSymbols='!@#$%^&*'
}

# Sets REPLY to a random password. One that lacks a kind of character is dropped and another made, rather than changed, so
# that each of those allowed is as likely as any other. Args: [length] [symbols]

_generatePassword() {
    local -i length="${1:-20}"
    local symbols="${2-${_passwordSymbols}}"
    local chars='abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'
    local -i i index code kinds=3
    local char
    for (( i = 0; i < ${#symbols}; i++ )); do
        char="${symbols:i:1}"
        printf -v code '%d' "'${char}"
        [[ ${char} != [[:alnum:]] ]] && (( code > 32 && code < 127 )) || \
            fail "not a symbol that can be used in a password:" bold literal "'${char}'"
        [[ ${chars} == *"${char}"* ]] || chars+="${char}" # one given twice must not be more likely
    done
    [[ -n ${symbols} ]] && kinds=4
    (( length >= kinds )) || fail "a password must have at least ${kinds} characters, to have one of each kind"

    while true; do
        REPLY=''
        for (( i = 0; i < length; i++ )); do
            randomInteger index $(( ${#chars} - 1 ))
            REPLY+="${chars:index:1}"
        done
        [[ ${REPLY} == *[[:lower:]]* && ${REPLY} == *[[:upper:]]* && ${REPLY} == *[[:digit:]]* ]] || continue
        [[ -z ${symbols} || ${REPLY} == *[^[:alnum:]]* ]] && return 0
    done
}

# Sets REPLY to a random passphrase. Args: [wordCount] [separator]

_generatePassphrase() {
    local -i wordCount="${1:-5}"
    local separator="${2- }"
    local list='l' # Use Orchard Street Long List (17,576 words)
    captureSecret REPLY phraze --list "${list}" --sep="${separator}" --words "${wordCount}"
}

# Fails if a generated secret could not be cleared from the terminal once shown: if output, or error output, is redirected,
# there is no alternate screen, and it may even go to a file; and on a terminal without one (e.g. GNU screen, by default),
# what scrolls off the top of a small window stays in the scrollback. Args: what length

_assertCanClear() {
    (( rayvnTest_NonInteractive )) && return 0
    (( isInteractive )) || fail "cannot show $1 while output or error output is redirected"
    local rows cols
    terminalSize rows cols
    local needed=$(( 10 + ($2 + 1 + cols) / cols + 2 * ((104 + cols) / cols) )) # the secret, and the text, as wrapped
    (( rows >= needed )) || fail "this window is too small to show $1: make it at least ${needed} rows high, then run this again"
}

# Shows passphrases to choose from, setting REPLY to the index of the answer. Args: answer... -- [afterwards] [reason]
# [wordCount] [separator]

_choosePassphrase() {
    local -a choices=() phrases=()
    while [[ $1 != -- ]]; do choices+=("$1"); shift; done
    shift
    local afterwards="${1:-}" reason="${2:-}" wordCount="${3:-5}" separator="${4- }"
    local -i different=${#choices[@]} choiceIndex
    choices+=("Show me different ones" "Cancel")
    local +x phrase line i status rows=50 cols=100 width perRow rowsEach count
    while true; do
        phrases=() width=0
        for (( i = 0; i < 32; i++ )); do
            generatePassphrase phrase "${wordCount}" "${separator}"
            [[ -n ${phrase} ]] || fail "failed to generate a passphrase"
            phrases+=("${phrase}")
            (( ${#phrase} > width )) && width=${#phrase}
        done
        _assertCanClear passphrases ${width}
        (( isInteractive )) && terminalSize rows cols
        perRow=$(( (cols - 2) / (width + 4) ))
        (( perRow < 1 )) && perRow=1
        rowsEach=$(( perRow > 1 ? 1 : (width + 1 + cols) / cols )) # more than one if they are too long for a line
        count=$(( perRow * (rows - 16) / rowsEach )) # below it, the question and its choices
        (( count > 32 )) && count=32
        (( count < perRow )) && count=${perRow}

        enterAlternateScreen
        [[ -n ${reason} ]] && show nl "${reason}"
        show nl "Here are some randomly generated passphrases. Choose one you find memorable, and use it exactly as" \
                "shown:" nl
        line=''
        for (( i = 0; i < count; i++ )); do
            line+="  ${phrases[i]}"
            if (( (i + 1) % perRow != 0 && i < count - 1 )); then
                printf -v phrase '%*s' $(( width + 2 - ${#phrases[i]} )) '' # not ${ }, which bash may keep on disk
                line+="${phrase}"
            else
                show accent literal "${line}"
                line=''
            fi
        done
        if [[ -n ${afterwards} ]]; then
            show nl "Record it before going on: in your password manager, or on paper for now. This list is then cleared," \
                    nl "${afterwards}"
        else
            show nl "Record it before going on: in your password manager, or on paper for now. This list is then cleared."
        fi
        echo
        choiceIndex=$(( different + 1 ))
        choose "Have you chosen one and recorded it?" choices choiceIndex false 0 0 0 300; status=$?
        leaveAlternateScreen
        phrases=() phrase='' line=''
        (( status == 0 )) || return ${status}
        (( choiceIndex > different )) && return 130
        (( choiceIndex < different )) && { REPLY=${choiceIndex}; return 0; }
        reason=''
    done
}

# Sets REPLY to a password entered twice. Args: prompt [testUseCase] [testThreatLevel] [timeout]

_readConfirmedPassword() {
    local prompt="$1" useCase="${2:-}" threatLevel="${3:-}" timeout="${4:-}"
    local +x password confirmed
    local confirmPrompt; confirmPrompt="${ padString "Confirm" ${#prompt} before; }"
    readPassword "${prompt}" password "${useCase}" "${threatLevel}" "${timeout}"
    case $? in
        0) ;;
        1) return 1 ;;
        *) fail "cancelled" ;; # timed out, ESC, or nothing entered
    esac
    [[ ${password} == '' ]] && fail "cancelled"
    readPassword "${confirmPrompt}" confirmed '' '' "${timeout}" || fail
    [[ -n ${confirmed} ]] || fail "cancelled"
    [[ ${password} == "${confirmed}" ]] || fail "entries do not match"
    REPLY="${password}"
}

# Outputs mrld's report on a password, as JSON. Args: password useCase threatLevel

_strengthReportJson() {
    printf '%s\n' "$1" | mrld --verbose --use-case "$2" --threat-level "$3"
}

# Whether mrld's report has all that passwordStrength reads, so that nothing else can pass for a rating. Args: json

_isStrengthReport() {
    printf '%s' "$1" | jq --slurp --exit-status '
        length == 1 and (.[0] |
            ([.level] | inside([1, 2, 3, 4])) and
            (.description | type == "string" and . != "") and
            (.report | type == "array" and length > 0 and
                all(.[]; ([.time, .actor, .detail] | all(type == "string")) and (.primary | type == "boolean"))) and
            any(.report[]; .primary))' > /dev/null 2>&1
}

# Says, on the terminal, that a password prompt gave up waiting, and what to do. Args: seconds

_showPasswordTimeout() {
    local time; time="${ plural $1 second; }"
    (( $1 >= 120 && $1 % 60 == 0 )) && time="$(( $1 / 60 )) minutes"
    show "Nothing was typed for ${time}. Run the command again when you have it to hand; to be given longer, first run" nl \
         "   " bold blue "export RAYVN_PROMPT_TIMEOUT=900" "(the seconds to wait)." >&${ttyFd}
}

# As readPassword, with the terminal functions, and ttyFd, using the terminal.

_readPasswordAtTerminal() {
    local +x result_ count_=0 mask_ key_

    local prompt_; prompt_="${ show bold "$1: "; }"
    local -n resultRef_="$2"
    local testUseCase_="${3:-}"
    local testThreatLevel_="${4:-}"
    local timeout_="${5:-}" timedOut_=0
    if [[ ${ configValueSource -p rayvn promptTimeout; } == default ]]; then
        timeout_=${timeout_:-300}
    elif [[ -z ${timeout_} ]] || (( timeout_ < _defaultPromptTimeout )); then
        timeout_=${_defaultPromptTimeout}
    fi
    local -i cancelled_=0
    local -i visible_=1
    local -i show_=1
    local resultCode_=0
    resultRef_=''
    (( skipReadPasswordStrength )) && testUseCase_=''
    [[ -v passwordVisibility ]] || declare -gx passwordVisibility='none'

    case ${passwordVisibility} in
        none) visible_=0; show_=0; prompt_="$1" ;;
        hide) show_=0 ;;
        show) show_=1 ;;
        *) fail "unknown visibility mode: ${passwordVisibility}"
    esac

    if (( ! visible_ )); then
        secureRequest "${prompt_}" result_ true "${timeout_}" || {
            resultCode_=$?
            (( resultCode_ == 124 )) && _showPasswordTimeout ${timeout_}
            (( resultCode_ == 1 )) && resultCode_=130 # nothing entered: cancelled, not unsafe
            return ${resultCode_}
        }
        [[ -z ${testUseCase_} ]] && cursorUpToColumn 1 $(( _promptCol + ${#_promptPlainHint} + 3 ))  # back to the prompt line
    else
        _readPassword
        (( cancelled_ )) && result_='' # not what was typed so far
        [[ -n ${testUseCase_} ]] && echo >&${ttyFd} # end the prompt line, so the report starts below it
    fi
    [[ ${result_} == '' ]] && cancelled_=1

    # Check result if requested and not canceled

    if (( ! cancelled_ )) && [[ -n ${testUseCase_} ]]; then
        local -a strengthReport_=()
        local strengthScore_
        passwordStrength result_ "${testUseCase_}" "${testThreatLevel_}" strengthScore_ strengthReport_; resultCode_=$?
        # Show the summary after the prompt on its line if it fits, otherwise on the next line, indented. Write to the
        # terminal like the prompt itself, never stdout: callers may redirect stdout (e.g. to a key file)

        _showStrengthSummary "${strengthReport_[0]}"
        if (( resultCode_ == 1 )); then
            local line_
            for line_ in "${strengthReport_[@]:1}"; do
                echo "${line_:+    }${line_}" >&${ttyFd}
            done
        fi
        (( resultCode_ == 2 )) && resultCode_=0 # strong enough; the summary warns that breaches were not checked
    else
        echo >&${ttyFd} # complete the line
        (( timedOut_ )) && _showPasswordTimeout ${timeout_}
    fi

    # Return the result if not canceled and either unchecked or safe to use

    (( resultCode_ == 0 )) && resultRef_="${result_}"
    return ${resultCode_}
}

# Show a strength summary on the line of the hidden prompt just entered, after its '[hidden]' hint, if it fits;
# otherwise on the next line, indented. Uses readPassword's visible_ and the position rayvn/prompt recorded for the
# hint (_promptCol, _promptPlainHint); on success the prompt leaves the cursor at the start of the next line.

_showStrengthSummary() {
    local summary="$1"
    if (( ! visible_ )) && [[ -n ${_promptCol:-} ]]; then
        local rows=0 cols=0
        terminalSize rows cols 2> /dev/null || cols=0
        local visibleSummary; visibleSummary="${ stripAnsi "${summary}"; }"
        local summaryCol=$(( _promptCol + ${#_promptPlainHint} + 3 )) # after the hint and one space
        debug "strength summary: promptCol=${_promptCol} hint=${_promptPlainHint} summaryCol=${summaryCol} cols=${cols} length=${#visibleSummary}"
        if (( cols > 0 && summaryCol + 3 + ${#visibleSummary} <= cols )); then
            cursorUpToColumn 1 ${summaryCol}
            echo "⮕  ${summary}" >&${ttyFd}
            return 0
        fi
    fi
    echo "    ⮕  ${summary}" >&${ttyFd}
}

_readPassword() {
    echo -n "${prompt_}" >&${ttyFd}
    while :; do
        (( visible_ )) && echo -n "${mask_}" >&${ttyFd}
        IFS= read -s -n 1 -t ${timeout_} key_ <&${ttyFd}

        if (( $? >= 128  )); then                # timeout
            cancelled_=1 timedOut_=1
            break
        elif [[ ${key_} =~ [[:print:]] ]]; then  # valid character
            count_=$(( count_+1 ))
            (( show_ )) && mask_=${key_} || mask_='*'
            result_+=${key_}
        elif [[ ${key_} == $'\177' ]]; then      # backspace
            if (( ${count_} > 0 )); then
                count_=$(( count_-1 ))
                mask_=$'\b \b'
                result_="${result_%?}"
            else
                mask_=''
            fi
        elif [[ ${key_} == $'\e' ]] ; then       # ESC
            cancelled_=1
            break
        elif [[ ${key_} == '' ]] ; then          # enter
            break
        fi
    done

    # Mask password if we did not do so above

    if (( show_ )); then
        repeat $'\b' ${count_} >&${ttyFd}
        repeat '*' ${count_}  >&${ttyFd}
    fi
}

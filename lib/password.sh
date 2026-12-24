#!/usr/bin/env bash

# Password/phrase generation.
# Use via: require 'valt/password'

# ◇ Generates a random password of random length within a given range.
#
# · ARGS
#
#   resultVarName (stringRef)  Name of the variable to receive the password.
#   [minLength] (int)          Minimum password length (default: 24).
#   [maxLength] (int)          Maximum password length (default: 32).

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
#   [timeout] (int)             Seconds to wait for input (default: the prompts' own, the rayvn promptTimeout setting,
#                               when input is hidden; else 30).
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
#   scoreRef (intRef)          Name of the variable to receive the 0-4 strength score.
#   resultArrayRef (arrayRef)  Name of the array variable to populate with the formatted strength report.
#
# · RETURNS
#
#   0  Password appears safe to use.
#   1  Password is unsafe: present in a known breach, or strength score is below 3.
#   2  Password is strong enough but breach status could not be checked (e.g. offline).

passwordStrength() {
    local -n passwordRef_="$1"
    local password_="${passwordRef_}"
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

    captureSecret json_ _strengthReportJson "${password_}" "${useCase_}" "${threatLevel_}"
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
}

# Sets REPLY to a random password. Args: [minLength] [maxLength]

_generatePassword() {
    local -i minLength="${1:-24}"
    local -i maxLength="${2:-32}"
    local -i extraLength=0
    (( maxLength > minLength )) && randomInteger extraLength $(( maxLength - minLength ))
    local -i length=$(( minLength + extraLength ))
    local chars=( a b c d e f g h i j k l m n o p q r s t u v w x y z A B C D E F G H I J K L M N O P Q R S T U V W X Y Z \
                  0 1 2 3 4 5 6 7 8 9 '!' '@' '#' '$' '%' '^' '&' '*' )
    local -i i index

    REPLY=''
    for (( i = 0; i < length; i++ )); do
        randomInteger index $(( ${#chars[@]} - 1 ))
        REPLY+=${chars[${index}]}
    done
}

# Sets REPLY to a random passphrase. Args: [wordCount] [separator]

_generatePassphrase() {
    local -i wordCount="${1:-5}"
    local separator="${2- }"
    local list='l' # Use Orchard Street Long List (17,576 words)
    captureSecret REPLY phraze --list "${list}" --sep="${separator}" --words "${wordCount}"
}

# Sets REPLY to a password entered twice. Args: prompt [testUseCase] [testThreatLevel] [timeout]

_readConfirmedPassword() {
    local prompt="$1" useCase="${2:-}" threatLevel="${3:-}" timeout="${4:-}"
    local password confirmed
    local confirmPrompt; confirmPrompt="${ padString "Confirm" ${#prompt} before; }"
    readPassword "${prompt}" password "${useCase}" "${threatLevel}" "${timeout}" || return 1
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

# As readPassword, with the terminal functions, and ttyFd, using the terminal.

_readPasswordAtTerminal() {
    local _result _count=0 _mask _key
    # Not named _prompt: rayvn/prompt assigns that name (unscoped), which would replace ours through dynamic scoping

    local _rpPrompt; _rpPrompt="${ show bold "$1: "; }"
    local -n _resultVarRef="$2"
    local _testUseCase="${3:-}"
    local _testThreatLevel="${4:-}"
    local _timeout="${5:-}"
    local -i _cancelled=0
    local -i _visible=1
    local -i _show=1
    local _resultCode=0
    _resultVarRef=''
    (( skipReadPasswordStrength )) && _testUseCase=''
    [[ -v passwordVisibility ]] || declare -gx passwordVisibility='none'

    case ${passwordVisibility} in
        none) _visible=0; _show=0; _rpPrompt="$1" ;;
        hide) _show=0 ;;
        show) _show=1 ;;
        *) fail "unknown visibility mode: ${passwordVisibility}"
    esac

    if (( ! _visible )); then
        secureRequest "${_rpPrompt}" _result true "${_timeout}" || return $?
        [[ -z ${_testUseCase} ]] && cursorUpToColumn 1 $(( _promptCol + ${#_promptPlainHint} + 3 ))  # back to the prompt line
    else
        _readPassword
        (( _cancelled )) && _result='' # not what was typed so far
        [[ -n ${_testUseCase} ]] && echo >&${ttyFd} # end the prompt line, so the report starts below it
    fi
    [[ ${_result} == '' ]] && _cancelled=1

    # Check result if requested and not canceled

    if (( ! _cancelled )) && [[ -n ${_testUseCase} ]]; then
        local -a _strengthReport=()
        local _strengthScore
        passwordStrength _result "${_testUseCase}" "${_testThreatLevel}" _strengthScore _strengthReport; _resultCode=$?
        # Show the summary after the prompt on its line if it fits, otherwise on the next line, indented. Write to the
        # terminal like the prompt itself, never stdout: callers may redirect stdout (e.g. to a key file)

        _showStrengthSummary "${_strengthReport[0]}"
        if (( _resultCode == 1 )); then
            local _line
            for _line in "${_strengthReport[@]:1}"; do
                echo "${_line:+    }${_line}" >&${ttyFd}
            done
        fi
        (( _resultCode == 2 )) && _resultCode=0 # strong enough; the summary warns that breaches were not checked
    else
        echo >&${ttyFd} # complete the line
    fi

    # Return the result if not canceled and either unchecked or safe to use

    (( _resultCode == 0 )) && _resultVarRef="${_result}"
    return ${_resultCode}
}

# Show a strength summary on the line of the hidden prompt just entered, after its '[hidden]' hint, if it fits;
# otherwise on the next line, indented. Uses readPassword's _visible and the position rayvn/prompt recorded for the
# hint (_promptCol, _promptPlainHint); on success the prompt leaves the cursor at the start of the next line.

_showStrengthSummary() {
    local summary="$1"
    if (( ! _visible )) && [[ -n ${_promptCol:-} ]]; then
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
    echo -n "${_rpPrompt}" >&${ttyFd}
    while :; do
        (( _visible )) && echo -n "${_mask}" >&${ttyFd}
        IFS= read -s -n 1 -t ${_timeout:-30} _key <&${ttyFd}

        if (( $? >= 128  )); then                # timeout
            _cancelled=1
            break
        elif [[ ${_key} =~ [[:print:]] ]]; then  # valid character
            _count=$(( _count+1 ))
            (( _show )) && _mask=${_key} || _mask='*'
            _result+=${_key}
        elif [[ ${_key} == $'\177' ]]; then      # backspace
            if (( ${_count} > 0 )); then
                _count=$(( _count-1 ))
                _mask=$'\b \b'
                _result="${_result%?}"
            else
                _mask=''
            fi
        elif [[ ${_key} == $'\e' ]] ; then       # ESC
            _cancelled=1
            break
        elif [[ ${_key} == '' ]] ; then          # enter
            break
        fi
    done

    # Mask password if we did not do so above

    if (( _show )); then
        repeat $'\b' ${_count} >&${ttyFd}
        repeat '*' ${_count}  >&${ttyFd}
    fi
}

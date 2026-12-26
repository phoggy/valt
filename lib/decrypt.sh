#!/usr/bin/env bash

# Encryption using age.
# Use via: require 'valt/decrypt'

# ◇ Decrypt input using age, via identity key or passphrase.
#
# · USAGE
#
#   decrypt -i IDENTITY [-o OUTPUT] [INPUT]
#   decrypt -p [-o OUTPUT] [INPUT]
#
#   -i, --identity IDENTITY (file)  The valt private key file to decrypt with; its passphrase is requested via prompt. Cannot be
#                                   combined with -p.
#   -p, --passphrase                Decrypt with a passphrase requested via prompt. Cannot be combined with -i.
#   -o, --output OUTPUT (file)      Write decrypted output to file, replacing any existing file (default: stdout). If this
#                                   fails, returns 1, leaving any existing file as it was.
#   [INPUT] (file)                  Encrypted input file, binary or armored (detected automatically) (default: stdin).

decrypt() {
    local hasKey=0
    local passphrase=0
    local inputFile
    local outputFile
    local args=()

    while (( $# )); do
        case "$1" in
            -i | --identity) shift; assertFile "$1"; args+=(--key "$1"); hasKey=1 ;;
            -p | --passphrase) passphrase=1; args+=('--passphrase') ;;
            -o | --output) shift; outputFile="$1" ;;
            -*) invalidArgs "unknown arg: $1";;
            *)  [[ -n "${inputFile}" ]] && invalidArgs "only one input is supported"
                assertFile "$1"; inputFile="$1" ;;
        esac
        shift
    done

    if (( passphrase )) ; then
        (( hasKey )) && invalidArgs "-p / --passphrase cannot be combined with identity."
    else
        (( hasKey )) || invalidArgs "identity required"
    fi

    if [[ -n "${inputFile}" ]]; then
        if [[ -n "${outputFile}" ]]; then
            _writeFile "${outputFile}" _age --decrypt "${args[@]}" < "${inputFile}"
        else
            ( _age --decrypt "${args[@]}" ) < "${inputFile}" # in a subshell, so that the caller can handle a failure
        fi
    else
        if [[ -n "${outputFile}" ]]; then
            _writeFile "${outputFile}" _age --decrypt "${args[@]}"
        else
            _age --decrypt "${args[@]}"
        fi
    fi
}

# ◇ Succeeds if the file is age encrypted (binary or armored), judged by its header.
#
# · ARGS
#
#   file (file)  The file to check.

isAgeEncryptedFile() {
    head -c 64 "$1" 2> /dev/null | grep -qa -e '^age-encryption\.org/' -e '^-----BEGIN AGE ENCRYPTED FILE-----'
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'valt/encrypt' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_valt_decrypt() {
    require 'valt/password' 'rayvn/terminal'
    declare -gr _outputDirsList='valt-output-dirs' # in the session temp dir, see _newOutputDir
    addExitHandler _removeOutputDirs
    declare -gr _weakPassphraseMessage="Passphrase rejected as unsafe to protect a private key. Generate a strong one with 'valt passphrase', or see 'valt keys --help'."
}

# Runs a command with its output going to a file, which is made, or replaced, only once the command has succeeded: until
# then the output is in a hidden directory next to it. Returns 1 if the command fails, after its own message, or if the
# file cannot be written. The command runs in a subshell. Locals end in '_' since the command may use the caller's
# variables by name (see encrypt -v). Args: file command...

_writeFile() {
    local file_="$1" dir_='.'; shift
    [[ ${file_} == */* ]] && dir_="${file_%/*}/"

    # Write directly to what is not a file (e.g. /dev/null, or a pipe), or is in a directory that is read only

    if [[ ${file_} == /dev/fd/* || ${file_} == /dev/std* ]] ||
       [[ -e ${file_} && ( ! -f ${file_} || ! -w ${dir_} ) ]]; then
        ( "$@" > "${file_}" )
        return
    fi

    _newOutputDir dir_ "${file_}" || return 1
    ( "$@" > "${dir_}/output" ) && _placeOutputs "${dir_}/output" "${file_}"
    local status_=$?
    rm -rf "${dir_}"
    (( status_ == 0 )) # so 1 for any failure
}

# Makes a hidden directory next to an output file, to make it in before putting it in place, setting the named var to its
# path. The caller must remove it, but if interrupted it is removed at exit, even if made in a subshell. Returns 1, after
# a message, if it cannot be made. Args: dirRef output

_newOutputDir() {
    local -n dirRef_=$1
    local parent_=''
    [[ $2 == */* ]] && parent_="${2%/*}/"
    [[ ${parent_} == /* ]] || parent_="${PWD%/}/${parent_}"
    dirRef_="${ mktemp -d "${parent_}.valt-XXXXXXXX" 2> /dev/null; }" ||
        { error "could not write in" path "${parent_}"; return 1; }
    printf '%s\0' "${dirRef_}" >> "${ tempDirPath "${_outputDirsList}"; }"
}

# Returns 1, after a message, if files cannot be made in a directory, e.g. because it is on a disk that is read only.
# Args: dir

_canWriteIn() {
    local dir_
    _newOutputDir dir_ "$1/" || return 1
    rmdir "${dir_}"
}

# Puts a complete file in place, and any others that go with it, e.g. its signature: an interrupt waits until all are.
# If the output exists it is written to rather than replaced, so that it keeps its permissions, owner and links, and if
# that fails, e.g. because the disk is full, gets back what it had. The others replace what is there. Returns 1, after a
# message, if any cannot be put in place. Args: made output [otherMade other]...

_placeOutputs() {
    (
        local made="$1" output="$2" i status=0; shift 2
        [[ -e ${output} && ! -w ${output} ]] && fail "no permission to write" path "${output}"
        for (( i = 2; i <= $#; i += 2 )); do
            [[ -d ${!i} ]] && fail "is a directory:" path "${!i}"
        done
        if [[ -e ${output} ]]; then
            cat "${output}" > "${made}.previous" || fail "could not keep a copy of" path "${output}" error \
                "to put back if it cannot be replaced; is there enough space?"
        fi

        trap '' INT TERM HUP
        if [[ -e ${output} || -L ${output} ]]; then
            cat "${made}" > "${output}" || status=1
        else
            mv -f -- "${made}" "${output}" || status=1
        fi
        while (( status == 0 && $# )); do
            mv -f -- "$1" "$2" || status=1
            shift 2
        done
        (( status )) || exit 0

        if [[ -e ${made}.previous ]]; then
            if ! cat "${made}.previous" > "${output}"; then
                local kept="${output}.previous-${EPOCHSECONDS}"
                mv -f -- "${made}.previous" "${kept}"
                fail "could not write" path "${output}" glue error ", nor put back what it had, which is now in" path "${kept}"
            fi
        elif [[ -L ${output} && -e ${output} ]]; then
            rm -f -- "${ realpath "${output}"; }" # only the link was there
        elif [[ ! -L ${output} ]]; then
            rm -f -- "${output}"
        fi
        fail "could not write" path "${output}"
    )
}

_removeOutputDirs() {
    local list dir; list="${ tempDirPath "${_outputDirsList}"; }"
    [[ -f ${list} ]] || return 0
    while IFS= read -r -d '' dir; do
        [[ -d ${dir} ]] && _removeTree "${dir}"
    done < "${list}"
}

# Removes a directory and all in it, even if extracted from an archive with permissions, or on macOS locks or access
# control lists, that prevent it. Args: dir

_removeTree() {
    rm -rf "$1" 2> /dev/null && return 0
    if (( onMacOS )); then
        /usr/bin/chflags -R 0 "$1"
        /bin/chmod -R -N "$1"
    fi
    chmod -R u+rwX "$1"
    rm -rf "$1"
}

# Fails, showing the strength report, if the passphrase in the named var is unsafe for protecting a file. Only warns if it
# is strong enough but known breaches could not be checked.

_assertPassphraseStrength() {
    local level_ line_
    local -a report_=()
    passwordStrength "$1" file '' level_ report_
    case $? in
        0) return 0 ;;
        2) echo "${report_[0]}" >&${terminalErrFd}; return 0 ;;
    esac
    for line_ in "${report_[@]}"; do
        echo "${line_}" >&${terminalErrFd}
    done
    fail "${_weakPassphraseMessage}"
}

# TODO: return 1 instead of fail so caller could recover? Requires change / replace assertCommand!
_age() {
    local operation=$1
    local ageArgs=()
    local requiresPassphrase=0
    local confirmPassphrase=0
    local checkStrength=0
    local passphraseFor=
    local passphraseVar=
    local keyFile

    while (( $# )); do
        case "$1" in
            --key) shift; assertFile "$1"; keyFile="$1"; requiresPassphrase=1 passphraseFor="${keyFile}" ;;
            --passphrase-for) shift; assertFile "$1"; requiresPassphrase=1 passphraseFor="$1" ;;
            --passphrase) requiresPassphrase=1 ;;
            --passphrase-var) shift; passphraseVar="$1"; requiresPassphrase=1 ;; # a passphrase already read
            --confirm) confirmPassphrase=1 ;;
            --check-strength) checkStrength=1 ;;
            *) ageArgs+=("$1") ;;
        esac
        shift
    done

    # Do we need a passphrase?

    if (( requiresPassphrase )); then

        # Yep, get it.

        local phraze
        if [[ -n ${passphraseVar} ]]; then
            phraze="${!passphraseVar}"
        elif [[ -n ${rayvnTest_ValtKeyPassphrase} ]]; then
            phraze="${rayvnTest_ValtKeyPassphrase}"
            (( checkStrength && rayvnTest_CheckKeyPassphraseStrength )) && _assertPassphraseStrength phraze
        else
            local prompt="Enter passphrase"
            if [[ -n "${passphraseFor}" ]]; then
                local path; path="${ tildePath "${passphraseFor}"; }"
                prompt+="${ show " for" path "${path}"; }"
            fi

            if (( confirmPassphrase && checkStrength )); then
                readConfirmedPassword "${prompt}" phraze file || fail "${_weakPassphraseMessage}"
            elif (( confirmPassphrase )); then
                readConfirmedPassword "${prompt}" phraze || fail
                cursorUpOneAndEraseLine
                cursorUpOneAndEraseLine
            else
                readPassword "${prompt}" phraze || fail
                cursorUpOneAndEraseLine
            fi
        fi

        # Feed passphrase via a pipe fd: printf exits immediately after writing, closing the write end,
        # so batchpass's io.ReadAll receives EOF without hanging.

        local passFd
        exec {passFd}< <(printf '%s' "${phraze}")

        if [[ -n "${keyFile}" ]]; then

            # First decrypt the passphrase-protected key file using batchpass,
            # then pipe its plain-text output as a -i identity to decrypt the cipher on stdin.
            # The -i <(...) path bypasses EncryptedIdentity (age's interactive-only handler) entirely.

            assertCommand --transform _ageError _runAge "${operation}" -i <(_decryptKey) "${ageArgs[@]}"

        else
            AGE_PASSPHRASE_FD="${passFd}" assertCommand --transform _ageError _runAge ${operation} "${ageArgs[@]}" -j batchpass
        fi

        exec {passFd}<&- # close the fd
        eraseVars phraze

    else
        assertCommand --transform _ageError _runAge ${operation} "${ageArgs[@]}"
    fi
}

_decryptKey() {
    AGE_PASSPHRASE_FD="${passFd}" assertCommand --transform _ageError _runAge --decrypt -j batchpass < "${keyFile}"
}

# Runs age, dropping the progress notes it prints when a plugin is slow to respond, e.g. "age: waiting on batchpass
# plugin..." while scrypt runs on a busy machine. assertCommand treats any stderr as an error, so they would otherwise
# fail an operation that is about to succeed. Other stderr output is passed on.

_runAge() {
    local errorFile; errorFile="${ makeTempFile 'age-stderr-XXXXXX'; }"
    age "$@" 2> "${errorFile}"
    local result=$?
    grep -v -E '^age: waiting on [A-Za-z0-9._-]+ plugin\.\.\.$' "${errorFile}" >&2
    rm -f "${errorFile}"
    return ${result}
}

_ageError() {
    local error; error="${ echo "$*" | head -n 1; }"
    [[ ${error} == *"no identity matched any of the recipients" ]] && fail "not encrypted to the key" path "${keyFile}"
    if [[ ${error} == *"incorrect passphrase" ]]; then
        [[ -n ${passphraseFor} ]] && fail "incorrect passphrase for" path "${ tildePath "${passphraseFor}"; }"
        fail "incorrect passphrase"
    fi
    fail "${error}"
}

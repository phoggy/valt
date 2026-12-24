#!/usr/bin/env bash

# Encryption using age.
# Use via: require 'valt/encrypt'

# ◇ Encrypt input.
#
# · USAGE
#
#   encrypt [INPUT | -v NAME] (-r RECIPIENT | -R PATH)... [-a] [-o PATH]
#   encrypt [INPUT | -v NAME] -p [-a] [-o PATH]
#
#   -r, --recipient RECIPIENT  Encrypt to the specified RECIPIENT. See the recipient() function in 'valt/keys'.
#   -R, --recipient-file PATH  Encrypt to one or more recipients. PATH can be a valt key or contain a list of recipients (see the
#                              newRecipientsFile() function in 'valt/keys'). Valt private key files require passphrase input
#                              for decryption. Can be repeated.
#   -a, --armor                Encrypt to a PEM encoded format.
#   -p, --passphrase           Encrypt with a passphrase which will be requested via prompt. Cannot be combined with recipients.
#   -v, --var NAME             Encrypt the value of scalar shell variable NAME. Cannot be combined with INPUT path.
#   -o, --output PATH          Write the result to the file at PATH (default: standard output). Any existing file will be
#                              overwritten. If this fails, returns 1, leaving any existing file as it was.
#   [INPUT]                    Optional file path (default: standard input). If INPUT is a directory, it will be converted to a
#                              tar file before encryption. Path cannot be combined with -v / --var.
#
# · EXAMPLE
#
#   local test="my secret"
#   echo "${test}" | encrypt -R "${keyDir}/bob.pub" -o "test.enc"  # Encrypt content of stdin using public key to test.enc file.
#   encrypt -v test -R "${keyDir}/bob.pub" -o "test.enc"           # Encrypt value of test var using public key to test.enc file.
#   encrypt "test.txt" -R "${keyDir}/bob.pub" -o "test.enc"        # Encrypt test.txt file to test.enc file.
#   encrypt "foo" -R "${keyDir}/bob.pub"  -o "foo.tar.xz"          # Encrypt tar file created from foo directory.

encrypt() {
    _parseEncryptArgs "$@"
    _encrypt
}


PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'valt/encrypt' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_valt_encrypt() {
    require 'valt/keys'

    declare -g _encryptVarName
    declare -g _encryptInputFile
    declare -g _encryptOutputFile
    declare -ga _encryptArgs
}

_parseEncryptArgs() {
    _encryptVarName=
    _encryptInputFile=
    _encryptOutputFile=
    _encryptArgs=()

    local usePassphrase=0
    local hasRecipient=0

    while (( $# )); do
        case "$1" in
            -R | --recipient-file) shift; _addRecipientFromKey "$1" _encryptArgs hasRecipient ;;
            -r | --recipient) shift; _addRecipient "$1" _encryptArgs hasRecipient ;;
            -v | --var) shift; _encryptVarName="$1" ;;
            -p | --passphrase) usePassphrase=1; _encryptArgs+=('--passphrase') ;;
            -a | --armor) _encryptArgs+=('--armor') ;;
            -o | --output) shift; _encryptOutputFile="$1" ;;
            -*) invalidArgs "unknown arg: $1";;
            *)  [[ -n "${_encryptInputFile}" ]] && invalidArgs "only one input supported"
                _encryptInputFile="$1" ;;
        esac
        shift
    done

    [[ -n "${_encryptVarName}" && -n "${_encryptInputFile}" ]] && invalidArgs "-v / --var cannot be combined with INPUT"

    if (( usePassphrase )); then
        (( hasRecipient )) && invalidArgs "-p / --passphrase cannot be combined with recipients."
    else
        (( hasRecipient )) || invalidArgs "one or more recipients required"
    fi
}

_encrypt() {
    if [[ -n "${_encryptVarName}" ]]; then
        declare -p "${_encryptVarName}" &> /dev/null || fail "'${_encryptVarName}' is not defined"
        local -n _encryptVarRef="${_encryptVarName}"
        [[ ${_encryptVarRef@a} == *[aA]* ]] && invalidArgs "-v / --var: '${_encryptVarName}' must be a scalar; serialize arrays first"
        printf '%s' "${_encryptVarRef}" | _encryptStdIn
    elif [[ -n "${_encryptInputFile}" ]]; then
        [[ -e "${_encryptInputFile}" ]] || fail "not a file or directory:" path "${_encryptInputFile}"
        [[ -d "${_encryptInputFile}" ]] && _convertSourceToTar
        if [[ -n "${_encryptOutputFile}" ]]; then
            _encryptStdIn < "${_encryptInputFile}"
        else
            ( _encryptStdIn ) < "${_encryptInputFile}" # in a subshell, so that the caller can handle a failure
        fi
    else
        _encryptStdIn
    fi
}

_convertSourceToTar() {
    local source; source="${ realpath "${_encryptInputFile}"; }" || fail "could not resolve the real path of" path "${_encryptInputFile}"
    local name; name="${ baseName "${source}"; }"
    local parent; parent="${ dirName "${source}"; }"
    local tarFile; tarFile="${ makeTempFile "${name}.tar.xz"; }"
    tar -C "${parent}" -cJf "${tarFile}" "${name}" || fail
    _encryptInputFile="${tarFile}"
}

_encryptStdIn() {
    if [[ -n "${_encryptOutputFile}" ]]; then
        _writeFile "${_encryptOutputFile}" _age --encrypt "${_encryptArgs[@]}"
    else
        _age --encrypt "${_encryptArgs[@]}"
    fi
}

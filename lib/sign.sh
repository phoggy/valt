#!/usr/bin/env bash

# Sign files using valt keys.
# Use via: require 'valt/sign'

#@notes
# ## Signature Files
#
# A signature is kept next to the file it signs, named after the file and the kind of signing key that made it, as
# minisign itself names them: `FILE.minisig2` for a post-quantum (SLH-DSA) key, which needs minisign 2.0 or later, and
# `FILE.minisig` for an Ed25519 key, as made by valt 0.5 and earlier. Both are checked, with the matching public key.
#@end

# ◇ Sign a file using a valt private key, creating a detached signature file.
#
# · USAGE
#
#   signFile keyFile targetFile [signatureFile]
#
#   keyFile        (string)  Path to the valt private key file.
#   targetFile     (string)  Path to the file to sign.
#   signatureFile  (string)  Optional path for the signature output file (default: targetFile.minisig2, or
#                            targetFile.minisig for an Ed25519 key).

signFile() {
    assertFile "$1"
    assertFile "$2"
    local keyFile="$1"
    local targetFile="$2"
    local signatureFile="${3:-}"

    # Get the private key, which says which kind it is

    local -a signingKey=()
    _signingKeyLines "${keyFile}" key signingKey || fail "no signing key in" path "${keyFile}"
    local algorithm; algorithm="${ minisignAlgorithm <(printf '%s\n' "${signingKey[@]}"); }" || fail
    assertMinisignSupports "${algorithm}" "Signing with" path "${ tildePath "${keyFile}"; }"
    [[ -n ${signatureFile} ]] || signatureFile="${targetFile}.${ _signatureSuffix "${algorithm}"; }"

    # minisign puts the file's name in the signature's trusted comment, and refuses one with control characters, e.g. a
    # newline: give it the same comment without them

    local -a commentArgs=()
    local name="${targetFile##*/}"
    [[ ${name} == *[[:cntrl:]]* ]] &&
        commentArgs=(-t "timestamp:${EPOCHSECONDS}"$'\t'"file:${name//[[:cntrl:]]/?}"$'\t'"hashed")

    # Sign, giving minisign the key in a pipe: it is not encrypted, so it must not be written to a file

    minisign -S -s <(printf '%s\n' "${signingKey[@]}") -c "valt signature" "${commentArgs[@]}" -m "${targetFile}" \
        -x "${signatureFile}"
    local result=$?
    eraseVars signingKey
    (( result == 0 )) || fail
}

# ◇ Verify the signature of a file using a valt key. Accepts either a public or private key.
#
# · USAGE
#
#   verifyFileSignature keyFile targetFile [signatureFile]
#
#   keyFile        (string)  Path to a valt .pub or .key file.
#   targetFile     (string)  Path to the file to verify.
#   signatureFile  (string)  Optional path to the signature file (default: the one findSignatureFile finds).

verifyFileSignature() {
    assertFile "$1"
    assertFile "$2"
    local keyFile="$1"
    local targetFile="$2"
    local signatureFile="${3:-}"
    if [[ -z ${signatureFile} ]]; then
        signatureFile="${ findSignatureFile "${targetFile}"; }" || fail "no signature file for" path "${targetFile}"
    fi
    assertFile "${signatureFile}"

    # Extract the public key of the kind that made the signature

    local algorithm; algorithm="${ minisignAlgorithm "${signatureFile}"; }" || fail
    assertMinisignSupports "${algorithm}" "Checking the signature" path "${ tildePath "${signatureFile}"; }"
    local signingPublicKeyFile; signingPublicKeyFile="${ makeTempFile; }"
    _extractSigningKey "${keyFile}" pub "${signingPublicKeyFile}" "${algorithm}" ||
        fail "the signature" path "${ tildePath "${signatureFile}"; }" error "was made with a different key than" \
             path "${ tildePath "${keyFile}"; }"

    # Verify signature

    minisign -V -p "${signingPublicKeyFile}" -x "${signatureFile}" -m "${targetFile}" -q || fail

    # Remove the extracted signing key file

    rm "${signingPublicKeyFile}" &> /dev/null
}

# ◇ Outputs the path of a file's signature file, FILE.minisig2 or FILE.minisig, preferring the first if both exist.
#   Returns 1 if there is neither.
#
# · USAGE
#
#   findSignatureFile file
#
#   file (string)  Path to the signed file.

findSignatureFile() {
    local suffix
    for suffix in "${_signatureFileSuffixes[@]}"; do
        [[ -f "$1.${suffix}" ]] && { echo "$1.${suffix}"; return 0; }
    done
    return 1
}

# ◇ Removes a file's signature files, of either kind, if any.
#
# · USAGE
#
#   removeSignatureFiles file
#
#   file (string)  Path to the signed file.

removeSignatureFiles() {
    local suffix
    for suffix in "${_signatureFileSuffixes[@]}"; do
        rm -f "$1.${suffix}" || fail
    done
}

# ◇ Outputs the algorithm of a minisign public key, secret key or signature file: slh-dsa (post-quantum, made by
#   minisign 2.0 or later) or ed25519. Fails if the file is neither.
#
# · USAGE
#
#   minisignAlgorithm file
#
#   file (string)  Path to a minisign key or signature file.

minisignAlgorithm() {
    local line; line="${ gawk '!/^(untrusted|trusted) comment:/ && NF { print; exit }' "$1"; }"
    case ${line} in
        U0*) echo 'slh-dsa' ;;  # base64 of 'SL'
        R[UW]*) echo 'ed25519' ;; # base64 of 'ED' (prehashed) or 'Ed'
        *) fail "not a minisign key or signature:" path "$1" ;;
    esac
}

# ◇ Outputs the version of the installed minisign, e.g. 2.0.0, or nothing if it is not installed.

minisignVersion() {
    command -v minisign &> /dev/null || return 0
    minisign -v 2>&1 | gawk '{ print $2; exit }'
}

# ◇ Succeeds if the installed minisign supports an algorithm (see minisignAlgorithm): SLH-DSA needs minisign 2.0 or
#   later.
#
# · USAGE
#
#   minisignSupports algorithm
#
#   algorithm (string)  slh-dsa or ed25519.

minisignSupports() {
    local version; version="${ minisignVersion; }"
    [[ -n ${version} ]] || return 1
    [[ $1 == 'ed25519' ]] && return 0
    [[ ${version} =~ ^[0-9]+ ]] && (( BASH_REMATCH[0] >= 2 ))
}

# ◇ Fails unless the installed minisign supports an algorithm (see minisignSupports), saying what needed it.
#
# · USAGE
#
#   assertMinisignSupports algorithm what...
#
#   algorithm (string)  slh-dsa or ed25519.
#   what (string)...    What needs it, as args for show(), e.g. "Signing with" path FILE.

assertMinisignSupports() {
    local algorithm="$1"; shift
    minisignSupports "${algorithm}" && return 0
    local version; version="${ minisignVersion; }"
    [[ -n ${version} ]] || fail "$@" error "needs minisign, which is not installed."
    fail "$@" error "needs minisign 2.0 or later, for post-quantum (SLH-DSA) signatures; this is minisign ${version}."
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'valt/sign' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_valt_sign() {
    require 'valt/keys'
    declare -grx _slhDsaSignatureSuffix='minisig2'
    declare -grx _ed25519SignatureSuffix='minisig'
    declare -gra _signatureFileSuffixes=("${_slhDsaSignatureSuffix}" "${_ed25519SignatureSuffix}") # preferred first
}

# Outputs the signature file suffix for an algorithm (see minisignAlgorithm).

_signatureSuffix() {
    case $1 in
        slh-dsa) echo "${_slhDsaSignatureSuffix}" ;;
        ed25519) echo "${_ed25519SignatureSuffix}" ;;
        *) fail "unknown signature algorithm: $1" ;;
    esac
}

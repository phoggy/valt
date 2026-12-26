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

# ◇ Verify the signature of a file using a valt key. Accepts either a public or private key. Fails, saying why, if the
#   signature was made with another key, or the file has changed since.
#
# · USAGE
#
#   verifyFileSignature keyFile targetFile [signatureFile] [shownFile]
#
#   keyFile        (string)  Path to a valt .pub or .key file.
#   targetFile     (string)  Path to the file to verify.
#   signatureFile  (string)  Optional path to the signature file (default: the one findSignatureFile finds).
#   shownFile      (string)  Optional path to show in messages, if targetFile is a copy (default: targetFile).

verifyFileSignature() {
    assertFile "$1"
    assertFile "$2"
    local keyFile="$1"
    local targetFile="$2"
    local signatureFile="${3:-}"
    local shownFile="${4:-${targetFile}}"
    if [[ -z ${signatureFile} ]]; then
        signatureFile="${ findSignatureFile "${targetFile}"; }" || fail "no signature file for" path "${targetFile}"
    fi
    assertFile "${signatureFile}"

    # Extract the public key of the kind that made the signature

    local algorithm; algorithm="${ minisignAlgorithm "${signatureFile}"; }" || fail
    assertMinisignSupports "${algorithm}" "Checking the signature" path "${ tildePath "${signatureFile}"; }"
    local signingPublicKeyFile; signingPublicKeyFile="${ makeTempFile; }"
    _extractSigningKey "${keyFile}" pub "${signingPublicKeyFile}" "${algorithm}" &&
        [[ ${ _minisignKeyId "${signingPublicKeyFile}"; } == "${ _minisignKeyId "${signatureFile}"; }" ]] ||
        fail "the signature" path "${ tildePath "${signatureFile}"; }" error "was made with a different key than" \
             path "${ tildePath "${keyFile}"; }"

    # Verify signature (minisign -q says nothing if it is wrong)

    minisign -V -p "${signingPublicKeyFile}" -x "${signatureFile}" -m "${targetFile}" -q ||
        fail "the signature does not verify for" path "${shownFile}" glue error \
             ": the file, or its signature, has changed since it was signed."

    # Remove the extracted signing key file

    rm "${signingPublicKeyFile}" &> /dev/null
}

# ◇ Succeeds if a signature was made with a valt key, public or private, going by the key's id in it. This does not verify
#   the signature: see verifyFileSignature.
#
# · USAGE
#
#   isSignedWithKey keyFile signatureFile
#
#   keyFile        (string)  Path to a valt .pub or .key file.
#   signatureFile  (string)  Path to the signature file.

isSignedWithKey() {
    local algorithm; algorithm="${ minisignAlgorithm "$2"; }" || fail
    local publicKeyFile; publicKeyFile="${ makeTempFile; }"
    _extractSigningKey "$1" pub "${publicKeyFile}" "${algorithm}" &&
        [[ ${ _minisignKeyId "${publicKeyFile}"; } == "${ _minisignKeyId "$2"; }" ]]
    local status=$?
    rm -f "${publicKeyFile}"
    return ${status}
}

# ◇ Fails, saying what to do, unless a signature was made with a valt key, going by the key's id in it (see
#   isSignedWithKey): someone else may have made the file, whose public key is then needed (the --from option).
#
# · USAGE
#
#   assertSignedWithKey keyFile signatureFile file [signerGiven]
#
#   keyFile        (string)  Path to a valt .pub or .key file.
#   signatureFile  (string)  Path to the signature file.
#   file           (string)  Path to the signed file or archive, as it should be shown.
#   signerGiven    (int)     1 if keyFile is a signer's public key that the user gave with --from (default: 0).

assertSignedWithKey() {
    local keyFile="$1" signatureFile="$2" file="$3" signerGiven="${4:-0}"
    isSignedWithKey "${keyFile}" "${signatureFile}" && return 0
    (( signerGiven )) && fail "not signed with" path "${keyFile}" glue error ", so nothing shows that it is from them:" \
        path "${file}"
    fail "not signed with your key" path "${keyFile}" glue error ":" path "${file}" nl \
        error "If someone else made it, get their public key file (.pub) from them in a way you trust, then run this again" \
        "with" bold "--from THEIR.pub" glue error "." "If you made it with another key of yours, use that one (-i)."
}

# ◇ Fails unless a file can be given as a signer (the --from option): a valt public key file, with a signing key.
#
# · ARGS
#
#   file (file)  The file to check.

assertSignerFile() {
    local file="$1"
    local type; type="${ keyType "${file}"; }"
    [[ ${type} == "${valtPublicKeySuffix}" ]] ||
        fail "--from needs the signer's public key file (.pub), and this is a private key:" path "${file}"
    local -a publicSigningKey=()
    _signingKeyLines "${file}" pub publicSigningKey || fail "no public signing key in" path "${file}"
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

# Outputs the id of the key in a minisign public key file, or that made a signature file, in hex: in both, it is the 8
# bytes after the 2 for the algorithm.

_minisignKeyId() {
    gawk '!/^(untrusted|trusted) comment:/ && NF { print; exit }' "$1" | base64 --decode 2> /dev/null |
        od -An -tx1 -j2 -N8 | tr -d ' \n'
}

# Outputs the signature file suffix for an algorithm (see minisignAlgorithm).

_signatureSuffix() {
    case $1 in
        slh-dsa) echo "${_slhDsaSignatureSuffix}" ;;
        ed25519) echo "${_ed25519SignatureSuffix}" ;;
        *) fail "unknown signature algorithm: $1" ;;
    esac
}

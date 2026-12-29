#!/usr/bin/env bash

# Encryption and signing key generation and usage.
# Use via: require 'valt/keys'

#@notes
# ## Design Notes
#
# valt uses the [age](https://github.com/FiloSottile/age) file encryption system and
# [minisign](https://github.com/jedisct1/minisign) digital signatures.
#
# ### Post-Quantum Encryption and Signatures
#
# valt keys are always post-quantum age keys (made with `age-keygen -pq`, their public keys starting with `age1pq1`):
# a hybrid of ML-KEM-768 and X25519, so that files are protected against future quantum computers, which could break
# keys based on elliptic curves alone, the current best practice. This matters for encryption today, since encrypted
# files can be recorded now and attacked later. The cost is much larger public keys: about 2,000 characters, where
# classic ones have 62. age will not encrypt to both post-quantum and classic keys at once, since the result would be
# only as strong as the classic key, so neither does valt.
#
# Signatures are post-quantum too: valt keys sign with minisign's SLH-DSA keys, which need minisign 2.0 or later. A
# signature only needs to resist forgery when it is checked, but archives and backups are kept for years, and a
# signature checked then should still mean something. SLH-DSA relies only on hash functions, so it is the most
# conservative choice; the cost is signatures of about 10 KB, where Ed25519's are under 300 bytes.
#
# Keys made by valt 0.5 and earlier sign with Ed25519 keys instead. They keep working, with any version of minisign,
# and their signature files are named `FILE.minisig`, where SLH-DSA ones are `FILE.minisig2` (see 'valt/sign'). An
# older minisign cannot check an SLH-DSA signature: valt says so, rather than reporting it as not verifying.
#
# `valt keys --update-signing` gives such a key a post-quantum signing key (see updateValtSigningKey), keeping the rest:
# the age key and passphrase, so that files encrypted to it still decrypt, and the public Ed25519 key, so that the
# signatures made with it still verify. Only its public key changes for others: those who check its signatures need the
# new one for files signed after the update. Before the key files are replaced, verifyUpdatedValtKey checks all of this
# by using the updated key with the previous one.
#
# ### Key Files
#
# Keys are named after the user name by default, e.g. `alex.key` and `alex.pub` for user `alex`, so that public keys,
# which are shared, say whose they are. A valt private key (`NAME.key`) is encrypted with a passphrase, and holds the
# age private key, with both minisign keys and the age public key as comments. A valt public key (`NAME.pub`) is plain
# text: the age public key, with the minisign public key as comments. Since the private key holds every key,
# signature verification and encryption also accept it. The minisign keys are tagged as minisign names their files:
# `[minisign2.pub]` and `[minisign2.key]` for SLH-DSA keys, and `[minisign.pub]` and `[minisign.key]` for the Ed25519
# keys of keys made by valt 0.5 and earlier.
#
# An example public key, `bob.pub`:
#
#     # created: 2026-04-08T15:20:15-07:00
#     #
#     # [minisign2.pub] untrusted comment: minisign2 public key 1E4EF3692D1105D4
#     # [minisign2.pub] U0zUBREtafNOHlkgAntbSl/WXmufFlxpgUyENAHGKh71EXZrZq3ocWdc
#     #
#     age1pq1m43p0m52f544e868gyh09rx0wrr6jg8thvcr5cekpdkhzapwa7jjdgh54zlnjp0wny04tcae7h3k5x0s25l3znxpvvq  [ ... ]
#
# A private key, `bob.key`, before it is encrypted (never stored like this):
#
#     # created: 2026-03-10T16:57:47-07:00
#     #
#     # [minisign2.pub] untrusted comment: minisign2 public key 1E4EF3692D1105D4
#     # [minisign2.pub] U0zUBREtafNOHlkgAntbSl/WXmufFlxpgUyENAHGKh71EXZrZq3ocWdc
#     #
#     # [minisign2.key] untrusted comment: minisign2 encrypted secret key
#     # [minisign2.key] U0wAAEIyAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA  [ ... ]
#     # public key: age1pq1m43p0m52f544e868gyh09rx0wrr6jg8thvcr5cekpdkhzapwa7jjdgh54zlnjp0wny04tcae7h3k5x0s25l3znxpvvq  [ ... ]
#     AGE-SECRET-KEY-PQ-1KVCTA4K9RSW85YHCSE62L9XJ2ULTPG9ZVRF7K6KGGALCGYUDFHGQY2SYX7
#
# And as stored, encrypted with the passphrase:
#
#     age-encryption.org/v1
#     -> scrypt WzB5/xdYAB/DggwzorWYPg 18
#     tdtd2Ew1tyQU2b34sGgI6o2YajyADGt/0D+eW2GN3bk
#     --- VX6tiDvvH5VCkb44Ifnca1R9eUQuk9RauYKrZ9U2Cto
#     [... 1565 bytes binary data ...]
#
# ### Which Key Each Operation Needs
#
# - Encrypting and signing: the private key, for the private signing key and the public age key.
# - Decrypting: the private key, for the private age key.
# - Verifying a signature: the public key, for the public signing key.
# - Full verification (decrypting too): the private key, for the public signing keys and the private age key.
# - Extracting an archive: the private key.
#
# ### Storing Keys
#
# Keep backup copies of the private key: being encrypted, it is safe in a password manager, on a USB drive or in
# cloud storage, and the paper key is a printed copy. The public key can be shared anywhere, e.g. on GitHub.
#
# `valt keys --force` replaces a key, but keeps the old one, renamed `NAME-replaced-TIMESTAMP.key` (with its public
# key and paper key), since only it can decrypt the files encrypted to it.
#
# ### Passphrases
#
# When making a key, valt shows advice on strong, memorable passphrases, then asks whether the user needs a new one or
# already has one; if new, it offers generated ones to choose from. After the second key, the advice is no longer shown.
#@end

# ◇ Create new valt keys, encrypting the private key with a passphrase: the one readNewKeyPassphraseFirst read, if it
#   was called, else asked for here, when it may show passphrase advice and offer to generate passphrases. Needs
#   minisign 2.0 or later, for post-quantum (SLH-DSA) signing keys. Produces keys that combine age and minisign keys:
#
#   NAME.pub: age public key + minisign public key
#   NAME.key: age public key + minisign public key + age secret key + minisign secret key
#
# · USAGE
#
#   newValtKeys [keyName] [keyDir] [valtPubFileResultVar] [valtKeyFileResultVar]
#
#   A '-' may be passed for any arg to enable passing a subsequent value.
#
#   keyName (string)                  Optional name for the key files, e.g. 'test' -> test.key & test.pub (default: the
#                                     user name, see defaultValtKeyName, else 'valt').
#   keyDir (string)                   Optional directory path where key files will be written (default: ~/.config/valt).
#   valtPubFileResultVar (stringRef)  Optional var name to assign the public key file.
#   valtKeyFileResultVar (stringRef)  Optional var name to assign the private key file.
#
# · EXAMPLE
#
#   newValtKeys                      # creates USER.pub and USER.key files in the ~/.config/valt/ directory.
#   newValtKeys - - pubFile keyFile  # same as above but assigns key paths to pubFile keyFile vars.
#   newValtKeys frodo                # creates frodo.pub and frodo.key in the ~/.config/valt/ directory.
#
# · ENV VARS
#
#   allowWeakKeyPassphrase   When set and non-zero, accepts a passphrase that fails the strength and breach check (default:
#                            the passphrase is rejected, since it is all that protects the private key).
#   skipKeyPassphraseAdvice  When set and non-zero, skips the passphrase advice.

newValtKeys() {
    local basePath_; basePath_="${| _newValtKeys "${1:--}" "${2:--}"; }"
    _assignResultIfVarName "${3:-?}" "${basePath_}.${valtPublicKeySuffix}"
    _assignResultIfVarName "${4:-?}" "${basePath_}.${valtPrivateKeySuffix}"
}

# ◇ Verifies a valt key pair by encrypting sample text with the public key, then decrypting
#   with the private key and comparing results. Fails if they do not match. Also signs encrypted
#   file and verifies the signature.
#
# · USAGE
#
#   verifyValtKeys valtPubFile valtKeyFile
#
#   valtPubFile (string)  Path to the valt public key file.
#   valtKeyFile (string)  Path to the valt private key file.

verifyValtKeys() {
    require 'valt/sign'
    local valtPubFile="$1"
    local valtKeyFile="$2"

    assertFile "${valtPubFile}"
    assertFile "${valtKeyFile}"

    # Extract public encryption key from valt.key and ensure it matches valt.pub and ensure both start with 'age'

    local publicEncrypt; publicEncrypt="${ gawk '!/^#/ && NF { print; exit }' "${valtPubFile}"; }"
    local rayvnTest_ValtKeyPassphrase="${rayvnTest_ValtKeyPassphrase}"
    _prepareKey "${valtKeyFile}"
    local extractedPublicEncrypt; extractedPublicEncrypt="${ recipient "${valtKeyFile}"; }"

    [[ "${publicEncrypt:0:3}" == 'age' ]] || fail "the public encryption key does not begin with 'age' in" path "${valtPubFile}"
    [[ "${extractedPublicEncrypt:0:3}" == 'age' ]] || fail "the public encryption key does not begin with 'age' in" path "${valtKeyFile}"
    [[ "${extractedPublicEncrypt}" == "${publicEncrypt}" ]] || fail "extracted public encryption key does not match"

    # Extract public signing key from valt.key and ensure it matches valt.pub

    local publicSignFile; publicSigningKeyToTempFile "${valtPubFile}" publicSignFile
    local extractedPublicSignFile; publicSigningKeyToTempFile "${valtKeyFile}" extractedPublicSignFile
    cmp -s "${publicSignFile}" "${extractedPublicSignFile}" || fail "extracted public signing key does not match"

    # Encrypt, decrypt and verify

    local sampleText; _setSampleText sampleText
    local sampleTextFile; sampleTextFile="${ makeTempFile sample-XXXXXX.txt; }"
    local encryptedFile; encryptedFile="${ makeTempFile sample-XXXXXX.encrypted; }"
    local plainTextFile; plainTextFile="${ makeTempFile sample-XXXXXX.plain; }"
    echo "${sampleText}" > "${sampleTextFile}"

    encrypt -R "${valtPubFile}" "${sampleTextFile}" -o "${encryptedFile}"
    decrypt -i "${valtKeyFile}" "${encryptedFile}" -o "${plainTextFile}"
    diff -u "${sampleTextFile}" "${plainTextFile}" > /dev/null || fail "round-trip encryption failed"

    # Sign and verify signature

    signFile "${valtKeyFile}" "${encryptedFile}"
    verifyFileSignature "${valtKeyFile}" "${encryptedFile}"
}

# ◇ Outputs the key type suffix for a valt key file, either "pub" or "key".
#
# · USAGE
#
#   keyType keyFile
#
#   keyFile (string)  Path to a valt .pub or .key file.

keyType() {
    local keyFile="$1" line mayBeKey=0
    assertFile "$1"
    while read -r line; do
        if (( ${#line} )); then # Ignore blank lines
            if [[ ${line} == "${_ageEncryptedBegin}" || ${line} == "${_agePemBegin}" ]]; then
                mayBeKey=1 # This could be any encrypted file, so at least check the next line
            elif (( mayBeKey )); then
                if [[ ${line} =~ ${_ageScriptRegex} ]]; then
                    echo "${valtPrivateKeySuffix}"
                    break
                else
                    fail "not a valt key file:" path "${keyFile}"
                fi
            elif [[ ${line} == "${_ageCreatedPrefix}"* ]]; then
                echo "${valtPublicKeySuffix}"
                break;
            else
                fail "not a valt key file:" path "${keyFile}"
            fi
        fi
    done < "${keyFile}"
}

# ◇ Extracts the public encryption key from a valt key file and writes it to standard output.
#   Will accept a private key that will require passphrase input to decrypt.
#
# · USAGE
#
#   recipient keyFile
#
#   keyFile (string)  Path to the key file.

recipient() {
    local keyFile="$1"
    _extractKey "${keyFile}" true "${_agePublicKeyPrefix}" 1
}

# ◇ In recipient args, replaces a private key's own public key file (NAME.pub, next to NAME.key) with the public
#   encryption key taken from the private key itself, so that what is encrypted can be read with it whatever the file
#   holds. Fails if the file has another: someone may have changed it, to be able to read what is encrypted to it. Other
#   recipients are left as they are. Requires the private key's passphrase if there is one to replace.
#
# · USAGE
#
#   useOwnRecipient keyFile argsRef
#
#   keyFile (file)      Path to the valt private key file.
#   argsRef (arrayRef)  Recipient args: any of -R PATH, --recipient-file PATH, -r RECIPIENT and --recipient RECIPIENT.

useOwnRecipient() {
    local keyFile_="$1"
    local -n argsRef_=$2
    local pubFile_="${keyFile_%."${valtPrivateKeySuffix}"}.${valtPublicKeySuffix}"
    local own_='' found_ i_
    for (( i_ = 0; i_ < ${#argsRef_[@]}; i_ += 2 )); do
        [[ ${argsRef_[i_]} == @(-R|--recipient-file) ]] || continue
        assertFile "${argsRef_[i_ + 1]}" "public key file" # it was there before, so it must not be skipped if it has gone
        [[ ${argsRef_[i_ + 1]} == "${pubFile_}" || ${argsRef_[i_ + 1]} -ef ${pubFile_} ]] || continue
        [[ -n ${own_} ]] || own_="${ recipient "${keyFile_}"; }" || fail
        found_="${ recipient "${pubFile_}"; }" || fail
        [[ -n ${own_} && ${found_} == "${own_}" ]] ||
            fail "stopped, since" path "${pubFile_}" error "is not the public key of" path "${keyFile_}" glue error \
                 ": someone may have changed it, to be able to read what you encrypt." nl \
                 error "To make it again from the private key, run" \
                 bold "valt public-key --force ${ _shellPath "${keyFile_}"; }"
        argsRef_[i_]='-r'
        argsRef_[i_ + 1]="${own_}"
    done
}

# ◇ Writes the public key file (.pub) for a valt private key, recreating it from the private key, which contains
#   everything in it: the created line, the public signing key and the public encryption key. The result is identical
#   to the .pub file made with the key. Requires the private key's passphrase.
#
# · USAGE
#
#   writeValtPublicKey keyFile pubFile
#
#   keyFile (file)    Path to the valt private key file.
#   pubFile (string)  Path to the public key file to write; it is replaced if it exists.

writeValtPublicKey() {
    local keyFile="$1" pubFile="$2"
    _assertValtKey "${keyFile}"
    local -a plain=()
    _decryptKeyLines "${keyFile}" plain

    # The common lines come first, up to the private signing key; the public encryption key is in the age key's comment

    local -a pubLines=()
    local +x line agePublicKey='' inCommon=1
    for line in "${plain[@]}"; do
        [[ ${line} == "${_slhDsaPrivateKeyPrefix}"* || ${line} == "${_ed25519PrivateKeyPrefix}"* ]] && inCommon=0
        (( inCommon )) && pubLines+=("${line}")
        [[ ${line} == "${_agePublicKeyPrefix}"* ]] && agePublicKey="${line:${#_agePublicKeyPrefix}}"
    done
    eraseVars plain
    [[ -n ${agePublicKey} ]] && (( ${#pubLines[@]} > 1 )) \
        || fail "no valt public key in" path "${keyFile}"
    pubLines+=("${agePublicKey}")

    local temp="${pubFile}.new"
    printf '%s\n' "${pubLines[@]}" > "${temp}" && mv "${temp}" "${pubFile}" || fail "could not write" path "${pubFile}"
}

# ◇ Writes a copy of a valt private key that signs with an Ed25519 key, as keys made by valt 0.5 and earlier do, with a
#   new post-quantum (SLH-DSA) signing key in its place, and the copy's public key. Everything else is kept: the age
#   key, so that files encrypted to the key still decrypt and its public key still encrypts to it; and the public
#   Ed25519 key, so that signatures made with it still verify. Only the private Ed25519 key is dropped. The copy is
#   encrypted with the same passphrase, which is asked for unless already known. Needs minisign 2.0 or later.
#
# · USAGE
#
#   updateValtSigningKey keyFile newKeyFile newPubFile
#
#   keyFile    (file)    Path to the valt private key file to update; it is not changed.
#   newKeyFile (string)  Path to write the updated private key file to; it must not exist.
#   newPubFile (string)  Path to write the updated public key file to; it must not exist.

updateValtSigningKey() {
    local keyFile="$1" newKeyFile="$2" newPubFile="$3"
    _assertValtKey "${keyFile}"
    _assertKeyFileDoesNotExist "${newKeyFile}"
    _assertKeyFileDoesNotExist "${newPubFile}"
    assertMinisignSupports slh-dsa "Updating a signing key"

    # Shadow with a local, so that the passphrase goes out of scope when we return

    local rayvnTest_ValtKeyPassphrase="${rayvnTest_ValtKeyPassphrase}"
    _prepareKey "${keyFile}"
    local -a plain=() updated=() signingPublicKey=() signingPrivateKey=()
    _valtKeyLines "${keyFile}" false plain
    local +x line
    for line in "${plain[@]}"; do
        [[ ${line} == "${_slhDsaPrivateKeyPrefix}"* ]] || continue
        eraseVars plain
        fail "the key" path "${ tildePath "${keyFile}"; }" error "already has a post-quantum signing key"
    done

    # Put the new public key before the old one, and the new private key in place of the old one

    _newSigningKeyPair signingPublicKey signingPrivateKey
    local +x addedPublic=0 addedPrivate=0 signingLine
    for line in "${plain[@]}"; do
        if [[ ${line} == "${_ed25519PublicKeyPrefix}"* ]] && (( ! addedPublic )); then
            for signingLine in "${signingPublicKey[@]}"; do
                updated+=("${_slhDsaPublicKeyPrefix}${signingLine}")
            done
            updated+=('#')
            addedPublic=1
        elif [[ ${line} == "${_ed25519PrivateKeyPrefix}"* ]]; then
            if (( ! addedPrivate )); then
                for signingLine in "${signingPrivateKey[@]}"; do
                    updated+=("${_slhDsaPrivateKeyPrefix}${signingLine}")
                done
                addedPrivate=1
            fi
            continue
        fi
        updated+=("${line}")
    done
    eraseVars plain signingPrivateKey signingLine
    if (( ! addedPublic || ! addedPrivate )); then
        eraseVars updated
        fail "no Ed25519 signing key in" path "${ tildePath "${keyFile}"; }"
    fi

    printf '%s\n' "${updated[@]}" | _age --encrypt --passphrase-var rayvnTest_ValtKeyPassphrase > "${newKeyFile}" \
        || { rm -f "${newKeyFile}"; eraseVars updated; fail; }
    eraseVars updated
    chmod 600 "${newKeyFile}" 2> /dev/null
    writeValtPublicKey "${newKeyFile}" "${newPubFile}"

    # The copy must still have the public Ed25519 key, to check signatures made with it

    local oldPublic newPublic
    oldPublic="${ makeTempFile; }"
    newPublic="${ makeTempFile; }"
    _extractSigningKey "${keyFile}" pub "${oldPublic}" ed25519 &&
        _extractSigningKey "${newPubFile}" pub "${newPublic}" ed25519 &&
        cmp -s "${oldPublic}" "${newPublic}" || fail "the updated key lost the Ed25519 public key"
}

# ◇ Verifies a key updated by updateValtSigningKey against the key it was made from, by using both, as a person would
#   after the update. The updated pair must pass verifyValtKeys; a file encrypted to the previous key must decrypt with
#   the updated one, with the same passphrase; a signature made with the previous key must verify with the updated
#   private and public keys; a signature made with the updated key must be post-quantum (SLH-DSA), and verify; and the
#   updated key must not have the previous private Ed25519 key. Fails, saying which, if any does not hold. The
#   passphrase is asked for unless already known.
#
# · USAGE
#
#   verifyUpdatedValtKey keyFile newKeyFile newPubFile
#
#   keyFile    (file)  Path to the valt private key file before the update.
#   newKeyFile (file)  Path to the updated private key file.
#   newPubFile (file)  Path to the updated public key file.

verifyUpdatedValtKey() {
    require 'valt/sign'
    local keyFile="$1" newKeyFile="$2" newPubFile="$3"
    local rayvnTest_ValtKeyPassphrase="${rayvnTest_ValtKeyPassphrase}"
    _prepareKey "${keyFile}"
    verifyValtKeys "${newPubFile}" "${newKeyFile}"

    # Files encrypted to the previous key decrypt with the updated one

    local dir; dir="${ makeTempDir update-check-XXXXXX; }"
    local sample="${dir}/sample.txt" sampleText
    _setSampleText sampleText
    echo "${sampleText}" > "${sample}"
    [[ ${ recipient "${newKeyFile}"; } == "${ recipient "${keyFile}"; }" ]] ||
        fail "the updated key has a different age key"
    encrypt -R "${keyFile}" "${sample}" -o "${dir}/before.age"
    decrypt -i "${newKeyFile}" "${dir}/before.age" -o "${dir}/before.txt"
    cmp -s "${sample}" "${dir}/before.txt" || fail "a file encrypted to the previous key did not decrypt with the updated key"

    # Signatures made with the previous key verify with the updated keys

    signFile "${keyFile}" "${dir}/before.age"
    [[ -f "${dir}/before.age.${_ed25519SignatureSuffix}" ]] || fail "the previous key did not make an Ed25519 signature"
    verifyFileSignature "${newKeyFile}" "${dir}/before.age"
    verifyFileSignature "${newPubFile}" "${dir}/before.age"

    # Signatures made with the updated key are post-quantum, and verify

    encrypt -R "${newPubFile}" "${sample}" -o "${dir}/after.age"
    signFile "${newKeyFile}" "${dir}/after.age"
    local signature="${dir}/after.age.${_slhDsaSignatureSuffix}"
    [[ -f ${signature} && ${ minisignAlgorithm "${signature}"; } == 'slh-dsa' ]] ||
        fail "the updated key did not make a post-quantum (SLH-DSA) signature"
    verifyFileSignature "${newPubFile}" "${dir}/after.age"

    # Only the private Ed25519 key is gone: the rest of the key, apart from the new signing key, is the same

    local -a previousKey=()
    _signingKeyLines "${newKeyFile}" key previousKey ed25519 &&
        fail "the updated key still has the previous private Ed25519 key"
    local -a before=() after=()
    _valtKeyLinesExcept "${keyFile}" before "${_ed25519PrivateKeyPrefix}"
    _valtKeyLinesExcept "${newKeyFile}" after "${_slhDsaPublicKeyPrefix}" "${_slhDsaPrivateKeyPrefix}"
    local same=0
    if (( ${#before[@]} == ${#after[@]} )); then
        same=1
        local -i i
        for (( i = 0; i < ${#before[@]}; i++ )); do
            [[ ${before[i]} == "${after[i]}" ]] || { same=0; break; }
        done
    fi
    eraseVars before after
    (( same )) || fail "the updated key changed more than its signing key"
    rm -rf "${dir}" &> /dev/null
}

# ◇ Outputs the ID of a key file's public signing key, from its untrusted comment, followed by its algorithm (see
#   minisignAlgorithm), e.g. 'DC0E47FA730A43C0 ed25519'. Accepts a valt .pub or .key file; algorithm picks one of a key
#   that has both kinds (default: the SLH-DSA one).
#
# · USAGE
#
#   signingKeyId keyFile [algorithm]
#
#   keyFile   (file)    Path to a valt .pub or .key file.
#   algorithm (string)  Optional: slh-dsa or ed25519.

signingKeyId() {
    local publicFile; publicFile="${ makeTempFile; }"
    _extractSigningKey "$1" pub "${publicFile}" "${2:-}" || return 1
    local id; id="${ gawk '/^untrusted comment:/ { print $NF; exit }' "${publicFile}"; }"
    echo "${id} ${ minisignAlgorithm "${publicFile}"; }"
}

# ◇ Convert one or more valt key files into a recipients file. Will accept private keys; each will require passphrase input to
#   decrypt.
#
# · USAGE
#
#   newRecipientsFile recipientsFile keyFile...
#
#   recipientsFile (string)      Path to the recipients file to create.
#   keyFile        (string)...   One or more valt .pub or .key file paths.

newRecipientsFile() {
    local recipientsFile="$1"; shift
    local recipient
    (( $# )) || invalidArgs "one or more valt key files required"

    printf "%s\n\n" "# recipients" > "${recipientsFile}"
    while (( $# )); do
        [[ -n "${recipient}" ]] && echo >> "${recipientsFile}"
        recipient="${ _extractKey "$1" true "${_agePublicKeyPrefix}" 1; }"
        echo "${recipient}" >> "${recipientsFile}"
        shift
    done
}

# ◇ Extracts the public signing key from a valt key file into a temp file: the post-quantum (SLH-DSA) one, or the
#   Ed25519 one of a key made by valt 0.5 or earlier.
#
# · USAGE
#
#   publicSigningKeyToTempFile valtKeyFile resultFileRef
#
#   valtKeyFile (string)       Path to a valt .pub or .key file.
#   resultFileRef (stringRef)  Name of the variable to receive the path to the temp public signing key file.

publicSigningKeyToTempFile() {
    local -n publicSigningKeyToTempFileRef=$2
    publicSigningKeyToTempFileRef="${| _publicSigningKeyToTempFile "$1"; }"
}

# ◇ Extracts the signing key from a valt private key file into a temp file: the post-quantum (SLH-DSA) one, or the
#   Ed25519 one of a key made by valt 0.5 or earlier. The key in it is not encrypted, so it is in secure temp storage,
#   with a warning if that is not RAM backed; remove it when done. To sign, use signFile, which needs no file.
#
# · USAGE
#
#   signingKeyToTempFile valtKeyFile resultFileRef
#
#   valtKeyFile   (string)     Path to the valt private key file.
#   resultFileRef (stringRef)  Name of the variable to receive the path to the temp private signing key file.

signingKeyToTempFile() {
    local -n signingKeyToTempFileRef=$2
    signingKeyToTempFileRef="${| _signingKeyToTempFile "$1"; }"
}

# ◇ Outputs an ASCII-armored PEM-style encoding of a key file to stdout, in age's armor format: base64 in lines of
#   exactly 64 characters (but the last), which age requires.
#
# · USAGE
#
#   armorKeyFile keyFile
#
#   keyFile (string)  Path to the key file to armor.

armorKeyFile() {
    local keyFile=$1
    printf '%s\n' "${_agePemBegin}"
    base64 < "${keyFile}" | tr -d '\n' | fold -w 64 || fail # GNU base64 wraps at 76 columns, macOS's does not
    printf '\n%s\n' "${_agePemEnd}"
}

# ◇ Fail if the recipients mix post-quantum (age1pq1...) and classic age keys, which age refuses to encrypt to (the
#   file would be open to quantum computers). Recipient files are read for their recipients; others are ignored.
#
# · USAGE
#
#   assertCompatibleRecipients (-r RECIPIENT | -R PATH)...
#
#   -r RECIPIENT  A recipient (age public key).
#   -R PATH       A file of recipients, e.g. a valt .pub file.

assertCompatibleRecipients() {
    local -a recipients=() postQuantum=() classic=()
    local recipient
    while (( $# )); do
        case "$1" in
            -r | --recipient) recipients+=("$2"); shift ;;
            -R | --recipient-file) [[ -f "$2" ]] && mapfile -t -O ${#recipients[@]} recipients < <(grep -E '^(age1|ssh-)' "$2"); shift ;;
        esac
        shift
    done
    for recipient in "${recipients[@]}"; do
        if [[ ${recipient} == age1pq1* ]]; then
            postQuantum+=("${recipient}")
        else
            classic+=("${recipient:0:20}...")
        fi
    done
    (( ${#postQuantum[@]} && ${#classic[@]} )) || return 0
    fail "Cannot encrypt to both post-quantum keys (such as valt keys) and classic age keys, since the result would" nl \
         "be open to quantum computers. Classic keys: ${classic[*]}." nl \
         "Use only post-quantum keys, or --no-self to leave out your own valt key."
}

# ◇ Outputs the tag of the valt release current when this valt was built (e.g. v0.1.1), for recovery commands pinned to
#   it (nix run github:phoggy/valt/TAG#recover ...): this version, if it is a release, or for a development version
#   (e.g. 0.1.1+, as rayvn's release process marks the versions after a release) the release before it, since its own
#   commit may not be published. Outputs nothing if the version is neither.
#
# · ARGS
#
#   [pkgFile] (file)  The rayvn.pkg to read the version from (default: valt's own).

valtReleaseTag() {
    local pkgFile="${1:-${valtHome}/rayvn.pkg}"
    local version releaseDate
    version="${ gawk -F"'" '/^projectVersion=/ { print $2 }' "${pkgFile}"; }"
    releaseDate="${ gawk -F"'" '/^projectReleaseDate=/ { print $2 }' "${pkgFile}"; }"
    if [[ ${version} =~ ^[0-9]+(\.[0-9]+)*\+$ ]]; then
        echo "v${version%+}"
    elif [[ -n ${version} && ${version} != *+* && -n ${releaseDate} ]]; then
        echo "v${version}"
    fi
    return 0
}

# ◇ Output the command that runs valt here, for instructions: 'valt', or, when Nix is running it without it being
#   installed (e.g. the recovery tool), the 'nix run' command that does so again.
#
# · ARGS
#
#   [pkgFile] (file)  valt's rayvn.pkg file, in which a Nix build puts what runs it (default: that of the running valt).

valtCommand() {
    local pkgFile="${1:-${valtHome}/rayvn.pkg}" flake path options=''
    flake="${ gawk -F"'" '/^projectNixRun=/ { print $2 }' "${pkgFile}"; }"
    if [[ -n ${flake} ]]; then

        # Nix's wrapper puts the running valt on the PATH, from its store: any other is the user's own

        while IFS= read -r path; do
            [[ ${path} == /nix/store/* ]] || { flake=''; break; }
        done < <(type -aP valt)
    fi
    [[ -n ${flake} ]] || { echo 'valt'; return 0; }

    # Some installers (that for Intel Macs) leave off the features that 'nix run' needs

    command -v nix > /dev/null && ! nix eval --expr 1 > /dev/null 2>&1 &&
        options=" --extra-experimental-features 'nix-command flakes'"
    echo "nix${options} run ${flake} --"
}

# ◇ Output the command that decrypts a file, for instructions, as typed in a shell, wherever it is run: with the valt
#   that is running, even if that is not installed (see valtCommand).
#
# · ARGS
#
#   file (file)          The encrypted file.
#   [keyFile] (string)   The private key file, left out if it is the default one, or a placeholder such as KEY_FILE.
#   [signerFile] (file)  The public key file of whoever made it, if not the key's owner.

valtDecryptCommand() {
    local file="$1" keyFile="${2:-}" signerFile="${3:-}"
    local command; command="${ valtCommand; } decrypt ${ _shellPath "${file}"; }"
    if [[ -n ${keyFile} && ! ${keyFile} -ef ${ defaultValtKeyFile; } ]]; then
        if [[ -e ${keyFile} ]]; then command+=" -i ${ _shellPath "${keyFile}"; }"; else command+=" -i ${keyFile}"; fi
    fi
    [[ -n ${signerFile} ]] && command+=" --from ${ _shellPath "${signerFile}"; }"
    echo "${command}"
}

# ◇ Output the path of the default valt private key file, used when no key is specified: the defaultKeyFile setting
#   (see 'valt config'): VALT_KEY_FILE if set, else defaultKeyFile in valt.conf in the valt config directory (see
#   setDefaultValtKeyFile), else NAME.key in the valt config directory, NAME being the default key name (see
#   defaultValtKeyName in valt/settings), or valt if there is none.

defaultValtKeyFile() {
    configValue -p valt defaultKeyFile
}

# ◇ Succeeds if keyFile is the default valt private key (see defaultValtKeyFile), by whatever path either is given:
#   e.g. through a symlink, as on macOS, where /var is /private/var.
#
# · ARGS
#
#   keyFile (file)  The valt private key file.

isDefaultValtKey() {
    local defaultKey; defaultKey="${ defaultValtKeyFile; }"
    [[ $1 == "${defaultKey}" || ( -e $1 && $1 -ef ${defaultKey} ) ]]
}

# ◇ Output where the default valt private key file comes from (see defaultValtKeyFile): 'VALT_KEY_FILE', the path of
#   the valt.conf file that sets it, or 'built-in'.

defaultValtKeyFileSource() {
    case ${ configValueSource -p valt defaultKeyFile; } in
        env) echo 'VALT_KEY_FILE' ;;
        file) configDirPath -p valt "${_valtConfigFileName}" ;;
        *) echo 'built-in' ;;
    esac
}

# ◇ Set the default valt private key file, the defaultKeyFile setting in valt.conf in the valt config directory (see
#   'valt config'), or remove the setting. Fails if the file is not a valt private key.
#
# · ARGS
#
#   [keyFile] (file)  The valt private key file to use by default; omit to remove the setting.

setDefaultValtKeyFile() {
    if [[ -n ${1:-} ]]; then
        _assertValtKey "$1"
        local keyFile
        setFileVar keyFile "$1" "key file"
        setConfigValue -p valt defaultKeyFile "${keyFile}"
    else
        unsetConfigValue -p valt defaultKeyFile
    fi
}

# ◇ Ask for the passphrase of a valt private key, unless already known, so that what uses the key next does not ask
#   again: the passphrase is kept in rayvnTest_ValtKeyPassphrase, which the caller must declare local, so that it is
#   forgotten when the caller returns. It is tried on the key at once, and asked for again if wrong, up to 3 times.
#
# · ARGS
#
#   keyFile (file)  The valt private key file.
#
# · EXAMPLE
#
#   local rayvnTest_ValtKeyPassphrase="${rayvnTest_ValtKeyPassphrase}"
#   prepareValtKey "${keyFile}"   # asks once, for all of what follows
#   newSecureArchive -i "${keyFile}" ...

prepareValtKey() {
    assertFile "$1" "private key file"
    _prepareKey "$1"
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'valt/keys' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_valt_keys() {
    require 'valt/settings' 'valt/encrypt' 'valt/decrypt'  'valt/sign' 'rayvn/config' 'rayvn/prompt' 'rayvn/terminal'

    declare -grx valtProjectUrl='https://github.com/phoggy/valt'
    declare -g +x _valtFirstKeyPassphrase='' # see readNewKeyPassphraseFirst

    # bash exports a variable, even a local one, if one of that name was in valt's own environment. Use +x for each that
    # holds a passphrase, a private key or a vault's contents, so that it is never passed to the programs that valt runs
    # (an array never is).

    declare -g +x rayvnTest_ValtKeyPassphrase

    declare -grx valtPublicKeySuffix='pub'
    declare -grx valtPrivateKeySuffix='key'

    declare -grx _valtPublicKeyType='valt.pub'
    declare -grx _valtPrivateKeyType='valt.key'
    declare -grx _ageFileExtension='age'
    declare -grx _tarFileExtension='tar.xz'
    declare -grx _ageCreatedPrefix='# created: '
    declare -grx _agePublicKeyPrefix='# public key: '
    declare -grx _slhDsaPublicKeyPrefix='# [minisign2.pub] '  # post-quantum signing keys, named as minisign 2 names them
    declare -grx _slhDsaPrivateKeyPrefix='# [minisign2.key] '
    declare -grx _ed25519PublicKeyPrefix='# [minisign.pub] '   # signing keys of keys made by valt 0.5 and earlier
    declare -grx _ed25519PrivateKeyPrefix='# [minisign.key] '
    declare -grx _ageEncryptedBegin='age-encryption.org/v1'
    declare -grx _ageScriptRegex='^->[[:space:]]+scrypt[[:space:]]+[A-Za-z0-9+/]+=*[[:space:]]+[0-9]+$'
    declare -grx _agePemBegin='-----BEGIN AGE ENCRYPTED FILE-----'
    declare -grx _agePemEnd='-----END AGE ENCRYPTED FILE-----'

    local counterFile; counterFile="${ configDirPath -p 'valt' 'advice.count'; }"
    declare -grx _adviceCounterFile="${counterFile}"
    declare -g _adviceCount=0
}

# Outputs a file's full path as typed in a shell: with ~ for the home directory, and anything special escaped. Args: file

_shellPath() {
    local path="$1"
    [[ ${path} == /* ]] || path="${PWD}/${path}"
    path="${ tildePath "${path}"; }"
    if [[ ${path} == '~/'* ]]; then printf '~/%q\n' "${path#'~/'}"; else printf '%q\n' "${path}"; fi
}

_assertKeyFileDoesNotExist() {
    [[ $1 != '-' && -f $1 ]] && invalidArgs "${ tildePath "$1"; } already exists. To make another key pair, give it a name of its own with --name NAME."
}

# Creates the key files, and sets REPLY to their path without the suffixes. Args: keyName|- keyDir|-

_newValtKeys() {
    local keyName="${1:--}"
    local keyDir="${2:--}"
    [[ ${keyName} == '-' ]] && keyName="${ defaultValtKeyName || echo valt; }"

    if [[ ${keyDir} == '-' ]]; then
        # Force use of valt config dir
        keyDir="${ configDirPath -p 'valt'; }"
    else
        assertDirectory "${keyDir}"
    fi
    local keyFile="${keyDir}/${keyName}.${valtPrivateKeySuffix}"
    local publicKeyFile="${keyDir}/${keyName}.${valtPublicKeySuffix}"
    local publicSigningKeyFile="${keyDir}/${keyName}.${valtPublicKeySuffix}"
    local ageCreated
    local agePublicKey
    local agePrivateKey=()
    local valtPubKey=()
    local +x index line
    _assertKeyFileDoesNotExist "${keyFile}"
    _assertKeyFileDoesNotExist "${publicKeyFile}"
    _assertKeyFileDoesNotExist "${publicSigningKeyFile}"
    assertMinisignSupports slh-dsa "Creating a valt key"

    # Get a good passphrase first, offering advice and generated ones (see _readNewKeyPassphrase), unless it was read
    # already (see readNewKeyPassphraseFirst)

    local +x newKeyPassphrase=''
    if [[ -n ${_valtFirstKeyPassphrase} ]]; then
        newKeyPassphrase="${_valtFirstKeyPassphrase}"
        eraseVars _valtFirstKeyPassphrase
    else
        _readNewKeyPassphrase newKeyPassphrase
    fi

    # Generate the post-quantum age private key (includes public key)

    _newAgeKey agePrivateKey

    # Extract the created line and public key (hopefully future proof)

    indexOf -p "${_ageCreatedPrefix}" agePrivateKey index
    ageCreated="${agePrivateKey[index]}"
    agePrivateKey=("${agePrivateKey[@]:0:index}" "${agePrivateKey[@]:index+1}")
    indexOf -p "${_agePublicKeyPrefix}" agePrivateKey index
    line="${agePrivateKey[index]}"
    agePublicKey="${line:${#_agePublicKeyPrefix}}"

    # Generate unencrypted post-quantum (SLH-DSA) signing keys, minisign 2's default, and load them into our arrays

    local signingPublicKey=()
    local signingPrivateKey=()
    _newSigningKeyPair signingPublicKey signingPrivateKey

    # Construct the common key comments

    local commonKey
    commonKey=("${ageCreated}")
    commonKey+=('#')
    for line in "${signingPublicKey[@]}"; do
        commonKey+=("${_slhDsaPublicKeyPrefix}${line}")
    done
    commonKey+=("#")

    # Construct valt.pub

    valtPubKey=("${commonKey[@]}")
    valtPubKey+=("${agePublicKey}")

    # Construct the combined 'valt.key' plaintext lines

    local plainPrivate
    plainPrivate=("${commonKey[@]}")
    for line in "${signingPrivateKey[@]}"; do
        plainPrivate+=("${_slhDsaPrivateKeyPrefix}${line}")
    done
    plainPrivate+=('#')
    plainPrivate+=("${agePrivateKey[@]}")

    # Encrypt the private key and write the public key in a hidden directory, then put both in place, so that an interrupt
    # leaves neither: an empty key file would be taken for a key

    local newDir; _newOutputDir newDir "${keyFile}" || { eraseVars newKeyPassphrase plainPrivate; fail; }
    printf "%s\n" "${plainPrivate[@]}" | _age --encrypt --passphrase-var newKeyPassphrase > "${newDir}/key" \
        || { rm -rf "${newDir}"; eraseVars newKeyPassphrase plainPrivate; fail; }
    eraseVars newKeyPassphrase plainPrivate
    chmod 600 "${newDir}/key" 2> /dev/null
    printf '%s\n' "${valtPubKey[@]}" > "${newDir}/pub" &&
        _placeOutputs "${newDir}/key" "${keyFile}" "${newDir}/pub" "${publicKeyFile}"
    local status=$?
    rm -rf "${newDir}"
    (( status == 0 )) || fail "could not write the new key files in" path "${keyDir}"

    REPLY="${keyDir}/${keyName}"
}

# Sets REPLY to the path of a temp file holding the public signing key. Args: keyFile

_publicSigningKeyToTempFile() {
    local valtKeyFile="$1"
    local tempFile; tempFile="${ makeTempFile; }"
    _extractSigningKey "${valtKeyFile}" pub "${tempFile}" || fail "no public signing key in" path "${valtKeyFile}"
    REPLY="${tempFile}"
}

# Sets REPLY to the path of a secure temp file holding the signing key. Args: keyFile

_signingKeyToTempFile() {
    local valtKeyFile="$1"
    local dir; _signingKeyTempDir dir
    _extractSigningKey "${valtKeyFile}" key "${dir}/signing.key" || fail "no signing key in" path "${valtKeyFile}"
    REPLY="${dir}/signing.key"
}

_assignResultIfVarName() {
    [[ $1 != '?' ]] || return 0
    local -n resultRef_=$1
    resultRef_="$2"
}

_extractKey() {
    assertFile "$1"
    local keyFile="$1"
    local allowPublic=$2
    local keyPrefix="$3"
    local keyLineCount=$4
    local resultFile="${5:-}" # echo if none else write to file.
    local firstLine=1 lines=()
    local plain=()
    while read line; do
        if (( "${#line}" )); then # Ignore blank lines
            if (( firstLine )); then
                if [[ ${line} == "${_ageEncryptedBegin}" || ${line} == "${_agePemBegin}" ]]; then

                    # valt.key so decrypt and switch to reading that

                    _decryptKeyLines "${keyFile}" plain
                    for line in "${plain[@]}"; do
                        if [[ ${line} == "${keyPrefix}"* ]]; then
                            lines+=( "${line:${#keyPrefix}}" )
                            (( --keyLineCount )) || break
                        fi
                    done
                    eraseVars plain
                    break;

                elif [[ ${allowPublic} == true ]]; then

                    # valt.pub is allowed, so continue processing lines.
                    # If we're looking for the age public key we need to
                    # switch the key prefix

                    [[ ${keyPrefix} == "${_agePublicKeyPrefix}" ]] && keyPrefix='age1'

                    if [[ ${line} == "${keyPrefix}"* ]]; then
                        if [[ "${keyPrefix}" == '#'* ]]; then
                            lines+=( "${line:${#keyPrefix}}" )
                        else
                            lines+=( "${line}" )
                        fi
                        (( --keyLineCount )) || break
                    fi
                    firstLine=0
                else
                    fail "requires key type '${valtPrivateKeySuffix}'"
                fi
            else
                if [[ ${line} == "${keyPrefix}"* ]]; then
                    if [[ "${keyPrefix}" == '#'* ]]; then
                        lines+=( "${line:${#keyPrefix}}" )
                    else
                        lines+=( "${line}" )
                    fi
                    (( --keyLineCount )) || break
                fi
            fi
        fi
    done < <( cat "${keyFile}" )

    # Write the lines to the result file or to stdout

    if [[ -n "${resultFile}" ]]; then
        printf '%s\n' "${lines[@]}" > "${resultFile}" || fail
    else
        printf '%s\n' "${lines[@]}"
    fi
}

# Generates an unencrypted post-quantum (SLH-DSA) minisign key pair, minisign 2's default, setting the named arrays to
# the lines of its public and private key files. Args: publicLinesRef privateLinesRef

_newSigningKeyPair() {
    local -n publicRef_=$1
    local -n privateRef_=$2
    local dir_; dir_="${ makeTempDir; }" || fail
    local publicFile="${dir_}/signing.pub"

    # The private key goes to a pipe, so that it is never in a file. (-f, as minisign takes the pipe for an existing one.)

    mapfile -t privateRef_ < <( minisign -G -f -W -p "${publicFile}" -s /dev/fd/3 3>&1 > /dev/null )
    wait $! || fail "minisign could not make a key"
    (( ${#privateRef_[@]} == 2 )) || fail "minisign did not make a key as expected"
    [[ ${ minisignAlgorithm "${publicFile}"; } == 'slh-dsa' ]] || fail "minisign did not make an SLH-DSA key"
    mapfile -t publicRef_ < "${publicFile}" || fail
    rm "${publicFile}" &> /dev/null
}

# Sets the named array to the lines of a new post-quantum age key, failing unless it has all the lines that a valt key
# needs. Args: linesRef

_newAgeKey() {
    local -n linesRef_=$1
    local +x key_ prefix_ index_
    local errors_; errors_="${ makeTempFile; }" # age-keygen also writes the public key here
    if ! captureSecret key_ age-keygen -pq 2> "${errors_}"; then
        fail "age-keygen could not make a post-quantum key, which needs age 1.3 or later:" nl \
             literal "${ head -n 3 "${errors_}"; }"
    fi
    mapfile -t linesRef_ < <(printf '%s\n' "${key_}")
    eraseVars key_
    for prefix_ in "${_ageCreatedPrefix}" "${_agePublicKeyPrefix}age1" 'AGE-SECRET-KEY-'; do
        if ! indexOf -p "${prefix_}" "$1" index_; then
            eraseVars "$1"
            fail "age-keygen did not make a key as expected: no line starts with" literal "'${prefix_}'"
        fi
    done
}

# Makes secure temp storage for an unencrypted signing key, setting the named var to its path, and warns if it is not
# RAM backed (see makeSecureTempDir). Args: dirRef

_signingKeyTempDir() {
    local isRam_
    makeSecureTempDir "$1" isRam_ 8
    (( isRam_ )) && return 0
    local shortage_; shortage_="${ secureTempShortage 8; }"
    warn "Could not create secure RAM backed temp storage${shortage_:+ (${shortage_})}: the signing key, which is not encrypted," nl \
        "  is on disk while it is used. It is deleted after that, but deleted files may still be recoverable."
    showSecureTempAdvice 8
}

# Sets the named array to the decrypted lines of a valt private key file. The caller should erase the array (eraseVars)
# when done. Args: keyFile linesRef

_decryptKeyLines() {
    local keyFile="$1"
    local -n linesRef_=$2
    local +x plain_

    captureSecret plain_ _age --decrypt --passphrase-for "${keyFile}" < "${keyFile}" || fail
    mapfile -t linesRef_ < <(printf '%s\n' "${plain_}")
    eraseVars plain_
}

# Sets the named array to the lines of a valt key file: decrypted for a private key, as they are for a public key, which
# is allowed only if allowPublic is true. The caller should erase the array (eraseVars) when done with a private key.
# Args: keyFile allowPublic linesRef

_valtKeyLines() {
    local keyFile="$1" allowPublic=$2
    local -n linesRef_=$3
    local first; first="${ gawk 'NF { print; exit }' < "${keyFile}"; }" # <: a name with = is not a file to gawk
    if [[ ${first} == "${_ageEncryptedBegin}" || ${first} == "${_agePemBegin}" ]]; then
        _decryptKeyLines "${keyFile}" "$3"
    elif [[ ${allowPublic} == true ]]; then
        mapfile -t linesRef_ < "${keyFile}"
    else
        fail "requires key type '${valtPrivateKeySuffix}'"
    fi
}

# Sets the named array to the decrypted lines of a valt private key file, without those starting with any of the given
# prefixes, nor bare '#' separator lines. The caller should erase the array (eraseVars) when done.
# Args: keyFile linesRef prefix...

_valtKeyLinesExcept() {
    local keyFile="$1"
    local -n linesRef_=$2
    shift 2
    local -a plain=()
    _valtKeyLines "${keyFile}" false plain
    linesRef_=()
    local +x line prefix keep
    for line in "${plain[@]}"; do
        [[ ${line} == '#' ]] && continue
        keep=1
        for prefix in "$@"; do
            [[ ${line} == "${prefix}"* ]] && { keep=0; break; }
        done
        (( keep )) && linesRef_+=("${line}")
    done
    eraseVars plain line
}

# Writes a signing key of a valt key file to resultFile, as a minisign key file: the public one (kind 'pub', from a .pub
# or .key file) or the private one (kind 'key', from a .key file); of the given algorithm (see minisignAlgorithm), or
# else the SLH-DSA one if there is one, otherwise the Ed25519 one. Returns 1 if there is none.
# Args: keyFile kind resultFile [algorithm]

_extractSigningKey() {
    local resultFile="$3"
    local -a lines_=()
    _signingKeyLines "$1" "$2" lines_ "${4:-}" || return 1
    printf '%s\n' "${lines_[@]}" > "${resultFile}" || fail
    eraseVars lines_
}

# Sets the named array to the two lines of that minisign key file instead (see _extractSigningKey), so that a private
# one need not be written to a file. The caller should erase the array (eraseVars) when done with a private key. Returns
# 1 if there is none. Args: keyFile kind linesRef [algorithm]

_signingKeyLines() {
    local keyFile="$1" kind="$2" algorithm="${4:-}"
    local -n linesRef_=$3
    local allowPublic=true slhDsaPrefix="${_slhDsaPublicKeyPrefix}" ed25519Prefix="${_ed25519PublicKeyPrefix}"
    if [[ ${kind} == "${valtPrivateKeySuffix}" ]]; then
        allowPublic=false slhDsaPrefix="${_slhDsaPrivateKeyPrefix}" ed25519Prefix="${_ed25519PrivateKeyPrefix}"
    fi
    local -a prefixes=()
    case ${algorithm} in
        slh-dsa) prefixes=("${slhDsaPrefix}") ;;
        ed25519) prefixes=("${ed25519Prefix}") ;;
        '') prefixes=("${slhDsaPrefix}" "${ed25519Prefix}") ;;
        *) fail "unknown signature algorithm: ${algorithm}" ;;
    esac

    local -a plain=() lines=()
    _valtKeyLines "${keyFile}" ${allowPublic} plain
    local +x prefix line
    for prefix in "${prefixes[@]}"; do
        for line in "${plain[@]}"; do
            [[ ${line} == "${prefix}"* ]] && lines+=("${line:${#prefix}}")
        done
        (( ${#lines[@]} )) && break
    done
    eraseVars plain
    local found=1
    if (( ${#lines[@]} == 2 )); then
        linesRef_=("${lines[@]}")
        found=0
    fi
    eraseVars lines line
    return ${found}
}

# Asks for the passphrase of a key, unless already known (in rayvnTest_ValtKeyPassphrase, which callers make local), so
# that operations using the key more than once ask only once. The passphrase is tried on the key at once, and asked for
# again if it is wrong, up to 3 times, rather than failing later at the first typo.

_prepareKey() {
    local keyFile="$1"
    [[ -n ${rayvnTest_ValtKeyPassphrase} ]] && return 0
    local shownPath; shownPath="${ tildePath "${keyFile}"; }"
    local prompt; prompt="${ show "Enter passphrase for" path "${shownPath}"; }"
    local -i attempt passFd
    local message
    for (( attempt = 1; attempt <= 3; attempt++ )); do
        readPassword "${prompt}" rayvnTest_ValtKeyPassphrase || fail
        cursorUpOneAndEraseLine
        [[ -n ${rayvnTest_ValtKeyPassphrase} ]] || fail "cancelled"

        # age itself, not _age: that fails on a wrong passphrase, writing to the terminal, where this cannot see it

        exec {passFd}< <(printf '%s' "${rayvnTest_ValtKeyPassphrase}")
        if message="${ AGE_PASSPHRASE_FD="${passFd}" _runAge --decrypt -j batchpass < "${keyFile}" 2>&1 > /dev/null; }"; then
            exec {passFd}<&-
            return 0
        fi
        exec {passFd}<&-
        [[ ${message} == *"incorrect passphrase"* ]] || fail "could not unlock" path "${shownPath}" glue ":" "${message}"
        rayvnTest_ValtKeyPassphrase=''
        (( attempt < 3 )) && show warning "Incorrect passphrase; try again."
    done
    fail "incorrect passphrase for" path "${shownPath}"
}

_assertValtKey() {
    local key="$1"
    local type; type="${ keyType "${key}"; }"
    [[ ${type} == key ]] || invalidArgs "${key} is not a valt key"
}

_addRecipientFromKey() {
    assertFile "$1"
    local keyFile="$1"
    local -n argsArrayRef_="$2"
    local -n hasRecipientRef_="$3"
    local recipient; recipient="${ recipient "${keyFile}"; }"
    _hasRecipientValue "${recipient}" "${argsArrayRef_[@]}" || argsArrayRef_+=( '-r' "${recipient}" )
    hasRecipientRef_=1
}

_addRecipient() {
    [[ ${1:0:3} == 'age' ]] || fail "not a recipient: $1"
    local recipient; recipient="$1"
    local -n argsArrayRef_="$2"
    local -n hasRecipientRef_="$3"
    _hasRecipientValue "${recipient}" "${argsArrayRef_[@]}" || argsArrayRef_+=( '-r' "${recipient}" )
    hasRecipientRef_=1
}

# Succeeds if recipient is already in the args (as '-r RECIPIENT'), so that it is not added twice: age warns about
# a duplicate recipient, which fails the command. Args: recipient args...

_hasRecipientValue() {
    local recipient="$1"; shift
    while (( $# )); do
        [[ $1 == '-r' && $2 == "${recipient}" ]] && return 0
        shift
    done
    return 1
}


# Sets the named var to the passphrase for a new key, asking for it (twice) until it is strong and confirmed (unless
# allowWeakKeyPassphrase is set, when it need only be confirmed). Unless skipKeyPassphraseAdvice is set, the advice is
# shown the first times (never if brief, the optional second arg, is 1: the question is then always asked; the optional
# third is the seconds each question waits, by default the prompt's own), then the
# choice of needing a new strong passphrase or already having one: if new, or with no answer, generated ones are
# offered to choose from, as they are again whenever the one entered is rejected. With rayvnTest_ValtKeyPassphrase
# set, that is the passphrase rather than one entered (checked only if rayvnTest_CheckKeyPassphraseStrength is set): the
# advice is still shown, but the question is not, the answer taken as already having one.

_readNewKeyPassphrase() {
    local -n resultRef_=$1
    local brief=${2:-0} timeout=${3:-}
    local -i offerGenerated=0 adviceShown=0
    local choiceIndex
    if (( ! skipKeyPassphraseAdvice )); then
        _readAdviceCount
        if (( brief || _adviceCount <= 1 )); then
            (( brief )) || _showPrivateKeyPassphraseAdvice
            adviceShown=1
            if [[ -z ${rayvnTest_ValtKeyPassphrase} ]]; then # a test passphrase: take the answer as yes
                local -a passphraseChoices=("I need a new strong passphrase: show me some to choose from"
                                            "I already have a strong, memorable passphrase")
                choiceIndex=0
                choose "A passphrase for your new key:" passphraseChoices choiceIndex false 0 0 0 "${timeout}"
                case $? in
                    0) (( choiceIndex == 0 )) && offerGenerated=1 ;;
                    124) offerGenerated=1 ;; # timed out: take it as no, and offer some
                    *) bye ;;                # cancelled
                esac
            fi
        fi
    fi

    if [[ -n ${rayvnTest_ValtKeyPassphrase} ]]; then
        resultRef_="${rayvnTest_ValtKeyPassphrase}"
        (( rayvnTest_CheckKeyPassphraseStrength && ! allowWeakKeyPassphrase )) && _assertPassphraseStrength resultRef_
        return 0
    fi

    local strengthUseCase='file'
    (( allowWeakKeyPassphrase )) && strengthUseCase=''
    local prompt='Passphrase for the new key'
    local confirmPrompt; confirmPrompt="${ padString "Confirm" ${#prompt} before; }"
    local +x first_ second_ status rejected=''
    while true; do
        if (( offerGenerated )); then
            _chooseGeneratedPassphrase "${rejected}"
            offerGenerated=0 rejected=''
        fi
        readPassword "${prompt}" first_ "${strengthUseCase}" '' "${timeout}"; status=$?
        case ${status} in
            0) ;;
            1) rejected="That passphrase is not safe enough to protect a private key; choose another, e.g. one of these."
               show nl "${rejected}"
               offerGenerated=1
               continue ;;
            *) bye "Cancelled; no key was created." ;;
        esac
        [[ -n ${first_} ]] || bye "Cancelled; no key was created."
        readPassword "${confirmPrompt}" second_ '' '' "${timeout}" || bye "Cancelled; no key was created."
        [[ -n ${second_} ]] || bye "Cancelled; no key was created."
        if [[ ${first_} != "${second_}" ]]; then
            show nl "The two entries do not match; enter it again." nl
            continue
        fi
        break
    done
    resultRef_="${first_}"
    eraseVars first_ second_
    (( adviceShown )) && _setAdviceCount 2
    show nl "Good." primary italic "Keep this passphrase someplace secure!" nl
}

# ◇ Read the passphrase for the next key newValtKeys makes, before it is made, so that other questions (e.g. the key's
#   name) can come after it: newValtKeys then uses it rather than asking. It is asked for as newValtKeys would (the
#   advice, the question whether you already have a strong passphrase, generated ones to choose from, and the strength
#   check), but with brief, only the question, not the advice: for when the guide has been shown.
#
# · ARGS
#
#   brief (bool)    Optional: 1 to leave out the advice (default: 0).
#   timeout (int)   Optional seconds each question waits for a key press (default: the prompts' own).

readNewKeyPassphraseFirst() {
    local brief=${1:-0} timeout=${2:-}
    declare -g +x _valtFirstKeyPassphrase=''
    _readNewKeyPassphrase _valtFirstKeyPassphrase ${brief} "${timeout}"
}

# Shows passphrases generated by valt to choose one of, after why if one entered was rejected (the optional arg), on
# the terminal's alternate screen, so that they never go into its scrollback. Asks whether the user has chosen one and
# recorded it, and once they have, puts the screen back as it was, without the list, for them to type it from their
# record, which checks it. As many as fit, up to 32, in columns. New ones if asked for; a cancel, or no answer in
# 5 minutes (time to record one), cancels making the key.

_chooseGeneratedPassphrase() {
    local reason="${1:-}"
    local -a phrases=() choices=("Yes, it's in my password manager" "Yes, I've written it down for now"
                                 "Show me different ones" "Cancel")
    local +x phrase line i choiceIndex status rows=50 cols=100 width perRow count
    while true; do
        phrases=() width=0
        for (( i = 0; i < 32; i++ )); do
            generatePassphrase phrase
            phrases+=("${phrase}")
            (( ${#phrase} > width )) && width=${#phrase}
        done
        (( isInteractive )) && terminalSize rows cols
        perRow=$(( (cols - 2) / (width + 4) ))
        (( perRow < 1 )) && perRow=1
        count=$(( perRow * (rows - 16) )) # below it, the question and its choices
        (( count > 32 )) && count=32
        (( count < perRow )) && count=${perRow}

        enterAlternateScreen
        [[ -n ${reason} ]] && show nl "${reason}"
        show nl "Here are some randomly generated passphrases. Choose one you find memorable, and use it exactly as" \
                "shown:" nl
        line=''
        for (( i = 0; i < count; i++ )); do
            printf -v phrase '%-*s' $(( width + 2 )) "${phrases[i]}" # not ${ }, which bash may keep in a file on disk
            line+="  ${phrase}"
            if (( (i + 1) % perRow == 0 || i == count - 1 )); then
                show bold cyan literal "${line}"
                line=''
            fi
        done
        show nl "Record it before going on: in your password manager, or on paper for now. This list is then cleared," nl \
                "and you'll type the passphrase from your record."
        echo
        choiceIndex=3
        choose "Have you chosen one and recorded it?" choices choiceIndex false 0 0 0 300; status=$?
        leaveAlternateScreen
        phrases=() phrase='' line=''
        (( status == 0 )) || bye "Cancelled; no key was created."
        case ${choiceIndex} in
            0) show nl "Good. Type it below, from your password manager." nl; return 0 ;;
            1) show nl "Good. Type it below, from what you wrote." nl \
                       "Once the passphrase is kept where it belongs, on your paper key or somewhere its notes point to," nl \
                       "destroy that paper." nl
               return 0 ;;
            2) reason='' ;;
            *) bye "Cancelled; no key was created." ;;
        esac
    done
}

_showPrivateKeyPassphraseAdvice() {
    echo "Normally you will need only a single key pair for all your file encryption needs. Your new private key will itself"
    show "be encrypted, so it can be stored anywhere: the passphrase you enter here will be" italic "required" "to use it. You'll be"
    echo "asked for it twice."
    echo
    show "Use a passphrase of several" italic "random" "words rather than a password: it is far easier to remember, and much harder"
    echo "to crack. People are poor at picking words at random, so let valt pick them: choose 'I need a new strong"
    show "passphrase' below and it will show you some to choose from (or run" bold blue "valt passphrase" "at any time)."
    echo
    echo "Since human memory is fallible, keep a record of the passphrase: on the paper key valt makes for your key or, more"
    show "securely, somewhere its notes point to. If the passphrase is lost, so is" bold "everything" "encrypted with this key."
    echo
    show "For more about keys, passphrases and the paper key, run" bold blue "valt guide" glue "."
    echo
}

_readAdviceCount() {
    if [[ -e ${_adviceCounterFile} ]]; then
        _adviceCount="${ cat "${_adviceCounterFile}"; }"
    fi
}

_setAdviceCount() {
    _adviceCount=$1
    _writeAdviceCount
}

_writeAdviceCount() {
    echo "${_adviceCount}" > "${_adviceCounterFile}"
}

_setSampleText() {
    local -n resultVarRef="$1"
    if [[ -z ${resultVarRef} ]]; then
        IFS='' read -d '' -r resultVarRef <<- EOF

	        But the Raven, sitting lonely on the placid bust, spoke only
	    That one word, as if his soul in that one word he did outpour.
	        Nothing farther then he uttered—not a feather then he fluttered—
	        Till I scarcely more than muttered “Other friends have flown before—
	    On the morrow he will leave me, as my Hopes have flown before.”
	                     Then the bird said “Nevermore.”

	EOF
    fi
}


#!/usr/bin/env bash

# Secure archives.
# Use via: require 'valt/archive'

#@notes
# ## Secure Archives
#
# A secure archive (a `.valt` file) holds any number of files and directories, encrypted with age to one or more
# recipients and signed with minisign. Encryption keeps the contents private; the signatures prove who made it and that
# nothing has changed since. So an archive can be stored somewhere less trusted, such as cloud storage or a shared NAS;
# corruption or tampering is detected with confidence; and it gives a provenance chain, e.g. for legal or financial
# documents.
#
# It is a tar file. The files are packed in a payload, which is signed, then encrypted together with the signature, a
# signed manifest (see Manifests below), the public keys and a README; the encrypted file is signed again, and kept next
# to its signature, the public keys and a README with instructions for anyone opening it:
#
#     backup-2026-05-28_23.14_PDT.valt
#     │
#     ├── encrypted.tar.xz.age
#     │   ├── payload.tar
#     │   ├── payload.tar.minisig2
#     │   ├── manifest.json
#     │   ├── manifest.json.minisig2
#     │   ├── minisign2.pub
#     │   ├── age.pub
#     │   └── README.txt
#     ├── encrypted.tar.xz.age.minisig2
#     ├── minisign2.pub
#     ├── age.pub
#     └── README.txt
#
# The signature inside the encryption means there is always a valid payload signature to check, even if the outer one is
# missing or has been tampered with.
#
# The signature files and public signing key are named as minisign names them, so that the commands in the README
# work as they are: as above for a post-quantum (SLH-DSA) key, which needs minisign 2.0 or later, and with `.minisig`
# and `minisign.pub` for a key made by valt 0.5 or earlier, which signs with an Ed25519 key, as its archives do.
#
# The unencrypted parts can be shared publicly, as a separate *public companion* (`.valt.pub`), which shows who made the
# archive and lets anyone check its outer signature without being able to open it:
#
#     backup-2026-05-28_23.14_PDT.valt.pub
#     │
#     ├── encrypted.tar.xz.age.minisig2
#     ├── minisign2.pub
#     ├── age.pub
#     └── README.txt
#
# `valt archive create` makes both; a missing public companion can be recreated from the archive (extractPublicArchive).
#
# Opening an archive needs only tar, age and minisign, as its README explains; `valt decrypt` (or `valt archive
# extract`) verifies both signatures and extracts it in one step, and `valt archive verify` checks it without
# extracting.
#
# ### Manifests
#
# Every archive has a manifest (`manifest.json`, inside the encryption and signed) saying what it is, with the valt and
# archive format versions it was made with; by default, a valt secure archive:
#
#     { "kind": "valt secure archive", "tool": "valt", "version": "0.3.0", "valtVersion": "0.3.0", "archiveVersion": "1.0" }
#
# An archive made by another program can give its own, saying what it is and how to restore it (valt adds the
# versions), e.g. a backup that is restored by importing it into a service, not by extracting its unencrypted export.
# For example, from a program named notekeeper:
#
#     {
#       "kind": "notekeeper backup",
#       "tool": "notekeeper",
#       "version": "1.2.0",
#       "extract": "discouraged",
#       "restore": {
#         "args": ["restore", "{archive}", "-i", "{identity}"],
#         "nix": "github:alex/notekeeper/v1.2.0#restore",
#         "brew": "alex/tap/notekeeper"
#       }
#     }
#
# Before extracting, `valt decrypt` says what the archive is and offers to restore it with the program, in whichever
# ways this computer can: the program if it is installed, Nix (running the pinned release without installing it), or
# Homebrew (installing it first). It extracts the files only if asked to (`--extract`), and warns when the manifest
# discourages it. Like the rest of the archive, a manifest is only accepted when signed by the key that decrypts it, or
# the one given with `--from`. The manifest chooses the program and its arguments, so the command is always shown before it
# is run, and, for an archive someone else made, only run if the user then says yes. The archive's README gives the same
# commands. So that what is shown is what is run, the tool, args, nix and brew must be printable ASCII.
#
# ### Included files
#
# Archives made with valt 0.3.6's `archive create --include` can include other encrypted files, still encrypted
# (`.valt` archives, and `.age` files with their signatures), under `included/` in the payload, each perhaps with a
# note beside it (`FILE.note`) saying how to recover from it. valt no longer makes them: back such files up with
# `valt backup` and a backup source instead (see Backup sources in valt/source). When it extracts one, `valt decrypt`
# still shows the included files and their notes (see showIncludedFiles).
#@end

# ◇ Create an encrypted, signed archive from one or more files, directories and archives. The archive file path is written to
#   standard output. Also creates the public version of the archive (same path plus ".pub" suffix) unless --no-public. If
#   there is no RAM-backed storage to work in, asks whether to use the disk, and fails if not. See Secure Archives below
#   for details.
#
# · USAGE
#
#   newSecureArchive ([-C DIR] INPUT...) -i PATH (-r RECIPIENT | -R PATH)... [-f] [-n NAME] [-z ZONE] [-u TEXT] [-o DIR]
#                    [-m PATH] [--no-mac-metadata] [--no-public]
#
#   -i, --identity PATH        The valt private key file used to sign the archive.
#   -r, --recipient RECIPIENT  Encrypt to the specified RECIPIENT. See the recipient() function in 'valt/keys'.
#   -R, --recipient-file PATH  Encrypt to one or more recipients. PATH can be a valt key or contain a list of recipients (see the
#                              newRecipientsFile() function in 'valt/keys'). Valt private key files require passphrase input
#                              for decryption. Can be repeated.
#   -f, --force                Overwrite any existing output file (default: fail).
#   -n, --name NAME            The start of the archive's file name, before the timestamp (default: your user name).
#   -z, --zone ZONE            The time zone for the timestamp in the name: 'local' (the system time zone), 'UTC', or a
#                              zone name such as 'America/Los_Angeles' (default: local).
#   -u, --user-text TEXT       User text to include in readme. Can contain '\n'.
#   -o, --output-dir DIR       Specify the archive destination directory path (default: ${PWD}).
#   -m, --manifest PATH        A manifest (JSON) saying what the archive is and how to restore it, for an archive made
#                              by another program (default: one saying that it is a valt secure archive). See
#                              Manifests below.
#   --no-mac-metadata          Do not keep the macOS metadata (extended attributes such as Finder tags, ACLs and file
#                              flags) of the INPUT files. It is kept by default, but only macOS tar restores it; other
#                              tars may warn about it. Metadata is never kept for the archive's own files.
#   --no-public                Do not create the public companion (ARCHIVE.pub).
#   -C DIR                     Change to the specified directory before processing the remaining relative INPUT paths.
#   INPUT...                   File, directory or @<archive> paths to add. An '@' prefixed file path is treated as a tar archive
#                              whose contents should be extracted and added.
#
# · EXAMPLE
#
#   newSecureArchive project/ -i my.key -R bob.pub                          # USER-TIMESTAMP.valt in ${PWD}
#   newSecureArchive project/ -i my.key -R bob.pub -n backup -o ~/backups   # backup-TIMESTAMP.valt in ~/backups
#   newSecureArchive -C ~/dev projectX foo.txt -i my.key -R bob.pub         # both inputs are in ~/dev
#   newSecureArchive -C ~/dev projectX -C ~/docs notes.txt -i my.key -R bob.pub   # each -C applies to the inputs after it

newSecureArchive() {
    local privateKey=
    local tarArgs=()
    local encryptArgs=()     # -r RECIPIENT for each
    local recipientFiles=()  # the file each was read from, or empty
    local inputPaths=()
    local hasRecipient=0
    local timestamp=

    # Options
    local destDir="${PWD}"
    local name; name="${ _archiveUser; }"
    local timeZoneName='local'
    local force=0
    local userReadmeText
    local currentDir="${PWD}"
    local stripMetadata=0
    local createPublic=1
    local manifestFile=''
    local -a recipientArgs

    # Parse options

    while (( $# > 0 )); do
        case "$1" in
            -i | --identity) shift; _assertValtKey "$1"; privateKey="$1" ;;
            -R | --recipient-file) shift; recipientArgs=()
                                    _addRecipientFromKey "$1" recipientArgs hasRecipient
                                    encryptArgs+=("${recipientArgs[@]}"); recipientFiles+=("$1") ;;
            -r | --recipient) shift; recipientArgs=()
                               _addRecipient "$1" recipientArgs hasRecipient
                               encryptArgs+=("${recipientArgs[@]}"); recipientFiles+=('') ;;
            -f | --force) force=1 ;;
            -n | --name) shift; assertValidFileName "$1"; name="$1" ;;
            -z | --zone) shift; timeZoneName="$1" ;;
            -u | --user-text) shift; userReadmeText="$1" ;;
            -o | --output-dir) shift; assertDirectory "$1"; destDir="$1" ;;
            -m | --manifest) shift; _assertArchiveManifest "$1"; manifestFile="$1" ;;
            --no-mac-metadata) stripMetadata=1 ;;
            --no-public) createPublic=0 ;;
            -C ) shift; tarArgs+=(-C "$1"); [[ "$1" == /* ]] && currentDir="$1" || currentDir="${PWD}/$1" ;;
            *) tarArgs+=("$1"); [[ "$1" == /* ]] && inputPaths+=("$1") || inputPaths+=("${currentDir}/$1") ;;
        esac
        shift
    done

    timestamp="${ timeStamp "${timeZoneName}"; }"
    name+="-${timestamp}"

    # Make sure we have required args

    [[ -n "${privateKey}" ]] || invalidArgs "signing identity file required"
    (( hasRecipient )) || invalidArgs "one or more recipients required"
    assertCompatibleRecipients "${encryptArgs[@]}"

    # What was read from each file is used, except from this key's own: that is checked once the key is unlocked

    local ownFile="${privateKey%."${valtPrivateKeySuffix}"}.${valtPublicKeySuffix}" i
    for (( i = 0; i < ${#recipientFiles[@]}; i++ )); do
        [[ -n ${recipientFiles[i]} ]] || continue
        [[ ${recipientFiles[i]} == "${ownFile}" || ${recipientFiles[i]} -ef ${ownFile} ]] || continue
        encryptArgs[i * 2]='-R'
        encryptArgs[i * 2 + 1]="${recipientFiles[i]}"
    done
    (( ${#inputPaths[@]} )) || invalidArgs "one or more files required"

    # Check output file conflict. With --force, an existing file is replaced only once the new one is complete.

    local archiveName="${name}.valt"
    local archivePubName="${archiveName}.pub"
    local archiveFile="${destDir}/${archiveName}"
    local archivePubFile="${destDir}/${archivePubName}"

    if (( createPublic )); then
        _checkOutputConflict ${force} "${archiveFile}" "${archivePubFile}"
    else
        _checkOutputConflict ${force} "${archiveFile}"
    fi

    # Create secure work dir sized to hold payload.tar + encrypted.tar simultaneously (2× input)

    local inputSizeMb; inputSizeMb=${ du -sm "${inputPaths[@]}" 2> /dev/null | gawk '{sum += $1} END {print int(sum) + 1}'; }
    local workDir isRamBacked workSizeMb=$(( inputSizeMb * 2 + 64 ))
    makeSecureTempDir workDir isRamBacked ${workSizeMb}
    if (( ! isRamBacked )); then
        local choice shortage; shortage="${ secureTempShortage ${workSizeMb}; }"
        warn "Could not create secure RAM backed temp storage${shortage:+ (${shortage})}."
        show "   On disk temporary files will be deleted on exit, but this is not quite as secure as RAM." >&${ttyFd}
        showSecureTempAdvice ${workSizeMb}
        echo >&${ttyFd}
        confirm "Do you want to continue?" no yes choice || fail "stopped: no archive was made"
        (( choice == 1 )) || fail "stopped: no archive was made"
    fi

    # Since we will do multiple operations that require decrypting the private key, prepare for it once. Shadow with a local
    # variable so that it will go out of scope when we exit.

    local rayvnTest_ValtKeyPassphrase="${rayvnTest_ValtKeyPassphrase}"
    _prepareKey "${privateKey}"
    useOwnRecipient "${privateKey}" encryptArgs

    # Create the age.pub file

    recipient "${privateKey}" > "${workDir}/${_archiveAgePubName}" || fail

    # Create the minisign2.pub file (minisign.pub for an Ed25519 key), naming the signature files to match

    local tempFile
    publicSigningKeyToTempFile "${privateKey}" tempFile || fail
    assertFile "${tempFile}"
    _useArchiveSignatures "${ minisignAlgorithm "${tempFile}"; }"
    mv "${tempFile}" "${workDir}/${_archiveSigPubName}" || fail

    # Write the manifest and sign it: the one given, or a default saying that this is a valt secure archive, either way
    # with the valt and archive format versions it was made with

    local valtVersion; valtVersion=${ gawk -F"'" '/^projectVersion=/{print $2}' "${valtHome}/rayvn.pkg"; }
    local versions='{valtVersion: $valtVersion, archiveVersion: $archiveVersion}'
    if [[ -n ${manifestFile} ]]; then
        jq --arg valtVersion "${valtVersion}" --arg archiveVersion "${_archiveVersion}" ". + ${versions}" \
           "${manifestFile}" > "${workDir}/${_archiveManifestName}" || fail
    else
        jq -n --arg valtVersion "${valtVersion}" --arg archiveVersion "${_archiveVersion}" \
           "{kind: \"valt secure archive\", tool: \"valt\", version: \$valtVersion} + ${versions}" \
           > "${workDir}/${_archiveManifestName}" || fail
    fi
    signFile "${privateKey}" "${workDir}/${_archiveManifestName}" || fail

    # Create the private README file

    _privateReadMe "${workDir}/${_archiveReadMeName}" "${archiveName}" "${userReadmeText}" "${timestamp}" \
                   "${manifestFile}"

    # Create the payload file and sign it

    _tarCreate ${stripMetadata} "${tarArgs[@]}" > "${workDir}/${_archivePayloadName}" || fail
    signFile "${privateKey}" "${workDir}/${_archivePayloadName}" || fail

    # Create the encrypted tar and sign it

    _tarCreate 1 -C "${workDir}" "${_archiveEncryptedFiles[@]}" | encrypt "${encryptArgs[@]}" -o "${workDir}/${_archiveEncryptedName}"
    [[ "${PIPESTATUS[*]}" == '0 0' ]] || fail "could not encrypt the archive"
    signFile "${privateKey}" "${workDir}/${_archiveEncryptedName}" || fail

    # Remove the payload files so we only have the encrypted forms

    rm -f "${workDir}/${_archivePayloadName}" "${workDir}/${_archivePayloadSigName}" "${workDir}/${_archiveManifestName}" \
          "${workDir}/${_archiveManifestSigName}" || fail

    # Create the public README file (overwrites the private one already in the encrypted tar)

    _publicReadMe "${workDir}/${_archiveReadMeName}" "${archiveName}" "${userReadmeText}" "${timestamp}" "${manifestFile}"

    # Create the archive files, and put them in place only once both are complete; an interrupt waits until both are

    local outputDir; _newOutputDir outputDir "${archiveFile}" || fail
    _tarCreate 1 -C "${workDir}" "${_archiveFiles[@]}" > "${outputDir}/${archiveName}" &&
        { (( ! createPublic )) || _tarCreate 1 -C "${workDir}" "${_archivePubFiles[@]}" > "${outputDir}/${archivePubName}"; } &&
        (
            trap '' INT TERM HUP
            local previous="${outputDir}/previous"
            if [[ -e ${archiveFile} || -L ${archiveFile} ]]; then
                _recordReplacing "${previous}"
                mv -f "${archiveFile}" "${previous}" || exit 1
            fi
            mv -f "${outputDir}/${archiveName}" "${archiveFile}" &&
                { (( ! createPublic )) || mv -f "${outputDir}/${archivePubName}" "${archivePubFile}"; } && exit 0
            rm -f "${archiveFile}"
            [[ -e ${previous} || -L ${previous} ]] && mv -f "${previous}" "${archiveFile}"
            exit 1
        )
    local status=$?
    rm -rf "${outputDir}"
    if (( status )); then
        (( createPublic )) && fail "could not write" path "${archiveFile}" error "and its public companion"
        fail "could not write" path "${archiveFile}"
    fi

    # Finally, return the archive file name via stdout

    echo "${archiveFile}"
}

# ◇ Verify the signatures of a secure archive. Checks both the outer encrypted archive signature
#   and the inner payload signature (requires decryption with the private key), and the manifest's, if any. If there is
#   no RAM-backed storage to decrypt it in, asks whether to use the disk, and fails if not.
#
# · USAGE
#
#   verifySecureArchive ARCHIVE -i PATH [--from PATH] [--manifest-handler FN]
#
#   ARCHIVE                Path to the .valt archive file.
#   -i, --identity PATH    The valt private key file used to decrypt, and to verify signatures.
#   --from PATH            The public key file (.pub) of whoever made the archive, if not you, to verify signatures with.
#   --manifest-handler FN  A function to call with the path of the archive's verified manifest, if it has one.

verifySecureArchive() {
    local archiveFile keyFile signerFile='' manifestHandler=''

    while (( $# )); do
        case "$1" in
            -i | --identity) shift; _assertValtKey "$1"; keyFile="$1" ;;
            --from) shift; assertSignerFile "$1"; signerFile="$1" ;;
            --manifest-handler) shift; manifestHandler="$1" ;;
            *) [[ -z ${archiveFile} ]] || invalidArgs "unexpected argument: $1"
               assertFile "$1"; archiveFile="$1" ;;
        esac
        shift
    done

    [[ -n ${archiveFile} ]] || invalidArgs "archive file required"
    [[ -n ${keyFile} ]] || invalidArgs "identity file required"

    # Extract outer archive (contents are still encrypted — regular temp dir is fine)

    local outerDir; outerDir="${ makeTempDir; }"
    tar "${_tarReadArgs[@]}" -xJf "${archiveFile}" -C "${outerDir}" || fail

    # Verifying each signature and decrypting all decrypt the private key, so ask for its passphrase once, before the
    # first. Shadow with a local variable so that it will go out of scope when we exit.

    local rayvnTest_ValtKeyPassphrase="${rayvnTest_ValtKeyPassphrase}"
    _prepareKey "${keyFile}"

    # Verify outer signature

    _assertArchiveSigner "${signerFile:-${keyFile}}" "${outerDir}/${_archiveEncryptedName}" "${archiveFile}" \
        ${signerFile:+1}
    _verifyArchivePart "${signerFile:-${keyFile}}" "${outerDir}/${_archiveEncryptedName}" "${archiveFile}"

    # Decrypt and expand inner archive to a secure temp dir

    local innerDir; _makeInnerDir "${archiveFile}" innerDir
    decrypt -i "${keyFile}" -o "${innerDir}/decrypted.tar.xz" "${outerDir}/${_archiveEncryptedName}" || fail
    tar "${_tarReadArgs[@]}" -xJf "${innerDir}/decrypted.tar.xz" -C "${innerDir}" || fail

    # Verify inner payload signature, and the manifest's

    _verifyArchivePart "${signerFile:-${keyFile}}" "${innerDir}/${_archivePayloadName}" "${archiveFile}"
    [[ ! -f ${innerDir}/${_archiveManifestName} ]] ||
        _verifyArchivePart "${signerFile:-${keyFile}}" "${innerDir}/${_archiveManifestName}" "${archiveFile}"
    if [[ -n ${manifestHandler} && -f ${innerDir}/${_archiveManifestName} ]]; then
        _updateArchiveManifest "${innerDir}/${_archiveManifestName}"
        "${manifestHandler}" "${innerDir}/${_archiveManifestName}"
    fi
    return 0
}

# ◇ Verify and extract the contents of a secure archive into a directory.
#   Checks both the outer and inner signatures before decrypting and extracting the payload. Files get the permissions
#   they were archived with; directories that already exist keep theirs. If anything to be extracted already exists, fails
#   before extracting, unless --force. If there is no RAM-backed storage to decrypt it in, asks whether to use the disk,
#   and fails if not.
#
# · USAGE
#
#   extractSecureArchive -i PATH [--from PATH] [-o DIR] [-f] [--manifest-handler FN] ARCHIVE
#
#   ARCHIVE (file)               The secure archive file to extract.
#   -i, --identity PATH (file)   The valt key file used to decrypt, and to verify signatures.
#   --from PATH (file)           The public key file (.pub) of whoever made the archive, if not you, to verify signatures with.
#   -o, --output-dir DIR (dir)   Directory to extract contents into (default: ${PWD}).
#   -f, --force                  Replace files that already exist in the output directory.
#   --manifest-handler FN        A function to call with the path of the archive's verified manifest, if it has one
#                                (see Manifests below), before extracting: extracting goes ahead only if it succeeds.

extractSecureArchive() {
    local archiveFile keyFile signerFile='' destDir="${PWD}" manifestHandler='' force=0

    while (( $# )); do
        case "$1" in
            -i | --identity) shift; _assertValtKey "$1"; keyFile="$1" ;;
            --from) shift; assertSignerFile "$1"; signerFile="$1" ;;
            --manifest-handler) shift; manifestHandler="$1" ;;
            -o | --output-dir) shift; assertDirectory "$1"; destDir="$1" ;;
            -f | --force) force=1 ;;
            *) [[ -z ${archiveFile} ]] || invalidArgs "unexpected argument: $1"
               assertFile "$1"; archiveFile="$1" ;;
        esac
        shift
    done

    [[ -n ${archiveFile} ]] || invalidArgs "archive file required"
    [[ -n ${keyFile} ]] || invalidArgs "identity file required"

    # Extract outer archive (contents are still encrypted — regular temp dir is fine)

    local outerDir; outerDir="${ makeTempDir; }"
    tar "${_tarReadArgs[@]}" -xJf "${archiveFile}" -C "${outerDir}" || fail

    # Verifying each signature and decrypting all decrypt the private key, so ask for its passphrase once, before the
    # first. Shadow with a local variable so that it will go out of scope when we exit.

    local rayvnTest_ValtKeyPassphrase="${rayvnTest_ValtKeyPassphrase}"
    _prepareKey "${keyFile}"

    # Verify outer signature

    _assertArchiveSigner "${signerFile:-${keyFile}}" "${outerDir}/${_archiveEncryptedName}" "${archiveFile}" \
        ${signerFile:+1}
    _verifyArchivePart "${signerFile:-${keyFile}}" "${outerDir}/${_archiveEncryptedName}" "${archiveFile}"

    # Decrypt and expand inner archive to a secure temp dir

    local innerDir; _makeInnerDir "${archiveFile}" innerDir
    decrypt -i "${keyFile}" -o "${innerDir}/decrypted.tar.xz" "${outerDir}/${_archiveEncryptedName}" || fail
    tar "${_tarReadArgs[@]}" -xJf "${innerDir}/decrypted.tar.xz" -C "${innerDir}" || fail

    # Verify inner payload signature, and the manifest's

    _verifyArchivePart "${signerFile:-${keyFile}}" "${innerDir}/${_archivePayloadName}" "${archiveFile}"
    [[ ! -f ${innerDir}/${_archiveManifestName} ]] ||
        _verifyArchivePart "${signerFile:-${keyFile}}" "${innerDir}/${_archiveManifestName}" "${archiveFile}"

    # A manifest handler decides whether to extract, e.g. restoring with the program that made the archive instead

    if [[ -n ${manifestHandler} && -f ${innerDir}/${_archiveManifestName} ]]; then
        _updateArchiveManifest "${innerDir}/${_archiveManifestName}"
        "${manifestHandler}" "${innerDir}/${_archiveManifestName}" || return 0
    fi

    # Extract payload to destination

    _extractPayload "${innerDir}/${_archivePayloadName}" "${destDir}" ${force}
}

# ◇ Extracts the public portion of a secure archive, writing ARCHIVE.pub (e.g. NAME.valt.pub) alongside it. It holds
#   the signature, public keys and README but not the encrypted payload, so is safe to share publicly. Useful when the
#   .pub file was not kept from creation.
#
# · ARGS
#
#   archive (file)  Path to the secure archive (.valt) file.

extractPublicArchive() {
    assertFile "$1"
    local privateArchive="$1"
    local publicArchive="${privateArchive}.pub"
    local tmpDir; tmpDir="${ makeTempDir; }"
    local -a members=() pubFiles=()
    mapfile -t members < <( tar "${_tarReadArgs[@]}" -tJf "${privateArchive}" ) || fail
    local member
    for member in "${members[@]}"; do
        [[ ${member} =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || # tar could take it for an option
            fail "not a secure archive:" path "${privateArchive}"
        [[ ${member} == "${_archiveEncryptedName}" ]] || pubFiles+=("${member}")
    done
    tar "${_tarReadArgs[@]}" -xJf "${privateArchive}" -C "${tmpDir}" "${pubFiles[@]}" || fail
    _writeFile "${publicArchive}" _tarCreate 1 -C "${tmpDir}" "${pubFiles[@]}" || fail
}


# ◇ Set the named array to the ways an archive's manifest offers to restore it that are available here, in order of
#   preference: 'installed' (its program is on the PATH), 'nix' (with Nix, running the program's pinned release without
#   installing it) and 'brew' (with Homebrew, installing the program first). Empty if it offers none, or none of them is
#   available.
#
# · ARGS
#
#   manifestFile (file)       The archive's manifest (see Manifests in the notes).
#   pathwaysRef (arrayRef)    Name of the array to set.
#
# · ENV VARS
#
#   rayvnTest_ArchiveCommands  Test hook: the commands to treat as available, separated by spaces, instead of looking
#                              them up on the PATH.

archiveRestorePathways() {
    local manifestFile_="$1"
    local -n pathwaysRef_=$2
    pathwaysRef_=()
    [[ -n ${ jq -r '.restore // empty' "${manifestFile_}"; } ]] || return 0
    local tool_; tool_="${ jq -r '.tool' "${manifestFile_}"; }"
    local installed_=0
    ! _isPinnedArchive "${manifestFile_}" && _archiveCommandAvailable "${tool_}" && { installed_=1; pathwaysRef_+=(installed); }
    [[ -n ${ jq -r '.restore.nix // empty' "${manifestFile_}"; } ]] && _archiveCommandAvailable nix && pathwaysRef_+=(nix)
    (( installed_ )) || { [[ -n ${ jq -r '.restore.brew // empty' "${manifestFile_}"; } ]] && _archiveCommandAvailable brew &&
                         pathwaysRef_+=(brew); }
    return 0
}

# ◇ Restore an archive the way its manifest says, by one of the ways archiveRestorePathways lists. Returns the
#   restoring program's status.
#
# · ARGS
#
#   manifestFile (file)  The archive's manifest.
#   pathway (string)     'installed', 'nix' or 'brew' (for a formula from a third-party tap, taps and trusts the
#                        tap first).
#   archiveFile (file)   The archive to restore.
#   keyFile (file)       The private key file to restore it with.
#   [signerFile] (file)  The public key file of whoever made the archive, if given, to pass on to valt (--from).

runArchiveRestore() {
    local manifestFile="$1" pathway="$2" archiveFile="$3" keyFile="$4" signerFile="${5:-}"
    _isArchiveManifest "${manifestFile}" || fail "not a valid archive manifest:" path "${manifestFile}"
    local -a args=()
    _archiveRestoreArgs "${manifestFile}" "${archiveFile}" "${keyFile}" args "${signerFile}"
    local tool; tool="${ jq -r '.tool' "${manifestFile}"; }"
    case ${pathway} in
        installed) "${tool}" "${args[@]}" ;;
        nix) nix run "${ _archiveRestoreNix "${manifestFile}" "${signerFile}"; }" -- "${args[@]}" ;;
        brew)
            local formula; formula="${ jq -r '.restore.brew' "${manifestFile}"; }"
            local tap; tap="${ _archiveBrewTap "${formula}"; }"
            if [[ -n ${tap} ]]; then
                brew tap "${tap}" && brew trust --tap "${tap}" || return 1
            fi
            brew install "${formula}" && "${tool}" "${args[@]}"
            ;;
        *) fail "unknown restore pathway: ${pathway}" ;;
    esac
}

# ◇ Output the commands to restore an archive the way its manifest says, one way per paragraph (with the program
#   installed, with Nix, with Homebrew), whether or not each is available here. For a formula from a third-party tap,
#   the Homebrew commands tap and trust it first.
#
# · ARGS
#
#   manifestFile (file)  The archive's manifest.
#   archive (string)     The archive's path or name, as shown in the commands.
#   keyFile (string)     The private key file's path, or a placeholder such as '<private-key-file>'.
#   [indent] (int)       Spaces to indent by (default: 0).
#   [signerFile] (string)  The public key file of whoever made the archive, if given, to pass on to valt (--from).

showArchiveRestoreCommands() {
    local manifestFile="$1" archive="$2" keyFile="$3" indent="${4:-0}" signerFile="${5:-}"
    local pad; pad="${ printf '%*s' "${indent}" ''; }"
    local tool nix brew
    tool="${ jq -r '.tool' "${manifestFile}"; }"
    nix="${ _archiveRestoreNix "${manifestFile}" "${signerFile}"; }"
    brew="${ jq -r '.restore.brew // empty' "${manifestFile}"; }"
    if ! _isPinnedArchive "${manifestFile}"; then
        printf '%sWith %s installed:\n\n' "${pad}" "${tool}"
        showArchiveRestoreCommand "${manifestFile}" installed "${archive}" "${keyFile}" $(( indent + 4 )) "${signerFile}"
        [[ -n ${nix} ]] && echo
    fi
    if [[ -n ${nix} ]]; then
        printf '%sWith Nix, without installing it:\n\n' "${pad}"
        showArchiveRestoreCommand "${manifestFile}" nix "${archive}" "${keyFile}" $(( indent + 4 )) "${signerFile}"
    fi
    if [[ -n ${brew} ]]; then
        printf '\n%sWith Homebrew, installing it first:\n\n' "${pad}"
        showArchiveRestoreCommand "${manifestFile}" brew "${archive}" "${keyFile}" $(( indent + 4 )) "${signerFile}"
    fi
    return 0
}

# ◇ Output the command, or commands, that runArchiveRestore runs for one way to restore an archive, one per line. What
#   the manifest chose is quoted where a shell needs it, so that a command means the same if it is copied.
#
# · ARGS
#
#   manifestFile (file)  The archive's manifest.
#   pathway (string)     'installed', 'nix' or 'brew'.
#   archive (string)     The archive's path or name, as shown in the commands.
#   keyFile (string)     The private key file's path, or a placeholder such as '<private-key-file>'.
#   [indent] (int)       Spaces to indent by (default: 0).
#   [signerFile] (string)  The public key file of whoever made the archive, if given.

showArchiveRestoreCommand() {
    local manifestFile="$1" pathway="$2" archive="$3" keyFile="$4" indent="${5:-0}" signerFile="${6:-}"
    local -a args=() lines=()
    _archiveRestoreArgs "${manifestFile}" "${archive}" "${keyFile}" args "${signerFile}"
    local arg shownArgs='' tool
    for arg in "${args[@]}"; do
        case ${arg} in
            "${archive}" | "${keyFile}" | "${signerFile:-${keyFile}}") shownArgs+=" ${ _quotedPath "${arg}"; }" ;;
            *) shownArgs+="${ printf ' %q' "${arg}"; }" ;;
        esac
    done
    tool="${ jq -r '.tool' "${manifestFile}"; }"
    case ${pathway} in
        installed) lines=("${tool}${shownArgs}") ;;
        nix) lines=("${ printf 'nix run %q --' "${ _archiveRestoreNix "${manifestFile}" "${signerFile}"; }"; }${shownArgs}") ;;
        brew)
            local formula; formula="${ jq -r '.restore.brew' "${manifestFile}"; }"
            local tap; tap="${ _archiveBrewTap "${formula}"; }"
            [[ -n ${tap} ]] && lines=("${ printf 'brew tap %q' "${tap}"; }" "${ printf 'brew trust --tap %q' "${tap}"; }")
            lines+=("${ printf 'brew install %q' "${formula}"; }" "${tool}${shownArgs}")
            ;;
        *) fail "unknown restore pathway: ${pathway}" ;;
    esac
    local pad; pad="${ printf '%*s' "${indent}" ''; }"
    printf "${pad}%s\n" "${lines[@]}"
}

# ◇ Show the files an archive includes (see Included files), extracted to a directory: a header, then the given
#   intro (e.g. where they are), then, in name order, each one's name, followed by its note, or, if it has none, how to
#   open it. Shows nothing if the directory has no included files.
#
# · ARGS
#
#   dir (dir)          The directory holding the included files, e.g. an extracted archive's included/.
#   [intro] (string)   Text to show after the header, e.g. where the files are.
#   [keyFile] (file)   The private key file that opened the archive, for the commands that open them.
#   [signerFile] (file)  The public key file of whoever made the archive, if someone else.

showIncludedFiles() {
    local dir="$1" intro="${2:-}" keyFile="${3:-}" signerFile="${4:-}"
    local -a files=()
    local file note line
    for file in "${dir}"/*.valt "${dir}"/*.age; do
        [[ -f ${file} ]] && files+=("${file}")
    done
    (( ${#files[@]} )) || return 0
    mapfile -t files < <(printf '%s\n' "${files[@]}" | sort) # in name order, whatever their type
    showHeader "Included Files Found" "Still encrypted: open each one to finish the restore."
    [[ -n ${intro} ]] && echo "${intro}"
    for file in "${files[@]}"; do
        if [[ -f ${file}.${_archiveNoteSuffix} ]]; then
            show nl bold blue "    ${file##*/}" dim italic "(note follows)" nl
            readFile "${file}.${_archiveNoteSuffix}" note
            while IFS= read -r line; do
                show "       " literal "${line}"
            done <<< "${note%$'\n'}"
        else
            show nl bold blue "    ${file##*/}" dim italic "(no note)" nl
            show "        Open it with the same key:" blue "${ valtDecryptCommand "${file}" "${keyFile}" "${signerFile}"; }"
        fi
    done
    return 0
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'valt/archive' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"


_init_valt_archive() {
    require 'valt/keys' 'valt/password' 'valt/decrypt' 'valt/sign' 'rayvn/prompt'

    # macOS tar (bsdtar) records macOS metadata by default; GNU tar does not unless asked

    declare -gri _bsdTar=${ tar --version 2> /dev/null | grep -q bsdtar && echo 1 || echo 0; }

    # GNU tar warns of each entry's macOS details that it does not know, which are harmless, but alarming in a recovery

    declare -gra _tarReadArgs=(${ tar --version 2> /dev/null | grep -q 'GNU tar' && echo '--warning=no-unknown-keyword'; })

    # File names
    #
    #   backup-2026-05-28_23.14_PDT.valt
    #   │
    #   ├── encrypted.tar.xz.age              _archiveEncryptedName
    #   │   ├── payload.tar                   _archivePayloadName
    #   │   ├── payload.tar.minisig2          _archivePayloadSigName
    #   │   ├── manifest.json                 _archiveManifestName (archives made by valt 0.2.0 and earlier have none)
    #   │   ├── manifest.json.minisig2        _archiveManifestSigName
    #   │   ├── minisign2.pub                 _archiveSigPubName
    #   │   ├── age.pub                       _archiveAgePubName
    #   │   └── README.txt                    _archiveReadMeName
    #   ├── encrypted.tar.xz.age.minisig2     _archiveEncryptedSigName
    #   ├── minisign2.pub                     _archiveSigPubName
    #   ├── age.pub                           _archiveAgePubName
    #   └── README.txt                        _archiveReadMeName
    #
    #   backup-2026-05-28_23.14_PDT.valt.pub
    #   │
    #   ├── encrypted.tar.xz.age.minisig2     _archiveEncryptedSigName
    #   ├── minisign2.pub                     _archiveSigPubName
    #   ├── age.pub                           _archiveAgePubName
    #   └── README.txt                        _archiveReadMeName
    #
    # The signature files and public signing key are named for the kind of key that signs (see _useArchiveSignatures):
    # as above for a post-quantum (SLH-DSA) key, and .minisig and minisign.pub for an Ed25519 key, as in archives made by
    # valt 0.5 and earlier.

    declare -gr _archiveAgePubName="age.pub"
    declare -gi _archiveDiskAgreed=0 # whether the user agreed to decrypt on disk (see _makeInnerDir)
    declare -gr _archiveReadMeName="README.txt"
    declare -gr _archivePayloadName="payload.tar"
    declare -gr _archiveManifestName="manifest.json"
    declare -gr _archiveEncryptedName="encrypted.${_tarFileExtension}.${_ageFileExtension}"

    declare -gr _archiveIncludedDirName="included" # in the payload (see Included files)
    declare -gr _archiveNoteSuffix="note"          # an included file's note: FILE.note

    _useArchiveSignatures slh-dsa

    # Current archive version

    declare -gr _archiveVersion="1.0"

    # Backups made by wardn 0.2 or earlier (see _updateArchiveManifest)

    declare -gr _wardnOldBackupKind='wardn vault backup'
    declare -gr _wardnOldBackupNix='github:phoggy/wardn/v0.3.2#restore'
}

# Sets the names of an archive's signature files and public signing key, and the lists of its files, for the algorithm
# of the key that signs it (see minisignAlgorithm): named as minisign names them, so that the commands in its README
# find them.

_useArchiveSignatures() {
    local algorithm="$1"
    local suffix; suffix="${ _signatureSuffix "${algorithm}"; }"
    declare -g _archiveSigAlgorithm="${algorithm}"
    declare -g _archiveSigPubName="minisign.pub"
    [[ ${algorithm} == 'slh-dsa' ]] && _archiveSigPubName="minisign2.pub"
    declare -g _archivePayloadSigName="${_archivePayloadName}.${suffix}"
    declare -g _archiveManifestSigName="${_archiveManifestName}.${suffix}"
    declare -g _archiveEncryptedSigName="${_archiveEncryptedName}.${suffix}"

    declare -ga _archiveEncryptedFiles=("${_archivePayloadName}" "${_archivePayloadSigName}" "${_archiveManifestName}" \
                                        "${_archiveManifestSigName}" "${_archiveAgePubName}" "${_archiveSigPubName}" \
                                        "${_archiveReadMeName}")
    declare -ga _archiveFiles=("${_archiveEncryptedName}" "${_archiveEncryptedSigName}" "${_archiveAgePubName}" \
                               "${_archiveSigPubName}" "${_archiveReadMeName}")
    declare -ga _archivePubFiles=("${_archiveEncryptedSigName}" "${_archiveAgePubName}" "${_archiveSigPubName}" \
                                  "${_archiveReadMeName}")
}

# Outputs the user's name, which USER does not have everywhere (e.g. in a container).

_archiveUser() {
    local user="${USER:-}"
    [[ -n ${user} ]] || user="${ id -un 2> /dev/null; }" || user='valt' # it fails, but outputs the number, for one with no name
    echo "${user}"
}

_publicReadMe() {
    _renderArchiveReadMe "archive-readme-public.tmpl" "$1" "$2" "$3" "$4" "${5:-}"
}

_privateReadMe() {
    _renderArchiveReadMe "archive-readme-private.tmpl" "$1" "$2" "$3" "$4" "${5:-}"
}

_renderArchiveReadMe() {
    local templateName="$1"
    local outputFile="$2"
    local archiveName="$3"
    local userText="$4"
    local created="$5"
    local manifestFile="${6:-}"

    local template; readFile "${valtHome}/etc/${templateName}" template

    local valtVersion; valtVersion=${ gawk -F"'" '/^projectVersion=/{print $2}' "${valtHome}/rayvn.pkg"; }
    local ageVersion; ageVersion=${ age --version 2>&1 | gsed 's/^v//'; }
    local minisignVersion; minisignVersion=${ minisign -v 2>&1 | gawk '{print $2}'; }
    local author; author="${ _archiveUser; } on the computer named ${ hostname -s; }"

    local notesSection=''
    if [[ -n ${userText} ]]; then
        local divider='───────────────────────────────────────────────────────────────────────────────────────────────────'
        userText="${userText//\\n/$'\n'}"
        notesSection=$'\n▋ Notes\n'"${divider}"$'\n\n'"${userText}"$'\n'
    fi

    # How to restore an archive made by another program, from its manifest

    local restoreSection=''
    if [[ -n ${manifestFile} ]]; then
        local divider='───────────────────────────────────────────────────────────────────────────────────────────────────'
        local about; about="${ _archiveManifestAbout "${manifestFile}"; }"
        restoreSection=$'\n▋ Restore\n'"${divider}"$'\n\n'"  This archive is ${about}."
        if [[ -n ${ jq -r '.restore // empty' "${manifestFile}"; } ]]; then
            restoreSection+=$'\n'"  Rather than extracting its files, restore it, in any of these ways:"$'\n\n'
            restoreSection+="${ showArchiveRestoreCommands "${manifestFile}" "${archiveName}" '<private-key-file>' 2; }"$'\n'
            restoreSection+=$'\n'"  valt decrypt ${archiveName} offers whichever of these this computer can do."
        fi
        restoreSection+=$'\n'
    fi

    # Recovery with Nix: pinned to the valt release current now, with the latest version as the fallback

    local latest="    nix run github:phoggy/valt#recover -- decrypt ${archiveName} -i <private-key-file>"
    local recoverCommands releaseTag; releaseTag="${ valtReleaseTag; }"
    if [[ -n ${releaseTag} ]]; then
        recoverCommands="  With the valt release current when this archive was made:"$'\n\n'
        recoverCommands+="    nix run github:phoggy/valt/${releaseTag}#recover -- decrypt ${archiveName} -i <private-key-file>"$'\n\n'
        recoverCommands+="  If that fails, with the latest version:"$'\n\n'"${latest}"
    else
        recoverCommands="${latest}"
    fi

    local minisignNote=''
    [[ ${_archiveSigAlgorithm} == 'slh-dsa' ]] &&
        minisignNote=$'\n'"             Version 2.0 or later, for its post-quantum (SLH-DSA) signatures. An older one says"
        minisignNote+=$'\n'"             \"Unsupported signature algorithm\": that does not mean that the archive was changed."

    local substitutions=(
        "ARCHIVE_NAME:${archiveName}"
        "MINISIGN_NOTE:${minisignNote}"
        "SIG_PUB_NAME:${_archiveSigPubName}"
        "MANIFEST_SIG_NAME:${_archiveManifestSigName}"
        "RECOVER_COMMANDS:${recoverCommands}"
        "CREATED:${created}"
        "AUTHOR:${author}"
        "VALT_VERSION:${valtVersion}"
        "AGE_VERSION:${ageVersion}"
        "MINISIGN_VERSION:${minisignVersion}"
        "NOTES_SECTION:${notesSection}"
        "RESTORE_SECTION:${restoreSection}"
        "ENCRYPTED_NAME:${_archiveEncryptedName}"
        "ENCRYPTED_SIG_NAME:${_archiveEncryptedSigName}"
        "PAYLOAD_NAME:${_archivePayloadName}"
        "PAYLOAD_SIG_NAME:${_archivePayloadSigName}"
    )

    # Replace each ${KEY}, and each ${KEY:WIDTH} with the value padded to WIDTH, to keep columns aligned

    local -A values=()
    local key entry
    for entry in "${substitutions[@]}"; do
        values[${entry%%:*}]="${entry#*:}"
    done
    local match padded
    while [[ ${template} =~ \$\{([A-Z_]+):([0-9]+)\} ]]; do
        match="${BASH_REMATCH[0]}"
        printf -v padded "%-${BASH_REMATCH[2]}s" "${values[${BASH_REMATCH[1]}]}"
        template="${template//"${match}"/"${padded}"}"
    done
    for key in "${!values[@]}"; do
        template="${template//\$\{${key}\}/"${values[${key}]}"}" # quoted, so that an & is kept
    done

    printf '%s\n' "${template}" > "${outputFile}"
}

# Fails unless a file is a valid archive manifest: a JSON object with a kind, an optional extract of 'allowed' (the
# default) or 'discouraged', and, to offer restoring, a tool (a command name), restore.args (strings, in which
# {archive} and {identity} are replaced) and, optionally, restore.nix (a flake app) and restore.brew (a formula).
# What is run (tool, args, nix and brew) must be printable ASCII; no text may have control or invisible characters.
_assertArchiveManifest() {
    assertFile "$1" "manifest file"
    _isArchiveManifest "$1" || invalidArgs "not a valid archive manifest:" path "$1"
}

# Succeeds if a file is a valid archive manifest (see _assertArchiveManifest), a single one, whose text can also be shown
# safely: it has no control or invisible characters, and what is run is ASCII, as others can look the same. Args:
# manifestFile
_isArchiveManifest() {
    # lint-skip-start (jq program)
    jq -se '
        def shown: test("[\\p{Cc}\\p{Cf}]") | not;
        def text: type == "string" and length > 0 and shown;
        length == 1 and (.[0] |
        type == "object" and (.kind | text)
        and ((.version // "x") | type == "number" or text)
        and ((.extract // "allowed") | . == "allowed" or . == "discouraged")
        and (if has("restore") then
                (.tool | text and test("^[A-Za-z0-9][A-Za-z0-9._-]*$"))
                and (.restore.args | type == "array" and all(type == "string" and test("^[ -~]*$") and shown))
                and ((.restore.nix // "x") | text and test("^[!-,.-~][!-~]*$"))
                and ((.restore.brew // "x") | text and test("^[A-Za-z0-9][A-Za-z0-9@._+/-]*$"))
             else true end))
    ' "$1" > /dev/null 2>&1
    # lint-skip-end
}

# Verifies the signature of a file unpacked from an archive; if it does not verify, or cannot be checked, says why, then
# fails, naming the archive. Args: keyFile file archiveFile

_verifyArchivePart() {
    ( verifyFileSignature "$1" "$2" ) || fail "could not verify the signatures of" path "$3"
}

# Fails, saying what to do, unless the outer part of an archive was signed with the key. Args: keyFile file archiveFile
# [signerGiven]

_assertArchiveSigner() {
    local signatureFile; signatureFile="${ findSignatureFile "$2"; }" ||
        fail "not a secure archive, or a damaged one, since it has no signature:" path "$3"
    assertSignedWithKey "$1" "${signatureFile}" "$3" "${4:-0}"
}

# Prepares an archive's (verified) manifest for a manifest handler. For a backup made by wardn 0.2 or earlier, which later
# versions of wardn cannot restore, nor valt, changes the ways it offers to the only one that works: the last wardn that
# can, run by Nix. Fails if the manifest cannot be read, e.g. because jq is missing, since an archive that should be
# restored would otherwise be taken for one to extract. Args: manifestFile

_updateArchiveManifest() {
    local manifestFile="$1" kind updated
    command -v jq > /dev/null || fail "jq is not installed, and is needed to read what this archive is."
    kind="${ jq -er '.kind | strings' "${manifestFile}"; }" || fail "could not read the archive's manifest"
    [[ ${kind} == "${_wardnOldBackupKind}" ]] || return 0
    updated="${ jq --arg nix "${_wardnOldBackupNix}" \
        '.restore = {args: ["restore", "{archive}", "-i", "{identity}"], nix: $nix}' "${manifestFile}"; }" || fail
    printf '%s\n' "${updated}" > "${manifestFile}" || fail
}

# Succeeds if only the release that an archive's manifest names can restore it (see _updateArchiveManifest), not another
# that may be installed. Args: manifestFile

_isPinnedArchive() {
    [[ ${ jq -r '.kind' "$1"; } == "${_wardnOldBackupKind}" ]]
}

# Outputs the choice to restore an archive with its program, found on the PATH. When Nix runs valt without it being
# installed, that is this valt. Args: tool

_archiveInstalledChoice() {
    if [[ $1 == valt && ${ valtCommand; } != valt ]]; then
        echo "Restore with this valt"
    else
        echo "Restore with $1 (installed)"
    fi
}

# Outputs what a manifest says the archive is, e.g. 'a notekeeper backup, made with notekeeper 1.2.0', without any control
# or invisible characters.
_archiveManifestAbout() {
    jq -r 'def clean: tostring | gsub("[\\p{Cc}\\p{Cf}]"; ""); "a \(.kind)" + (if .tool then ", made with \(.tool)" + (if .version then " \(.version)" else "" end) else "" end) | clean' "$1"
}

# Sets the named array to a manifest's restore args, with {archive} and {identity} replaced, and --from added if a signer
# is given and the program is valt, the only one known to take it. Args: manifestFile archive keyFile argsRef [signerFile]

_archiveRestoreArgs() {
    local manifestFile="$1" archive="$2" keyFile="$3"
    local -n argsRef_=$4
    mapfile -t argsRef_ < <(jq -r --arg archive "${archive}" --arg identity "${keyFile}" \
        '.restore.args[] | gsub("\\{archive\\}"; $archive) | gsub("\\{identity\\}"; $identity)' "${manifestFile}")
    [[ -n ${5:-} && ${ jq -r '.tool' "${manifestFile}"; } == valt ]] && argsRef_+=(--from "$5")
    return 0
}

# Outputs the flake app that a manifest names to restore it with Nix, if any; but if a signer is given, the latest release
# rather than release 0.10 or earlier, which do not take --from. Args: manifestFile [signerFile]

_archiveRestoreNix() {
    local nix; nix="${ jq -r '.restore.nix // empty' "$1"; }"
    [[ -n ${2:-} && ${nix} =~ ^github:phoggy/valt/v0\.([0-9]|10)\. ]] && nix='github:phoggy/valt/release'
    echo "${nix}"
}

# Outputs a path as typed in a shell, with anything special escaped but a leading ~/, or a placeholder, e.g.
# '<private-key-file>', as it is. Args: path

_quotedPath() {
    if [[ $1 =~ ^'<'[a-z-]+'>'$ ]]; then
        echo "$1"
    elif [[ $1 == '~/'* ]]; then
        printf '~/%q\n' "${1#'~/'}"
    else
        printf '%q\n' "$1"
    fi
}

# Outputs the tap of a Homebrew formula named by its full name (user/tap/formula), or nothing for a formula from
# Homebrew's own tap. A third-party tap must be trusted before installing from it: since Homebrew 7, installing a
# formula by its full name trusts only that formula, so its dependencies from the same tap (e.g. a rayvn project's
# rayvn and valt) are refused.
_archiveBrewTap() {
    [[ $1 == */*/* ]] && echo "${1%/*}"
    return 0
}

# Succeeds if a program is available: on the PATH, or listed in rayvnTest_ArchiveCommands when that is set.
_archiveCommandAvailable() {
    if [[ -v rayvnTest_ArchiveCommands ]]; then
        [[ " ${rayvnTest_ArchiveCommands} " == *" $1 "* ]]
    else
        type -P "$1" > /dev/null
    fi
}

_checkOutputConflict() {
    local force="$1"; shift
    while (( $# )); do
        if [[ -e "$1" ]]; then
            [[ -d "$1" ]] && fail "$1 already exists and is a directory"
            (( force )) || fail "$1 already exists, use --force to overwrite"
        fi
        shift
    done
}

_assertArchiveRecipient() {
    local recipient="$1"
    if [[ ${recipient} != age* ]]; then
        if [[ -f ${recipient} ]]; then
            fail "${recipient} is not a public key but is a file, use -R instead of -r"
        else
            fail "${recipient} is not a public key"
        fi
    fi
}

# Extracts the payload into the directory. Unless force is 1, first fails, listing the first few, if that would replace
# anything. Existing directories are fine, since they keep their other files and their permissions, but not a link where
# the archive has a directory. Args: payloadFile destDir force

_extractPayload() {
    local payloadFile="$1" destDir="$2" force=$3
    local names; names="${ tar "${_tarReadArgs[@]}" -tJf "${payloadFile}"; }" || fail "could not list the archive's files"
    local -A checkedDirs=()
    local -a existing=()
    local listed name path parent workParent=''
    [[ -w ${destDir} ]] && workParent="${destDir}"
    while IFS= read -r listed; do
        [[ -n ${listed} ]] || continue
        _tarListedName "${listed}" name
        path="${destDir}/${name%/}"
        if [[ ${name} == */ && -d ${path} && ! -L ${path} ]]; then
            [[ -z ${workParent} && -w ${path} ]] && workParent="${path}"
        elif [[ -L ${path} || -e ${path} ]]; then
            [[ -d ${path} && ! -L ${path} && -n ${ ls -A "${path}"; } ]] &&
                fail "nothing was extracted, since the archive has a file where there is a directory that is not empty:" \
                     path "${path}"
            [[ -v checkedDirs["${name%/}"] ]] || existing+=("${listed}")
            checkedDirs["${name%/}"]=1
            continue
        fi

        # The archive need not list the directories its files are in

        parent="${name%/}"
        listed="${listed%/}"
        while [[ ${parent} == */* ]]; do
            parent="${parent%/*}"
            listed="${listed%/*}"
            [[ -n ${parent} && ! -v checkedDirs["${parent}"] ]] || break
            checkedDirs["${parent}"]=1
            path="${destDir}/${parent}"
            [[ -L ${path} || ( -e ${path} && ! -d ${path} ) ]] && existing+=("${listed}/")
            [[ -z ${workParent} && -d ${path} && -w ${path} && ! -L ${path} ]] && workParent="${path}"
        done
    done <<< "${names}"

    if (( ${#existing[@]} && ! force )); then
        local -a list=()
        for name in "${existing[@]:0:5}"; do
            list+=(nl literal "    ${name}")
        done
        (( ${#existing[@]} > 5 )) && list+=(nl "    and $(( ${#existing[@]} - 5 )) more")
        fail "nothing was extracted, use --force to overwrite what already exists in" path "${destDir}" glue error ":" \
             "${list[@]}"
    fi

    # Extract into a hidden directory first, so that if that fails, e.g. because the disk is full, no incomplete file has
    # its final name or has replaced a good one. It is in the output directory or, if that is not writable (e.g. /), in one
    # in it that is and that the archive has files for. Use the archived permissions (-p) rather than those that rayvn's
    # umask would leave.

    [[ -n ${workParent} ]] || fail "nothing was extracted, since there is no permission to write in" path "${destDir}"
    local newDir; _newOutputDir newDir "${workParent}/" || fail "nothing was extracted"
    local kept; kept="${workParent}/incomplete-extract-${EPOCHSECONDS}"
    if ! tar "${_tarReadArgs[@]}" -xpJf "${payloadFile}" -C "${newDir}"; then
        _unprotect "${newDir}"
        _isEmptyDir "${newDir}" && fail "could not extract the archive's files. Nothing in" path "${destDir}" error "was changed."
        mv -- "${newDir}" "${kept}" || fail
        fail "could not extract all of the archive's files. Nothing already in" path "${destDir}" error "was changed." nl \
             "What was extracted is in" path "${kept}" glue error ", where the last file may be cut short."
    fi
    _unprotect "${newDir}"
    if ! ( trap '' INT TERM HUP; _placeExtracted "${newDir}" "${destDir}" ); then
        mv -- "${newDir}" "${kept}" || fail
        fail "could not put all of the archive's files in" path "${destDir}" glue error "." nl \
             "The rest are there. Those that could not be are in" path "${kept}" glue error ", perhaps with some that are."
    fi
    _removeTree "${newDir}"
}

_isEmptyDir() {
    [[ -z ${ ls -A "$1"; } ]]
}

# Moves what was extracted into a directory from a hidden one, replacing files that exist, and merging directories that
# do: they keep their permissions, as opening a private one would expose its other files. Returns 1, after messages, if
# any could not be moved, having moved the others. Args: fromDir toDir

_placeExtracted() {
    local from="$1" to="$2" source target status=0
    local -a sources=()

    # Last is find's status: do not take a directory that cannot be listed for an empty one. Not from 'wait $!', since bash
    # can, rarely, no longer know the process

    mapfile -d '' -t sources < <(find "${from}" -mindepth 1 -maxdepth 1 -print0; printf '%s\0' $?)
    (( ${#sources[@]} )) && [[ ${sources[-1]} == 0 ]] || return 1
    unset 'sources[-1]'

    # First what goes into directories that exist, as they may be writable, or on another volume, where this one is not

    local -a moving=()
    for source in "${sources[@]}"; do
        target="${to}/${source##*/}"
        if [[ -d ${source} && ! -L ${source} && -d ${target} && ! -L ${target} ]]; then
            _unprotect "${source}"
            _placeExtracted "${source}" "${target}" || status=1
        else
            moving+=("${source}")
        fi
    done
    (( ${#moving[@]} )) || return ${status}

    # To another volume, moving is copying, which can fail partway: copy to a hidden directory there, then move from it

    if [[ ${ _deviceOf "${from}"; } != "${ _deviceOf "${to}"; }" ]]; then
        local copyDir; _newOutputDir copyDir "${to}/" || return 1
        cp -pPR -- "${moving[@]}" "${copyDir}/" && _placeExtracted "${copyDir}" "${to}" || status=1
        _removeTree "${copyDir}"
        return ${status}
    fi

    for source in "${moving[@]}"; do
        target="${to}/${source##*/}"
        if [[ -d ${target} && ! -L ${target} ]]; then
            rmdir "${target}" || { status=1; continue; } # a file replaces only an empty one
        elif [[ -L ${target} || ( -e ${target} && -d ${source} ) ]]; then
            rm -f "${target}" || { status=1; continue; } # mv would move into a link's directory
        fi
        _moveExtracted "${source}" "${target}" || status=1
    done
    return ${status}
}

# Moves a file or directory to a new name on the same volume. If refused, first takes off what can prevent it, putting it
# back after: a directory's permissions, and on macOS its lock and access control list, e.g. those of ~/Documents.
# Args: from to

_moveExtracted() {
    local from="$1" to="$2" mode='' flags='' acl='' status=0
    mv -f -- "${from}" "${to}" 2> /dev/null && return 0
    if (( onMacOS )); then
        flags="${ /usr/bin/stat -f %Of "${from}"; }"
        acl="${ /bin/ls -lde "${from}" | gsed -nE 's/^ +[0-9]+: //p'; }"
    fi
    [[ -d ${from} && ! -L ${from} ]] && mode="${ _fileMode "${from}"; }"
    _unprotect "${from}"
    mv -f -- "${from}" "${to}" || { status=1; to="${from}"; }
    [[ -n ${mode} ]] && chmod "${mode}" "${to}"
    [[ -n ${acl} ]] && /bin/chmod -E "${to}" <<< "${acl}"
    [[ -n ${flags} ]] && /usr/bin/chflags -h "${flags}" "${to}"
    return ${status}
}

# Takes off what can prevent moving a file or directory, or what is in it (see _moveExtracted). Args: path

_unprotect() {
    if (( onMacOS )); then
        /usr/bin/chflags -h 0 "$1"
        /bin/chmod -h -N "$1"
    fi
    [[ -d $1 && ! -L $1 ]] && chmod u+rwx "$1"
    return 0
}

# Outputs the id of the volume that a file is on (GNU stat, else macOS's). Args: path

_deviceOf() {
    stat -c %d "$1" 2> /dev/null || stat -f %d "$1"
}

# Sets the named var to the file name that a line of tar's list stands for: tar lists backslashes and control characters
# as escapes (\\, \n, \001, and GNU tar's \? for DEL). Args: listed resultRef

_tarListedName() {
    local name_="$1"
    local -n resultRef_=$2
    if [[ ${name_} == *\\* ]]; then
        local mark_=$'\x01' digit_ # stands for \\ meanwhile: a listed name has no control characters
        name_="${name_//'\\'/"${mark_}"}"
        for digit_ in 0 1 2 3; do
            name_="${name_//"\\${digit_}"/"\\0${digit_}"}" # %b takes \0NNN: it would read \0015 as one character
        done
        name_="${name_//'\?'/"\\0177"}"
        name_="${name_//"${mark_}"/'\\'}"
        printf -v name_ '%b_' "${name_}" # the _ keeps a last newline
        name_="${name_%_}"
    fi
    resultRef_="${name_}"
}

# Outputs a file's permissions, in octal (GNU stat, else macOS's). Args: path

_fileMode() {
    stat -c %a "$1" 2> /dev/null || stat -f %Mp%Lp "$1"
}

# Create an xz compressed tar archive (writing to stdout unless -f is in args), without macOS metadata (extended
# attributes, ACLs and file flags) if strip is 1. Only macOS tar (bsdtar) records it by default.
# Args: strip tarArgs...

_tarCreate() {
    local strip=$1; shift
    local -a metadataArgs=()
    if (( strip && _bsdTar )); then
        metadataArgs=(--no-xattrs --no-acls --no-fflags)
        (( onMacOS )) && metadataArgs+=(--no-mac-metadata)
    fi

    # bsdtar would convert file names to Unicode in the archive's default format, which on macOS decomposes accented
    # letters (e.g. ñ into n and a combining ~), so that a file would come back with a different name: keep them as they
    # are (pax, with names as bytes), as GNU tar does

    (( _bsdTar )) && metadataArgs+=(--format=pax --options hdrcharset=BINARY)

    # GNU tar would take a backslash in a name as an escape, e.g. 'a\101' as 'aA'

    (( _bsdTar )) || metadataArgs+=(--no-unquote)
    tar cJ "${metadataArgs[@]}" "$@"
}

# Output the size (MB) of secure temp storage needed to decrypt and expand an archive's inner archive: the decrypted
# inner archive, plus the (still compressed) payload and other files expanded from it.
# Args: archiveFile

_innerDirSizeMb() {
    local archiveMb; archiveMb=${ du -sm "$1" | gawk '{print $1}'; }
    echo $(( archiveMb * 2 + 64 ))
}

# Makes the secure temp dir that an archive's inner (decrypted) part is expanded in, setting the named var to its path. If
# it cannot be RAM-backed (see makeSecureTempDir), asks whether to go on with one on disk, and stops unless told to. Asks
# only once, and not if a restore already has (see _sourceSecureDir). Args: archiveFile dirRef

_makeInnerDir() {
    local archiveFile="$1"
    local -n dirRef_=$2
    local isRamBacked choice sizeMb; sizeMb="${ _innerDirSizeMb "${archiveFile}"; }"
    makeSecureTempDir dirRef_ isRamBacked ${sizeMb}
    (( isRamBacked || _archiveDiskAgreed )) && return 0
    declare -F _sourceStopWaiting > /dev/null && _sourceStopWaiting # a restore's spinner, before asking
    local shortage; shortage="${ secureTempShortage ${sizeMb}; }"
    warn "Could not create secure RAM backed temp storage to decrypt the archive in${shortage:+ (${shortage})}."
    show "   It would be on disk and deleted on exit, but deleted files may still be recoverable."
    showSecureTempAdvice ${sizeMb}
    echo
    confirm "Do you want to continue?" no yes choice || fail "stopped: the archive was not decrypted"
    (( choice == 1 )) || fail "stopped: the archive was not decrypted"
    _archiveDiskAgreed=1
}

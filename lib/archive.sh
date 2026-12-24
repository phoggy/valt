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
# discourages it. Nothing in the archive is run: the manifest only names a published program. Like the rest of the
# archive, it is only accepted when signed by the key that decrypts it. The archive's README gives the same commands.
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
#   standard output. Also creates the public version of the archive (same path plus ".pub" suffix) unless --no-public. See
#   Secure Archives below for details.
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
#   -n, --name NAME            Specify the archive file name prefix (default: ${USER}).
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
#   newSecureArchive project/ -R bob.pub                                  # archive project/ dir to ${USER}.valt in ${PWD}
#   newSecureArchive project/ -R bob.pub -n backup -t -o ~/backups        # timestamped name, written to ~/backups
#   newSecureArchive -C ~/dev/ projectX foo.txt -R bob.pub                # -C sets source root ~/dev/ and adds subsequent inputs
#   newSecureArchive -C ~/dev/ projectX -C ~/docs/ notes.txt -R bob.pub   # each -C sets a new source root for subsequent inputs

newSecureArchive() {
    local privateKey=
    local tarArgs=()
    local encryptArgs=()
    local inputPaths=()
    local hasRecipient=0
    local timestamp=

    # Options
    local destDir="${PWD}"
    local name="${USER}"
    local timeZoneName='local'
    local force=0
    local userReadmeText
    local currentDir="${PWD}"
    local stripMetadata=0
    local createPublic=1
    local manifestFile=''

    # Parse options

    while (( $# > 0 )); do
        case "$1" in
            -i | --identity) shift; _assertValtKey "$1"; privateKey="$1" ;;
            -R | --recipient-file) shift; _addRecipientFromKey "$1" encryptArgs hasRecipient ;;
            -r | --recipient) shift; _addRecipient "$1" encryptArgs hasRecipient ;;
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
    local workDir isRamBacked
    makeSecureTempDir workDir isRamBacked $(( inputSizeMb * 2 + 64 ))
    if (( ! isRamBacked )); then
        local choice
        warn "Could not create secure RAM backed temp storage."
        show "   On disk temporary files will be deleted on exit, but this is not quite as secure as RAM." nl >&${ttyFd}
        confirm "Do you want to continue?" no yes choice || fail "stopped: no archive was made"
        (( choice == 1 )) || fail "stopped: no archive was made"
    fi

    # Since we will do multiple operations that require decrypting the private key, prepare for it once. Shadow with a local
    # variable so that it will go out of scope when we exit.

    local rayvnTest_ValtKeyPassphrase="${rayvnTest_ValtKeyPassphrase}"
    _prepareKey "${privateKey}"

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
            if [[ -e ${archiveFile} || -L ${archiveFile} ]]; then mv -f "${archiveFile}" "${previous}" || exit 1; fi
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
#   and the inner payload signature (requires decryption with the private key), and the manifest's, if any.
#
# · USAGE
#
#   verifySecureArchive ARCHIVE -i PATH [--manifest-handler FN]
#
#   ARCHIVE                Path to the .valt archive file.
#   -i, --identity PATH    The valt private key file used to decrypt and verify signatures.
#   --manifest-handler FN  A function to call with the path of the archive's verified manifest, if it has one.

verifySecureArchive() {
    local archiveFile keyFile manifestHandler=''

    while (( $# )); do
        case "$1" in
            -i | --identity) shift; _assertValtKey "$1"; keyFile="$1" ;;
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
    tar xJf "${archiveFile}" -C "${outerDir}" || fail

    # Verifying each signature and decrypting all decrypt the private key, so ask for its passphrase once, before the
    # first. Shadow with a local variable so that it will go out of scope when we exit.

    local rayvnTest_ValtKeyPassphrase="${rayvnTest_ValtKeyPassphrase}"
    _prepareKey "${keyFile}"

    # Verify outer signature

    _verifyArchivePart "${keyFile}" "${outerDir}/${_archiveEncryptedName}" "${archiveFile}"

    # Decrypt and expand inner archive to a secure temp dir

    local innerDir; _makeInnerDir "${archiveFile}" innerDir
    decrypt -i "${keyFile}" -o "${innerDir}/decrypted.tar.xz" "${outerDir}/${_archiveEncryptedName}" || fail
    tar xJf "${innerDir}/decrypted.tar.xz" -C "${innerDir}" || fail

    # Verify inner payload signature, and the manifest's

    _verifyArchivePart "${keyFile}" "${innerDir}/${_archivePayloadName}" "${archiveFile}"
    [[ ! -f ${innerDir}/${_archiveManifestName} ]] ||
        _verifyArchivePart "${keyFile}" "${innerDir}/${_archiveManifestName}" "${archiveFile}"
    if [[ -n ${manifestHandler} && -f ${innerDir}/${_archiveManifestName} ]]; then
        _updateArchiveManifest "${innerDir}/${_archiveManifestName}"
        "${manifestHandler}" "${innerDir}/${_archiveManifestName}"
    fi
    return 0
}

# ◇ Verify and extract the contents of a secure archive into a directory.
#   Checks both the outer and inner signatures before decrypting and extracting the payload. Files get the permissions
#   they were archived with; directories that already exist keep theirs. If anything to be extracted already exists, fails before extracting, unless --force.
#
# · USAGE
#
#   extractSecureArchive -i PATH [-o DIR] [-f] [--manifest-handler FN] ARCHIVE
#
#   ARCHIVE (file)               The secure archive file to extract.
#   -i, --identity PATH (file)   The valt key file used to decrypt and verify signatures.
#   -o, --output-dir DIR (dir)   Directory to extract contents into (default: ${PWD}).
#   -f, --force                  Replace files that already exist in the output directory.
#   --manifest-handler FN        A function to call with the path of the archive's verified manifest, if it has one
#                                (see Manifests below), before extracting: extracting goes ahead only if it succeeds.

extractSecureArchive() {
    local archiveFile keyFile destDir="${PWD}" manifestHandler='' force=0

    while (( $# )); do
        case "$1" in
            -i | --identity) shift; _assertValtKey "$1"; keyFile="$1" ;;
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
    tar xJf "${archiveFile}" -C "${outerDir}" || fail

    # Verifying each signature and decrypting all decrypt the private key, so ask for its passphrase once, before the
    # first. Shadow with a local variable so that it will go out of scope when we exit.

    local rayvnTest_ValtKeyPassphrase="${rayvnTest_ValtKeyPassphrase}"
    _prepareKey "${keyFile}"

    # Verify outer signature

    _verifyArchivePart "${keyFile}" "${outerDir}/${_archiveEncryptedName}" "${archiveFile}"

    # Decrypt and expand inner archive to a secure temp dir

    local innerDir; _makeInnerDir "${archiveFile}" innerDir
    decrypt -i "${keyFile}" -o "${innerDir}/decrypted.tar.xz" "${outerDir}/${_archiveEncryptedName}" || fail
    tar xJf "${innerDir}/decrypted.tar.xz" -C "${innerDir}" || fail

    # Verify inner payload signature, and the manifest's

    _verifyArchivePart "${keyFile}" "${innerDir}/${_archivePayloadName}" "${archiveFile}"
    [[ ! -f ${innerDir}/${_archiveManifestName} ]] ||
        _verifyArchivePart "${keyFile}" "${innerDir}/${_archiveManifestName}" "${archiveFile}"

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
    mapfile -t members < <( tar tJf "${privateArchive}" ) || fail
    local member
    for member in "${members[@]}"; do
        [[ ${member} == "${_archiveEncryptedName}" ]] || pubFiles+=("${member}")
    done
    tar xJf "${privateArchive}" -C "${tmpDir}" "${pubFiles[@]}" || fail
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
    local manifestFile="$1"
    local -n _arpPathwaysRef=$2
    _arpPathwaysRef=()
    [[ -n ${ jq -r '.restore // empty' "${manifestFile}"; } ]] || return 0
    local tool; tool="${ jq -r '.tool' "${manifestFile}"; }"
    local installed=0
    ! _isPinnedArchive "${manifestFile}" && _archiveCommandAvailable "${tool}" && { installed=1; _arpPathwaysRef+=(installed); }
    [[ -n ${ jq -r '.restore.nix // empty' "${manifestFile}"; } ]] && _archiveCommandAvailable nix && _arpPathwaysRef+=(nix)
    (( installed )) || { [[ -n ${ jq -r '.restore.brew // empty' "${manifestFile}"; } ]] && _archiveCommandAvailable brew &&
                         _arpPathwaysRef+=(brew); }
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

runArchiveRestore() {
    local manifestFile="$1" pathway="$2" archiveFile="$3" keyFile="$4"
    local -a args=()
    _archiveRestoreArgs "${manifestFile}" "${archiveFile}" "${keyFile}" args
    local tool; tool="${ jq -r '.tool' "${manifestFile}"; }"
    case ${pathway} in
        installed) "${tool}" "${args[@]}" ;;
        nix) nix run "${ jq -r '.restore.nix' "${manifestFile}"; }" -- "${args[@]}" ;;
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

showArchiveRestoreCommands() {
    local manifestFile="$1" archive="$2" keyFile="$3" indent="${4:-0}"
    local pad; pad="${ printf '%*s' "${indent}" ''; }"
    local -a args=()
    _archiveRestoreArgs "${manifestFile}" "${archive}" "${keyFile}" args
    local tool nix brew command
    tool="${ jq -r '.tool' "${manifestFile}"; }"
    nix="${ jq -r '.restore.nix // empty' "${manifestFile}"; }"
    brew="${ jq -r '.restore.brew // empty' "${manifestFile}"; }"
    command="${ printf '%s' "${tool}"; printf ' %s' "${args[@]}"; }"
    if ! _isPinnedArchive "${manifestFile}"; then
        printf '%sWith %s installed:\n\n%s    %s\n' "${pad}" "${tool}" "${pad}" "${command}"
        [[ -n ${nix} ]] && echo
    fi
    [[ -n ${nix} ]] && printf '%sWith Nix, without installing it:\n\n%s    nix run %s --%s\n' "${pad}" "${pad}" "${nix}" \
        "${ printf ' %s' "${args[@]}"; }"
    if [[ -n ${brew} ]]; then
        local tap; tap="${ _archiveBrewTap "${brew}"; }"
        printf '\n%sWith Homebrew, installing it first:\n\n' "${pad}"
        [[ -n ${tap} ]] && printf '%s    brew tap %s\n%s    brew trust --tap %s\n' "${pad}" "${tap}" "${pad}" "${tap}"
        printf '%s    brew install %s\n%s    %s\n' "${pad}" "${brew}" "${pad}" "${command}"
    fi
    return 0
}

# ◇ Show the files an archive includes (see Included files), extracted to a directory: a header, then the given
#   intro (e.g. where they are), then, in name order, each one's name, followed by its note, or, if it has none, how to
#   open it. Shows nothing if the directory has no included files.
#
# · ARGS
#
#   dir (dir)          The directory holding the included files, e.g. an extracted archive's included/.
#   [intro] (string)   Text to show after the header, e.g. where the files are.

showIncludedFiles() {
    local dir="$1" intro="${2:-}"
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
            show "        Open it with the same key:" blue "valt decrypt ${file##*/}"
        fi
    done
    return 0
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'valt/archive' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"


_init_valt_archive() {
    require 'valt/keys' 'valt/password' 'valt/decrypt' 'valt/sign' 'rayvn/prompt'

    # macOS tar (bsdtar) records macOS metadata by default; GNU tar does not unless asked

    declare -gri _bsdTar=${ tar --version 2> /dev/null | grep -q bsdtar && echo 1 || echo 0; }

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
    local author; author="${USER}@${ hostname -s; }"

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
        minisignNote=$'\n'"             Version 2.0 or later, for its post-quantum (SLH-DSA) signatures."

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
_assertArchiveManifest() {
    local manifestFile="$1"
    assertFile "${manifestFile}" "manifest file"
    # lint-skip-start (jq program)
    jq -e '
        def text: type == "string" and length > 0;
        type == "object" and (.kind | text)
        and ((.extract // "allowed") | . == "allowed" or . == "discouraged")
        and (if has("restore") then
                (.tool | text and test("^[A-Za-z0-9][A-Za-z0-9._-]*$"))
                and (.restore.args | type == "array" and all(type == "string"))
                and ((.restore.nix // "x") | text) and ((.restore.brew // "x") | text)
             else true end)
    ' "${manifestFile}" > /dev/null 2>&1 || invalidArgs "not a valid archive manifest:" path "${manifestFile}"
    # lint-skip-end
}

# Verifies the signature of a file unpacked from an archive; if it does not verify, or cannot be checked, says why, then
# fails, naming the archive. Args: keyFile file archiveFile

_verifyArchivePart() {
    ( verifyFileSignature "$1" "$2" ) || fail "could not verify the signatures of" path "$3"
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

# Outputs what a manifest says the archive is, e.g. 'a notekeeper backup, made with notekeeper 1.2.0'.
_archiveManifestAbout() {
    jq -r '"a \(.kind)" + (if .tool then ", made with \(.tool)" + (if .version then " \(.version)" else "" end) else "" end)' "$1"
}

# Sets the named array to a manifest's restore args, with {archive} and {identity} replaced.
_archiveRestoreArgs() {
    local manifestFile="$1" archive="$2" keyFile="$3"
    local -n _araArgsRef=$4
    mapfile -t _araArgsRef < <(jq -r --arg archive "${archive}" --arg identity "${keyFile}" \
        '.restore.args[] | gsub("\\{archive\\}"; $archive) | gsub("\\{identity\\}"; $identity)' "${manifestFile}")
}

# Outputs the tap of a Homebrew formula named by its full name (user/tap/formula), or nothing for a formula from
# Homebrew's own tap. A third-party tap must be trusted before installing from it: since Homebrew 7, installing a
# formula by its full name trusts only that formula, so its dependencies from the same tap (e.g. a rayvn project's
# rayvn and valt) are refused.
_archiveBrewTap() {
    [[ $1 == */*/* ]] && echo "${1%/*}"
    return 0
}

# Succeeds if a command is available: on the PATH, or listed in rayvnTest_ArchiveCommands when that is set.
_archiveCommandAvailable() {
    if [[ -v rayvnTest_ArchiveCommands ]]; then
        [[ " ${rayvnTest_ArchiveCommands} " == *" $1 "* ]]
    else
        command -v "$1" > /dev/null 2>&1
    fi
}

_checkOutputConflict() {
    local _force="$1"; shift
    while (( $# )); do
        if [[ -e "$1" ]]; then
            [[ -d "$1" ]] && fail "$1 already exists and is a directory"
            (( _force )) || fail "$1 already exists, use --force to overwrite"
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
# anything. Existing directories are fine, since their other files are kept, but not a link where the archive has a
# directory: tar may replace it. Args: payloadFile destDir force

_extractPayload() {
    local payloadFile="$1" destDir="$2" force=$3
    local names; names="${ tar tJf "${payloadFile}"; }" || fail "could not list the archive's files"
    local -A checkedDirs=() existingModes=()
    local -a existing=()
    local listed name path parent
    while IFS= read -r listed; do
        [[ -n ${listed} ]] || continue
        _tarListedName "${listed}" name
        path="${destDir}/${name%/}"
        if [[ ${name} == */ && -d ${path} && ! -L ${path} ]]; then
            existingModes["${path}"]="${ _fileMode "${path}"; }" || fail "could not get the permissions of" path "${path}"
        elif [[ -L ${path} || -e ${path} ]]; then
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

    # Use the archived permissions (-p) rather than those that rayvn's umask would leave, except for directories that
    # already exist, perhaps destDir itself: opening a private one would expose the other files in it

    local status=0
    tar xpJf "${payloadFile}" -C "${destDir}" || status=1
    for path in "${!existingModes[@]}"; do
        chmod "${existingModes["${path}"]}" "${path}" || status=1
    done
    (( status == 0 )) || fail "could not extract all of the archive's files to" path "${destDir}"
}

# Sets the named var to the file name that a line of tar's list stands for: tar lists backslashes and control characters
# as escapes (\\, \n, \001, and GNU tar's \? for DEL). Args: listed resultRef

_tarListedName() {
    local _tlnName="$1"
    local -n _tlnResultRef=$2
    if [[ ${_tlnName} == *\\* ]]; then
        local _tlnMark=$'\x01' _tlnDigit # stands for \\ meanwhile: a listed name has no control characters
        _tlnName="${_tlnName//'\\'/"${_tlnMark}"}"
        for _tlnDigit in 0 1 2 3; do
            _tlnName="${_tlnName//"\\${_tlnDigit}"/"\\0${_tlnDigit}"}" # %b takes \0NNN: it would read \0015 as one character
        done
        _tlnName="${_tlnName//'\?'/"\\0177"}"
        _tlnName="${_tlnName//"${_tlnMark}"/'\\'}"
        printf -v _tlnName '%b_' "${_tlnName}" # the _ keeps a last newline
        _tlnName="${_tlnName%_}"
    fi
    _tlnResultRef="${_tlnName}"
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

# Makes the secure temp dir that an archive's inner (decrypted) part is expanded in, setting the named var to its path,
# and warns if it is not RAM-backed (see makeSecureTempDir).

_makeInnerDir() {
    local archiveFile="$1"
    local -n _midDirRef=$2
    local isRamBacked
    makeSecureTempDir _midDirRef isRamBacked "${ _innerDirSizeMb "${archiveFile}"; }"
    (( isRamBacked )) || warn "Could not create secure RAM backed temp storage: the archive is decrypted" nl \
        "in a temporary directory on disk, deleted on exit, which is not quite as secure as RAM."
    return 0
}

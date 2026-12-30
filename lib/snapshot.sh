#!/usr/bin/env bash

# Snapshot sources: backup sources (see valt/source) whose data only exists when you export it by hand, e.g. from an
# authenticator app. Their hooks call these functions.
# Use via: require 'valt/snapshot'
#@audience For writing backup sources: these are all a source of data exported by hand needs.

#@notes
# ## Snapshot sources
#
# Some data can only be exported by hand, e.g. an authenticator app's tokens, exported with a password from its
# settings and copied to the computer. A snapshot source keeps the newest export (and the 2 before it) encrypted to
# your key, signed, in a store between backups, `~/valt-sources/PROJECT/NAME/`, which holds only encrypted, signed files:
#
# - On backup, snapshotOpen calls the source's one extra hook, `Find`, which outputs a line for each new export it
#   finds: its path, or, when the export's name holds a better time than its file's, that time (epoch seconds), a tab,
#   then its path; it returns 1 if it cannot look, which fails the backup. For the newest one, it asks whether to take
#   it, and delete all it found once it is stored; if that is no newer than the stored copy, it asks instead whether to
#   delete what it found. With valt backup --yes, neither is asked: the newest is taken if it is newer, and only exports
#   identical to the stored copy are deleted; any other is left, saying so. Either way snapshotCollect deletes them,
#   once it has checked that the stored copy is signed by your key and decrypts. It fails if there is neither an export
#   taken nor a copy in the store, saying how to make one (the source gives snapshotOpen that text), and warns about a
#   copy older than snapshotMaxAge days (a setting, 90 if not set; see 'valt config'). Then, once your key's passphrase
#   has been asked for, snapshotCollect encrypts a taken export to your key, signs it, checks that it decrypts to the
#   export, deletes the exports found (see above) and all but the last 3 copies in the store, and adds the new copy to
#   the backup: if that has other recipients, encrypted again to them all, so that whoever can open the backup can open
#   it. The others are only kept in case the new one is not really newer (its name says when it was made, but
#   not in which time zone), or is no good: to go back to one, delete those after it, with their signatures.
# - The stored copy's name holds the time of its export, which is the time used: a file's own time is lost when the store
#   is copied to another computer, say. Times are compared as written, since those in exports' names have no zone.
# - On restore, snapshotRestore saves it, still encrypted, into the restore's directory for the source (see
#   sourceRestoreDir), with its signature checked: the source's note says how to open it, with `valt decrypt`.
#
# A snapshot source's hooks are then one line each, except Describe, Find and Note (see the 2fas source, valt/source-2fas):
#
#     sourceNameOpen()    { snapshotOpen -h "In the app, use Settings → Export, then copy the file to ${ downloadsDir; }." "$@"; }
#     sourceNameSize()    { snapshotSize; }
#     sourceNameCollect() { snapshotCollect "$@"; }
#     sourceNameRestore() { snapshotRestore "$@"; }
#     sourceNameClose()   { snapshotClose "$@"; }
#     sourceNameLookup()  { return 1; }
#@end

# ◇ A snapshot source's Open hook (see Snapshot sources): on backup, finds a new export and asks whether to take it,
#   then fails if there is neither that nor a stored copy, saying how to make one; on restore, checks that the backup
#   has its copy. It does not use your key, whose passphrase is asked for after every source's Open.
#
# · USAGE
#
#   snapshotOpen [-h HOW] mode [part]
#
#   -h HOW (string)  How to make an export and where to put it, so that Find finds it: shown on lines of its own
#                    when there is none, or the stored one is old. It may have several lines, e.g. numbered steps.
#   mode (string)    backup or restore.
#   [part] (dir)     Its part of the backup, on restore.

snapshotOpen() {
    local how=''
    [[ $1 == -h ]] && { how="$2"; shift 2; }
    local mode="$1" part="${2:-}"
    if [[ ${mode} == restore ]]; then
        local file; file="${ sourceEntryValue file; }" || fail
        assertFile "${part}/${file}" "${ sourceName; }'s export"
        local epoch; epoch="${ _snapshotIsoEpoch "${ sourceEntryValue exported; }"; }"
        show "The export from" bold "${ _snapshotTimeStamp "${epoch}"; }" dim "(${ _snapshotAge "${epoch}"; })" \
             "will be restored."
        return 0
    fi
    local name; name="${ sourceName; }"
    _snapshotFindExport "${name}"
    if [[ -v _snapshotTaken[${name}] ]]; then # a new export, which Collect stores
        local takenEpoch=${_snapshotTakenEpoch[${name}]}
        show "The new export" path "${_snapshotTaken[${name}]}" \
             dim "(${ _snapshotAge "${takenEpoch}"; })" "will be stored and backed up."
        return 0
    fi
    local stored; stored="${ _snapshotStored; }"
    local description; description="${ callSourceHook "${name}" Describe; }"
    [[ -n ${how} ]] && how=$'\n'"${how}" # on lines of its own, uncolored (show colors only the first text)
    [[ -n ${stored} ]] || fail "${name}: there is no export of ${description} to back up yet." nl "${how}" nl \
        "Then run the backup again."
    local publicKey; publicKey="${ sourceKeyFile; }"
    publicKey="${publicKey%."${valtPrivateKeySuffix}"}.${valtPublicKeySuffix}"
    [[ -f ${publicKey} ]] && _snapshotAssertSigner "${stored}" "${publicKey}" "${how}" # else Collect finds out
    local storedEpoch; storedEpoch="${ _snapshotStoredEpoch "${stored}"; }"
    show "The stored export from" bold "${ _snapshotTimeStamp "${storedEpoch}"; }" \
         dim "(${ _snapshotAge "${storedEpoch}"; })" "will be backed up."
    local days=$(( (EPOCHSECONDS - storedEpoch) / 86400 ))
    (( days > ${ _snapshotMaxAge; } )) &&
        warn "The ${description} export is ${days} days old: if they have changed since, make a new one." glue "${how}"
    return 0
}

# ◇ A snapshot source's Size hook (see Snapshot sources): outputs the megabytes its export needs: the one its Open
#   took, else the stored one.

snapshotSize() {
    local file; file="${ sourceName; }"
    file="${_snapshotTaken[${file}]:-}"
    [[ -n ${file} ]] || file="${ _snapshotStored; }"
    if [[ -n ${file} ]]; then
        du -sm "${file}" | gawk '{ print $1 + 1 }'
    else
        echo 1
    fi
}

# ◇ A snapshot source's Collect hook (see Snapshot sources): stores the export its Open took, if any (see Snapshot
#   sources); then, after checking the stored export's signature, copies both into the backup, or, if that has other
#   recipients, encrypts the export again for them all and signs it. Records the file, when it was exported, and whether
#   it is shared.
#
# · ARGS
#
#   dir (dir)  Where to put them.

snapshotCollect() {
    local dir="$1"
    local name; name="${ sourceName; }"
    [[ -v _snapshotTaken[${name}] ]] && _snapshotStoreExport "${name}"
    local stored; stored="${ _snapshotStored; }"
    [[ -n ${stored} ]] || fail "${ sourceName; }: no export is stored"
    local keyFile; keyFile="${ sourceKeyFile; }"
    local signature; signature="${ findSignatureFile "${stored}"; }" ||
        fail "no signature for the stored export" path "${stored}" glue error ", so it cannot be backed up." nl \
             "Make a new export, delete that file, then run the backup again."
    _snapshotAssertSigner "${stored}" "${keyFile}"
    verifyFileSignature "${keyFile}" "${stored}" "${signature}"
    [[ -v _snapshotFound[${name}] ]] && _snapshotDeleteExports "${name}" "${stored}" "${keyFile}"
    local -a recipientArgs
    if sourceRecipientArgs recipientArgs; then
        _snapshotShare "${stored}" "${dir}/${stored##*/}" "${keyFile}" "${recipientArgs[@]}"
        sourceEntry -b shared true
    else
        cp -p "${stored}" "${signature}" "${dir}/" || fail
        sourceEntry -b shared false
    fi
    local epoch; epoch="${ _snapshotStoredEpoch "${stored}"; }"
    local exported; printf -v exported '%(%Y-%m-%dT%H:%M:%S%z)T' "${epoch}"
    sourceEntry file "${stored##*/}"
    sourceEntry exported "${exported}"
    sourceSummary "the export from ${ _snapshotTimeStamp "${epoch}"; } (${ _snapshotAge "${epoch}"; })"
}

# ◇ A snapshot source's Restore hook (see Snapshot sources): saves its export, still encrypted, with its signature,
#   into the restore's directory for the source, after checking that whoever made the backup signed it (see
#   sourceSignerFile in valt/source).
#
# · ARGS
#
#   part (dir)  Its part of the backup.

snapshotRestore() {
    local part="$1"
    local file; file="${ sourceEntryValue file; }" || fail
    local signature; signature="${ findSignatureFile "${part}/${file}"; }" || fail "no signature for" path "${file}"
    verifyFileSignature "${ sourceSignerFile; }" "${part}/${file}" "${signature}"
    local dir; dir="${ sourceRestoreDir; }"
    cp -p "${part}/${file}" "${signature}" "${dir}/" || fail
    sourceSummary "saved, still encrypted, as ${ tildePath "${dir}/${file}"; }"
}

# ◇ A snapshot source's Close hook (see Snapshot sources): nothing to do.
#
# · ARGS
#
#   mode (string)  backup or restore.

snapshotClose() {
    :
}

# ◇ Outputs the path a snapshot source's export is restored to (see snapshotRestore), for its note.

snapshotRestoredFile() {
    echo "${ sourceRestoreDir; }/${ sourceEntryValue file; }"
}

# ◇ For a snapshot source's note: outputs which key opens the restored export, to follow 'Open it with': that of the
#   backup, but for one that someone else made with valt 0.10 or earlier, which encrypted it only to their own key.

snapshotKeyHint() {
    if _snapshotOpensWithKey; then
        echo "the same key as the backup"
    else
        echo "the key of whoever made the backup, since only that one can"
    fi
}

# ◇ For a snapshot source's note: outputs the command that opens the restored export, wherever it is run: with the valt
#   that is running, even if that is not installed (see valtCommand), and with the key, unless it is the default one.

snapshotOpenCommand() {
    local file; file="${ snapshotRestoredFile; }"
    if ! _snapshotOpensWithKey; then
        valtDecryptCommand "${file}" KEY_FILE # not this one: see snapshotKeyHint
    elif _snapshotIsOwn; then
        valtDecryptCommand "${file}" "${ sourceKeyFile; }"
    else
        valtDecryptCommand "${file}" "${ sourceKeyFile; }" "${ sourceSignerFile; }"
    fi
}

# ◇ For a snapshot source's Find hook: outputs the epoch seconds of a compact local time, YYYYMMDDHHMMSS, as some apps
#   put in the names of their exports (e.g. 2fas-backup-20261119130716.2fas). Fails if it is not one.
#
# · ARGS
#
#   compactTime (string)  The time, e.g. 20261119130716.

compactTimeEpoch() {
    local stamp="$1"
    [[ ${stamp} =~ ^[0-9]{14}$ ]] || fail "not a YYYYMMDDHHMMSS time: '${stamp}'"
    date -j -f '%Y%m%d%H%M%S' "${stamp}" '+%s' 2> /dev/null ||
        date -d "${stamp:0:8} ${stamp:8:2}:${stamp:10:2}:${stamp:12:2}" '+%s' 2> /dev/null ||
        fail "could not convert time: '${stamp}'"
}

# ◇ For a snapshot source's how-to text and note: outputs a short suggestion of how to copy a file between a phone and
#   this computer, e.g. 'e.g. with AirDrop' on macOS.

snapshotTransferHint() {
    if [[ ${OSTYPE} == darwin* ]]; then
        echo "e.g. with AirDrop"
    else
        echo "e.g. with a USB cable, or a file-sharing app such as KDE Connect"
    fi
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'valt/snapshot' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

# Encrypts a stored copy again, for a backup's recipients, and signs it. Args: storedFile newFile keyFile encryptArgs...

_snapshotShare() {
    local stored="$1" new="$2" keyFile="$3"; shift 3
    decrypt -i "${keyFile}" "${stored}" | encrypt "$@" -o "${new}"
    [[ ${PIPESTATUS[*]} == '0 0' ]] || fail "could not encrypt" path "${stored}" error "to the backup's recipients"
    touch -r "${stored}" "${new}" || fail
    signFile "${keyFile}" "${new}"
}

# Succeeds if the export being restored is encrypted to the key that opened the backup (see snapshotKeyHint): always,
# unless the backup was made by someone else, with valt 0.10 or earlier, whose entries do not say if it is shared.

_snapshotOpensWithKey() {
    _snapshotIsOwn || ( sourceEntryValue shared ) > /dev/null 2>&1
}

# Succeeds if the backup being restored was made with the key it is restored with: no signer was given, or it is that key's
# own public key.

_snapshotIsOwn() {
    local keyFile signerFile; keyFile="${ sourceKeyFile; }"; signerFile="${ sourceSignerFile; }"
    [[ ${signerFile} == "${keyFile}" ]] ||
        cmp -s "${signerFile}" "${keyFile%."${valtPrivateKeySuffix}"}.${valtPublicKeySuffix}"
}

_init_valt_snapshot() {
    require 'valt/source' 'valt/keys' 'valt/encrypt' 'valt/decrypt' 'valt/sign' 'rayvn/prompt'
    declare -gr _snapshotStoreDirName='valt-sources'
    declare -gri _snapshotKeep=3 # copies in the store
    declare -gr _snapshotStampRegex='-([0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{2}\.[0-9]{2}\.[0-9]{2})_([A-Za-z]+|[+-][0-9]+)\.' # its time and zone
    declare -gA _snapshotTaken=() _snapshotTakenEpoch=() _snapshotFound=() # by source, from Open for Collect
    declare -gA _snapshotAgreed=() # by source: 1 if you agreed to delete those found, whatever they hold
}

# Outputs the number of days after which a stored export is old enough to warn about: the snapshotMaxAge setting
# (VALT_SNAPSHOT_MAX_AGE overrides it), else 90. Fails if it is anything but a whole number of days.

_snapshotMaxAge() {
    local days; days="${ configValue -p valt snapshotMaxAge; }"
    [[ ${days} =~ ^[0-9]+$ ]] || fail "snapshotMaxAge (or VALT_SNAPSHOT_MAX_AGE) must be a number of days, not" bold "'${days}'" glue error "."
    echo $(( 10#${days} ))
}

# Outputs the running source's store directory, ~/valt-sources/PROJECT/NAME (which may not exist yet).

_snapshotStoreDir() {
    echo "${HOME}/${_snapshotStoreDirName}/${ sourceName; }"
}

# Fails, saying what to do, if the stored export was signed with another key than the backup's: a backup is opened with
# one key, and this one could be neither checked nor decrypted with it. Args: stored keyOrPublicKeyFile [how]

_snapshotAssertSigner() {
    local stored="$1" keyFile="$2" how="${3:-}"
    local signature; signature="${ findSignatureFile "${stored}"; }" || return 0 # Collect says so
    isSignedWithKey "${keyFile}" "${signature}" && return 0
    fail "${ sourceName; }: the stored export" path "${stored}" error "was made with another key than" path "${ sourceKeyFile; }" \
        glue error ", so it cannot be in this backup." nl \
        "Make a new export, then run the backup again; or back up with the key the stored one was made with (-i)." \
        ${how:+nl "${how}"}
}

# Outputs the running source's stored export, the last if it has several, or nothing if there is none.

_snapshotStored() {
    _snapshotStoredCopies | tail -n 1
}

# Outputs the running source's stored exports, a line each, by the time in their names.

_snapshotStoredCopies() {
    local dir; dir="${ _snapshotStoreDir; }"
    local file
    local -a files=()
    for file in "${dir}"/*."${_ageFileExtension}"; do
        [[ -f ${file} ]] && files+=("${file}")
    done
    (( ${#files[@]} )) || return 0
    printf '%s\n' "${files[@]}" | sort
}

# Looks for new exports with the source's Find hook; for the newest, asks whether to take it, and if so remembers it
# (with its time, and every export found, to delete) for _snapshotStoreExport. Args: name

_snapshotFindExport() {
    local name="$1"
    local -a found=()
    local lines; lines="${ callSourceHook "${name}" Find; }" || fail "${name}: could not look for a new export"
    mapfile -t found <<< "${lines}"
    local line epoch path newest='' newestEpoch=0
    local -a exports=()
    for line in "${found[@]}"; do
        [[ -n ${line} ]] || continue
        if [[ ${line} == *$'\t'* ]]; then
            epoch="${line%%$'\t'*}"
            path="${line#*$'\t'}"
            [[ ${epoch} =~ ^[0-9]+$ ]] || { warn "${ sourceName; }: Find gave a time that is not a number: '${line}'"; continue; }
        else
            path="${line}"
            epoch=''
        fi
        [[ -f ${path} ]] || { warn "${ sourceName; }: Find gave something that is not a file:" path "${path}"; continue; }
        [[ -s ${path} ]] || { warn "Ignored an export that is empty:" path "${path}"; continue; }
        [[ -n ${epoch} ]] || epoch="${ _snapshotFileEpoch "${path}"; }"
        exports+=("${path}")
        (( epoch >= newestEpoch )) && { newest="${path}"; newestEpoch=${epoch}; }
    done
    [[ -n ${newest} ]] || return 0

    local description; description="${ callSourceHook "${ sourceName; }" Describe; }"
    local storeDir; storeDir="${ _snapshotStoreDir; }"

    # An export no newer than the stored copy never replaces it, except the one it was made from if it has no signature:
    # storing it was interrupted (by valt 0.10 or earlier), and it could not be backed up

    local previous; previous="${ _snapshotStored; }"
    if [[ -n ${previous} ]]; then
        local newestStamp; newestStamp="${ _snapshotTimeStamp "${newestEpoch}"; }"
        newestStamp="${newestStamp%_*}" # without its zone, which is only this computer's
        local previousStamp; previousStamp="${ _snapshotStoredStamp "${previous}"; }"
        if [[ ! ${newestStamp} > "${previousStamp}" ]] &&
           { [[ ${newestStamp} != "${previousStamp}" ]] || findSignatureFile "${previous}" > /dev/null; }; then
            _snapshotOfferDelete "${name}" "${description}" "${previous}" exports
            return 0
        fi
    fi

    if ! sourceAssumeYes; then
        local choice
        show "Found a new export of" bold "${description}" glue ":" path "${newest}" \
             dim "(${ _snapshotAge "${newestEpoch}"; })"
        local delete='delete it?'
        if (( ${#exports[@]} > 1 )); then
            show "There are older ones too, which would not be kept:"
            for path in "${exports[@]}"; do [[ ${path} == "${newest}" ]] || show "   " path "${path}"; done
            delete='delete them all?'
        fi
        confirm "${ show "Encrypt it into" path "${storeDir}" bold "for this and later backups, and ${delete}"; }" yes no choice ||
            fail "cancelled: no backup was made"
        (( choice == 0 )) || { show "Left ${ (( ${#exports[@]} > 1 )) && echo 'them as they are' || echo 'it as it is'; }."; return 0; }
        _snapshotAgreed[${name}]=1
    fi
    _snapshotTaken[${name}]="${newest}"
    _snapshotTakenEpoch[${name}]=${newestEpoch}
    _snapshotFound[${name}]="${ printf '%s\n' "${exports[@]}"; }"
}

# For exports found that are no newer than the stored copy: shows them and asks whether to delete them (not with valt
# backup --yes). Leaves it to Collect to do so, since only it has the key, to check the stored copy with first.
# Args: name description stored exportsRef

_snapshotOfferDelete() {
    local name="$1" description="$2" stored="$3"
    local -n exportsRef_=$4
    local found='an export' them='it' left='it as it is' path
    (( ${#exportsRef_[@]} > 1 )) && { found='exports'; them='them'; left='them as they are'; }
    show "Found ${found} of" bold "${description}" "no newer than the one stored" \
         dim "(${ tildePath "${stored}"; })" glue ":"
    for path in "${exportsRef_[@]}"; do
        show "   " path "${path}"
    done
    if ! sourceAssumeYes; then
        local choice
        confirm "Delete ${them}?" yes no choice true || fail "cancelled: no backup was made" # true: no is the default
        (( choice == 0 )) || { show "Left ${left}."; return 0; }
        _snapshotAgreed[${name}]=1
    fi
    _snapshotFound[${name}]="${ printf '%s\n' "${exportsRef_[@]}"; }"
}

# Deletes the exports Open found: all of them if you agreed to that, else those that are identical to the stored copy,
# leaving the others. First checks that the stored copy, whose signature must have been verified, decrypts, so that no
# export is deleted in favor of one that is no use. Args: name stored keyFile

_snapshotDeleteExports() {
    local name="$1" stored="$2" keyFile="$3" path
    local -a exports; mapfile -t exports <<< "${_snapshotFound[${name}]}"
    local dir isRamBacked
    makeSecureTempDir dir isRamBacked
    decrypt -i "${keyFile}" -o "${dir}/stored" "${stored}" || fail "could not decrypt" path "${stored}"
    for path in "${exports[@]}"; do
        if [[ ! -v _snapshotAgreed[${name}] ]] && ! cmp -s "${path}" "${dir}/stored"; then
            warn "Left the export" path "${path}" glue warning ", since it is not the same as the stored one."
            continue
        fi
        rm -f "${path}" || fail "could not delete" path "${path}"
        show "Deleted the export" path "${path}"
    done
    rm -f "${dir}/stored"
    unset "_snapshotFound[${name}]"
}

# Encrypts the export its Open took to the key, signs it and checks that it decrypts to the export, into the store;
# then deletes the oldest copies, keeping _snapshotKeep. Args: name

_snapshotStoreExport() {
    local name="$1"
    local newest="${_snapshotTaken[${name}]}" newestEpoch="${_snapshotTakenEpoch[${name}]}"
    local storeDir; storeDir="${ _snapshotStoreDir; }"

    local extension="${newest##*/}"
    [[ ${extension} == *.* ]] && extension=".${extension##*.}" || extension=''
    local short; short="${ sourceName; }"; short="${short#*/}"
    local stamp; stamp="${ _snapshotTimeStamp "${newestEpoch}"; }"
    local output="${storeDir}/${short}-${stamp}${extension}.${_ageFileExtension}"
    local keyFile; keyFile="${ sourceKeyFile; }"
    local publicKey="${keyFile%."${valtPrivateKeySuffix}"}.${valtPublicKeySuffix}"
    assertFile "${publicKey}" "public key file"

    [[ -d ${storeDir} ]] || mkdir -p -m 700 "${storeDir}" || fail "could not make" path "${storeDir}"

    # Make the copy and its signature in a hidden directory, then put both in place once checked, so that an interrupt
    # does not leave a copy without a signature, which could not be backed up

    local newDir; _newOutputDir newDir "${output}" || fail
    local made="${newDir}/${output##*/}" # the same name, as the signature says it
    local -a recipientArgs=(-R "${publicKey}")
    useOwnRecipient "${keyFile}" recipientArgs
    encrypt "${newest}" "${recipientArgs[@]}" -o "${made}" || fail "could not encrypt" path "${newest}"
    touch -t "${ _snapshotTouchTime "${newestEpoch}"; }" "${made}" || fail # the copy's time is the export's, as in its name
    signFile "${keyFile}" "${made}"
    _snapshotVerify "${newest}" "${made}" "${keyFile}"
    local signature; signature="${ findSignatureFile "${made}"; }" || fail
    findSignatureFile "${output}" > /dev/null || rm -f "${output}" # one left unsigned: see _snapshotFindExport
    _placeOutputs "${made}" "${output}" "${signature}" "${storeDir}/${signature##*/}" || fail
    rm -rf "${newDir}"
    show "Encrypted it as" path "${output}"

    local -a copies; mapfile -t copies < <(_snapshotStoredCopies)
    local i
    for (( i = 0; i < ${#copies[@]} - _snapshotKeep; i++ )); do
        rm -f "${copies[i]}" || fail "could not delete" path "${copies[i]}"
        removeSignatureFiles "${copies[i]}"
        show "Deleted the older copy" path "${copies[i]}"
    done
    return 0
}

# Fails unless a new copy decrypts to the source. Args: source copy keyFile

_snapshotVerify() {
    local source="$1" copy="$2" keyFile="$3"
    local dir isRamBacked
    makeSecureTempDir dir isRamBacked
    if ! decrypt -i "${keyFile}" -o "${dir}/check" "${copy}" || ! cmp -s "${source}" "${dir}/check"; then
        rm -f "${dir}/check"
        fail "the encrypted copy does not decrypt to" path "${source}" glue error ", so it was not kept."
    fi
    rm -f "${dir}/check"
}

_snapshotFileEpoch() {
    stat -c %Y "$1" 2> /dev/null || stat -f %m "$1"
}

# Outputs the time in a stored copy's name (see _snapshotStoreExport), as written, without its zone, e.g.
# 2026-11-19_13.07.16; or its file's time, if its name has none. Args: file

_snapshotStoredStamp() {
    local stamp
    if [[ ${1##*/} =~ ${_snapshotStampRegex} ]]; then
        stamp="${BASH_REMATCH[1]}"
    else
        stamp="${ _snapshotTimeStamp "${ _snapshotFileEpoch "$1"; }"; }"
        stamp="${stamp%_*}"
    fi
    echo "${stamp}"
}

# Outputs the epoch seconds of the time in a stored copy's name; or its file's time, if its name has none. A zone other
# than this computer's, UTC or an offset is only an abbreviation (e.g. PST), which date cannot be relied on to know:
# then the file's time is used if it could be the same time in another zone, else the time is taken as this computer's,
# which can be hours out. Only for showing it, and its age: see _snapshotStoredStamp to compare. Args: file

_snapshotStoredEpoch() {
    local fileEpoch; fileEpoch="${ _snapshotFileEpoch "$1"; }"
    [[ ${1##*/} =~ ${_snapshotStampRegex} ]] || { echo "${fileEpoch}"; return 0; }
    local stamp="${BASH_REMATCH[1]}" zone="${BASH_REMATCH[2]}"
    local compact="${stamp//[-_.]/}"
    if [[ ${zone} == UTC || ${zone} == GMT ]]; then
        TZ=UTC compactTimeEpoch "${compact}"
    elif [[ ${zone} =~ ^([+-])([0-9]{2})([0-9]{2})?$ ]]; then
        local sign="${BASH_REMATCH[1]}" offset=$(( 10#${BASH_REMATCH[2]} * 3600 + 10#${BASH_REMATCH[3]:-0} * 60 ))
        echo $(( ${ TZ=UTC compactTimeEpoch "${compact}"; } - ${sign}${offset} ))
    else
        local epoch; epoch="${ compactTimeEpoch "${compact}"; }"
        if [[ ${ _snapshotTimeStamp "${epoch}"; } != "${stamp}_${zone}" ]]; then
            local difference=$(( fileEpoch - epoch ))
            (( ${difference#-} <= 26 * 3600 && difference % 900 == 0 )) && epoch=${fileEpoch}
        fi
        echo "${epoch}"
    fi
}

# Outputs the epoch seconds of a time as the manifest records it, e.g. 2026-11-19T13:07:16-0800. Args: time

_snapshotIsoEpoch() {
    date -j -f '%Y-%m-%dT%H:%M:%S%z' "$1" '+%s' 2> /dev/null || date -d "$1" '+%s' 2> /dev/null ||
        fail "could not read the time: '$1'"
}

_snapshotTimeStamp() {
    local format='+%Y-%m-%d_%H.%M.%S_%Z'
    date -d "@$1" "${format}" 2> /dev/null || date -r "$1" "${format}"
}

_snapshotTouchTime() {
    local format='+%Y%m%d%H%M.%S'
    date -d "@$1" "${format}" 2> /dev/null || date -r "$1" "${format}"
}

_snapshotAge() {
    local seconds=$(( EPOCHSECONDS - $1 ))
    if (( seconds < 3600 )); then
        echo "${ plural $(( seconds / 60 )) minute; } old"
    elif (( seconds < 86400 )); then
        echo "${ plural $(( seconds / 3600 )) hour; } old"
    else
        echo "${ plural $(( seconds / 86400 )) day; } old"
    fi
}

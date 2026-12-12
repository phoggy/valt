#!/usr/bin/env bash

# Snapshot sources: backup sources (see valt/source) whose data only exists when you export it by hand, e.g. from an
# authenticator app. Their hooks call these functions.
# Use via: require 'valt/snapshot'
#@audience For writing backup sources: these are all a source of data exported by hand needs.

#@notes
# ## Snapshot sources
#
# Some data can only be exported by hand, e.g. an authenticator app's tokens, exported with a password from its
# settings and copied to the computer. A snapshot source keeps the newest export encrypted to your key, signed, in a
# store between backups, `~/valt-sources/PROJECT/NAME/`, which holds only encrypted, signed files:
#
# - On backup, snapshotOpen calls the source's one extra hook, `Find`, which outputs a line for each new export it
#   finds: its path, or, when the export's name holds a better time than its file's, that time (epoch seconds), a tab,
#   then its path. For the newest one, it asks whether to take it; if that is no newer than the stored copy, it asks
#   instead whether to delete what it found, and does so then. It fails if there is neither an export taken nor a copy
#   in the store, saying how to make one (the source gives snapshotOpen that text), and warns about a copy older than
#   snapshotMaxAge days (a setting, 90 if not set; see 'valt config'). Then, once your key's passphrase has been asked for, snapshotCollect
#   encrypts a taken export to your key, signs it, checks that it decrypts to the export, deletes every export found and
#   the older copy in the store, and adds the copy to the backup.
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
    local storedEpoch; storedEpoch="${ _snapshotFileEpoch "${stored}"; }"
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
#   sources); then copies the stored export and signature into the backup, after checking the signature, and records
#   the file and when it was exported.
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
    local signature; signature="${ findSignatureFile "${stored}"; }" || fail "no signature for" path "${stored}"
    verifyFileSignature "${keyFile}" "${stored}" "${signature}" ||
        fail "the signature does not verify for" path "${stored}"
    cp -p "${stored}" "${signature}" "${dir}/" || fail
    local epoch; epoch="${ _snapshotFileEpoch "${stored}"; }"
    local exported; printf -v exported '%(%Y-%m-%dT%H:%M:%S%z)T' "${epoch}"
    sourceEntry file "${stored##*/}"
    sourceEntry exported "${exported}"
    sourceSummary "the export from ${ _snapshotTimeStamp "${epoch}"; } (${ _snapshotAge "${epoch}"; })"
}

# ◇ A snapshot source's Restore hook (see Snapshot sources): saves its export, still encrypted, with its signature,
#   into the restore's directory for the source, after checking the signature.
#
# · ARGS
#
#   part (dir)  Its part of the backup.

snapshotRestore() {
    local part="$1"
    local file; file="${ sourceEntryValue file; }" || fail
    local keyFile; keyFile="${ sourceKeyFile; }"
    local signature; signature="${ findSignatureFile "${part}/${file}"; }" || fail "no signature for" path "${file}"
    verifyFileSignature "${keyFile}" "${part}/${file}" "${signature}" ||
        fail "the signature does not verify for" path "${file}"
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

_init_valt_snapshot() {
    require 'valt/source' 'valt/keys' 'valt/encrypt' 'valt/decrypt' 'valt/sign' 'rayvn/prompt'
    declare -gr _snapshotStoreDirName='valt-sources'
    declare -gA _snapshotTaken=() _snapshotTakenEpoch=() _snapshotFound=() # by source, from Open for Collect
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

# Outputs the running source's stored export, or nothing if there is none.

_snapshotStored() {
    local dir; dir="${ _snapshotStoreDir; }"
    local file
    local -a files=()
    for file in "${dir}"/*."${_ageFileExtension}"; do
        [[ -f ${file} ]] && files+=("${file}")
    done
    (( ${#files[@]} )) || return 0
    printf '%s\n' "${files[@]}" | sort | tail -n 1
}

# Looks for new exports with the source's Find hook; for the newest, asks whether to take it, and if so remembers it
# (with its time, and every export found, to delete) for _snapshotStoreExport. Args: name

_snapshotFindExport() {
    local name="$1"
    local -a found=()
    mapfile -t found < <(callSourceHook "${name}" Find)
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
        [[ -n ${epoch} ]] || epoch="${ _snapshotFileEpoch "${path}"; }"
        exports+=("${path}")
        (( epoch >= newestEpoch )) && { newest="${path}"; newestEpoch=${epoch}; }
    done
    [[ -n ${newest} ]] || return 0

    local description; description="${ callSourceHook "${ sourceName; }" Describe; }"
    local storeDir; storeDir="${ _snapshotStoreDir; }"

    # An export no newer than the stored copy never replaces it (the copy's file time is its export's)

    local previous; previous="${ _snapshotStored; }"
    if [[ -n ${previous} ]]; then
        local previousEpoch; previousEpoch="${ _snapshotFileEpoch "${previous}"; }"
        if (( newestEpoch <= previousEpoch )); then
            _snapshotOfferDelete "${name}" "${description}" "${previous}" exports
            return 0
        fi
    fi

    if ! sourceAssumeYes; then
        local choice
        show "Found a new export of" bold "${description}" glue ":" path "${newest}" \
             dim "(${ _snapshotAge "${newestEpoch}"; })"
        confirm "${ show "Encrypt it into" path "${storeDir}" bold "for this and later backups, and delete it?"; }" yes no choice ||
            fail "cancelled: no backup was made"
        (( choice == 0 )) || { show "Left it as it is."; return 0; }
    fi
    _snapshotTaken[${name}]="${newest}"
    _snapshotTakenEpoch[${name}]=${newestEpoch}
    _snapshotFound[${name}]="${ printf '%s\n' "${exports[@]}"; }"
}

# For exports found that are no newer than the stored copy: shows them and asks whether to delete them (yes, with
# valt backup --yes), and if so deletes them now: the store has the same or newer, so whatever happens to the backup,
# nothing is lost. Args: name description stored exportsRef

_snapshotOfferDelete() {
    local name="$1" description="$2" stored="$3"
    local -n _sodExportsRef=$4
    local found='an export' them='it' left='it as it is' path
    (( ${#_sodExportsRef[@]} > 1 )) && { found='exports'; them='them'; left='them as they are'; }
    show "Found ${found} of" bold "${description}" "no newer than the one stored" \
         dim "(${ tildePath "${stored}"; })" glue ":"
    for path in "${_sodExportsRef[@]}"; do
        show "   " path "${path}"
    done
    if ! sourceAssumeYes; then
        local choice
        confirm "Delete ${them}?" yes no choice || fail "cancelled: no backup was made"
        (( choice == 0 )) || { show "Left ${left}."; return 0; }
    fi
    _snapshotFound[${name}]="${ printf '%s\n' "${_sodExportsRef[@]}"; }"
    _snapshotDeleteExports "${name}"
}

# Deletes the exports Open found and you agreed to delete: no newer than the stored copy (from Open), or once the
# newest is stored (from Collect). Args: name

_snapshotDeleteExports() {
    local name="$1" path
    local -a exports; mapfile -t exports <<< "${_snapshotFound[${name}]}"
    for path in "${exports[@]}"; do
        rm -f "${path}" || fail "could not delete" path "${path}"
        show "Deleted the export" path "${path}"
    done
    unset "_snapshotFound[${name}]"
}

# Encrypts the export its Open took to the key, signs it and checks that it decrypts to the export, into the store;
# then deletes every export found and the older copy. Args: name

_snapshotStoreExport() {
    local name="$1"
    local newest="${_snapshotTaken[${name}]}" newestEpoch="${_snapshotTakenEpoch[${name}]}"
    local storeDir; storeDir="${ _snapshotStoreDir; }"
    local previous; previous="${ _snapshotStored; }"

    local extension="${newest##*/}"
    [[ ${extension} == *.* ]] && extension=".${extension##*.}" || extension=''
    local short; short="${ sourceName; }"; short="${short#*/}"
    local stamp; stamp="${ _snapshotTimeStamp "${newestEpoch}"; }"
    local output="${storeDir}/${short}-${stamp}${extension}.${_ageFileExtension}"
    local keyFile; keyFile="${ sourceKeyFile; }"
    local publicKey="${keyFile%."${valtPrivateKeySuffix}"}.${valtPublicKeySuffix}"
    assertFile "${publicKey}" "public key file"

    [[ -d ${storeDir} ]] || mkdir -p -m 700 "${storeDir}" || fail "could not make" path "${storeDir}"
    encrypt "${newest}" -R "${publicKey}" -o "${output}" || fail "could not encrypt" path "${newest}"
    touch -t "${ _snapshotTouchTime "${newestEpoch}"; }" "${output}" || fail # the copy's time is the export's, for its age
    signFile "${keyFile}" "${output}"
    _snapshotVerify "${newest}" "${output}" "${keyFile}"
    show "Encrypted it as" path "${output}"

    _snapshotDeleteExports "${name}"
    if [[ -n ${previous} && ${previous} != "${output}" ]]; then
        rm -f "${previous}"
        removeSignatureFiles "${previous}"
        show "Deleted the older copy" path "${previous}"
    fi
    return 0
}

# Fails, removing the output and its signature, unless it decrypts to the source. Args: source output keyFile

_snapshotVerify() {
    local source="$1" output="$2" keyFile="$3"
    local dir isRamBacked
    makeSecureTempDir dir isRamBacked
    if ! decrypt -i "${keyFile}" -o "${dir}/check" "${output}" || ! cmp -s "${source}" "${dir}/check"; then
        rm -f "${output}" "${dir}/check"
        removeSignatureFiles "${output}"
        fail "removed" path "${output}" glue error ", since it does not decrypt to" path "${source}"
    fi
    rm -f "${dir}/check"
}

_snapshotFileEpoch() {
    stat -c %Y "$1" 2> /dev/null || stat -f %m "$1"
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

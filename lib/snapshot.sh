#!/usr/bin/env bash

# Snapshot sources: backup sources (see valt/source) whose data only exists when you export it by hand, e.g. from an
# authenticator app. Their hooks call these functions.
# Use via: require 'valt/snapshot'

#@notes
# ## Snapshot sources
#
# Some data can only be exported by hand, e.g. an authenticator app's tokens, exported with a password from its
# settings and copied to the computer. A snapshot source keeps the newest export encrypted to your key, signed, in a
# store between backups, `~/valt-sources/PROJECT/NAME/`, which holds only encrypted, signed files:
#
# - On backup, snapshotOpen calls the source's one extra hook, `Find`, which outputs a line for each new export it
#   finds: its path, or, when the export's name holds a better time than its file's, that time (epoch seconds), a tab,
#   then its path. For the newest one, it asks whether to take it; then it encrypts it to your key, signs it, checks
#   that it decrypts to the export, and deletes every export found and the older copy in the store. It fails if the
#   store is still empty, and warns about a copy older than 90 days. snapshotCollect adds the copy to the backup.
# - On restore, snapshotRestore saves it, still encrypted, into the restore's directory for the source (see
#   sourceRestoreDir), with its signature checked: the source's note says how to open it, with `valt decrypt`.
#
# A snapshot source's hooks are then one line each, except Describe, Find and Note (see the 2fas source, valt/source-2fas):
#
#     sourceNameOpen()    { snapshotOpen "$@"; }
#     sourceNameSize()    { snapshotSize; }
#     sourceNameCollect() { snapshotCollect "$@"; }
#     sourceNameRestore() { snapshotRestore "$@"; }
#     sourceNameClose()   { snapshotClose "$@"; }
#     sourceNameLookup()  { return 1; }
#@end

# ◇ A snapshot source's Open hook (see Snapshot sources): on backup, takes a new export if there is one and you agree,
#   then fails if the store has none; on restore, checks that the backup has its copy.
#
# · ARGS
#
#   mode (string)  backup or restore.
#   [part] (dir)   Its part of the backup, on restore.

snapshotOpen() {
    local mode="$1" part="${2:-}"
    if [[ ${mode} == restore ]]; then
        local file; file="${ sourceEntryValue file; }" || fail
        assertFile "${part}/${file}" "${ sourceName; }'s export"
        return 0
    fi
    _snapshotTakeExport
    local stored; stored="${ _snapshotStored; }"
    local description; description="${ callSourceHook "${ sourceName; }" Describe; }"
    [[ -n ${stored} ]] || fail "${ sourceName; }: there is no export of ${description} to back up yet: make one," \
        "then run the backup again"
    local storedEpoch; storedEpoch="${ _snapshotFileEpoch "${stored}"; }"
    local days=$(( (EPOCHSECONDS - storedEpoch) / 86400 ))
    (( days > _snapshotMaxAgeDays )) &&
        warn "The ${description} export is ${days} days old: if they have changed since, make a new one."
    return 0
}

# ◇ A snapshot source's Size hook (see Snapshot sources): outputs the megabytes its stored export needs.

snapshotSize() {
    local stored; stored="${ _snapshotStored; }"
    if [[ -n ${stored} ]]; then
        du -sm "${stored}" | gawk '{ print $1 + 1 }'
    else
        echo 1
    fi
}

# ◇ A snapshot source's Collect hook (see Snapshot sources): copies its stored export and signature into the backup,
#   after checking the signature, and records the file and when it was exported.
#
# · ARGS
#
#   dir (dir)  Where to put them.

snapshotCollect() {
    local dir="$1"
    local stored; stored="${ _snapshotStored; }"
    [[ -n ${stored} ]] || fail "${ sourceName; }: no export is stored"
    local keyFile; keyFile="${ sourceKeyFile; }"
    verifyFileSignature "${keyFile}" "${stored}" "${stored}.${_signatureFileSuffix}" ||
        fail "the signature of ${ tildePath "${stored}"; } does not verify"
    cp -p "${stored}" "${stored}.${_signatureFileSuffix}" "${dir}/" || fail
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
    verifyFileSignature "${keyFile}" "${part}/${file}" "${part}/${file}.${_signatureFileSuffix}" ||
        fail "the signature of ${file} does not verify"
    local dir; dir="${ sourceRestoreDir; }"
    cp -p "${part}/${file}" "${part}/${file}.${_signatureFileSuffix}" "${dir}/" || fail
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

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'valt/snapshot' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_valt_snapshot() {
    require 'valt/source' 'valt/keys' 'valt/encrypt' 'valt/decrypt' 'valt/sign' 'rayvn/prompt'
    declare -gr _snapshotStoreDirName='valt-sources'
    declare -gri _snapshotMaxAgeDays=90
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

# Looks for new exports with the source's Find hook; for the newest, asks whether to take it, then encrypts, signs and
# verifies it into the store, and deletes every export found and the older copy.

_snapshotTakeExport() {
    local -a found=()
    mapfile -t found < <(callSourceHook "${ sourceName; }" Find)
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
        [[ -f ${path} ]] || { warn "${ sourceName; }: Find gave something that is not a file: '${path}'"; continue; }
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
            warn "Found an export of ${description} no newer than the one stored, so left it as it is:" \
                 "${ tildePath "${newest}"; }"
            return 0
        fi
    fi

    if ! sourceAssumeYes; then
        local choice
        show nl "Found a new export of" bold "${description}" glue ":" blue "${ tildePath "${newest}"; }" \
             dim "(${ _snapshotAge "${newestEpoch}"; })"
        confirm "Encrypt it into ${ tildePath "${storeDir}"; } for this and later backups, and delete it?" yes no choice ||
            fail "cancelled: no backup was made"
        (( choice == 0 )) || { show "Left it as it is."; return 0; }
    fi

    local extension="${newest##*/}"
    [[ ${extension} == *.* ]] && extension=".${extension##*.}" || extension=''
    local short; short="${ sourceName; }"; short="${short#*/}"
    local stamp; stamp="${ _snapshotTimeStamp "${newestEpoch}"; }"
    local output="${storeDir}/${short}-${stamp}${extension}.${_ageFileExtension}"
    local keyFile; keyFile="${ sourceKeyFile; }"
    local publicKey="${keyFile%."${valtPrivateKeySuffix}"}.${valtPublicKeySuffix}"
    assertFile "${publicKey}" "public key file"

    [[ -d ${storeDir} ]] || mkdir -p -m 700 "${storeDir}" || fail "could not make ${ tildePath "${storeDir}"; }"
    encrypt "${newest}" -R "${publicKey}" -o "${output}" || fail "could not encrypt ${ tildePath "${newest}"; }"
    touch -t "${ _snapshotTouchTime "${newestEpoch}"; }" "${output}" || fail # the copy's time is the export's, for its age
    signFile "${keyFile}" "${output}"
    _snapshotVerify "${newest}" "${output}" "${keyFile}"
    show "Encrypted it as" bold "${ tildePath "${output}"; }"

    for path in "${exports[@]}"; do
        rm -f "${path}" || fail "could not delete ${ tildePath "${path}"; }"
        show "Deleted the unencrypted export" bold "${ tildePath "${path}"; }"
    done
    if [[ -n ${previous} && ${previous} != "${output}" ]]; then
        rm -f "${previous}" "${previous}.${_signatureFileSuffix}"
        show "Deleted the older copy" bold "${ tildePath "${previous}"; }"
    fi
    return 0
}

# Fails, removing the output and its signature, unless it decrypts to the source. Args: source output keyFile

_snapshotVerify() {
    local source="$1" output="$2" keyFile="$3"
    local dir isRamBacked
    makeSecureTempDir dir isRamBacked
    if ! decrypt -i "${keyFile}" -o "${dir}/check" "${output}" || ! cmp -s "${source}" "${dir}/check"; then
        rm -f "${output}" "${output}.${_signatureFileSuffix}" "${dir}/check"
        fail "${ tildePath "${output}"; } does not decrypt to ${ tildePath "${source}"; }, so it was removed"
    fi
    rm -f "${dir}/check"
}

_snapshotFileEpoch() {
    stat -c %Y "$1" 2> /dev/null || stat -f %m "$1"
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
        echo "$(( seconds / 60 )) minutes old"
    elif (( seconds < 86400 )); then
        echo "$(( seconds / 3600 )) hours old"
    else
        echo "$(( seconds / 86400 )) days old"
    fi
}

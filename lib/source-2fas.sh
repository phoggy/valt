#!/usr/bin/env bash

# The 2fas backup source (see Backup sources in valt/source): 2FAS authenticator tokens, exported from the 2FAS app
# with a password (Settings → 2FAS Backup → Export) to a file such as 2fas-backup-20261119130716.2fas, then copied to
# your downloads directory (see downloadsDir, e.g. ~/Downloads). A snapshot source (see valt/snapshot).
# Use via: valt backup 2fas
#@internal

# ◇ The 2fas source's Requires hook: nothing beyond valt.

source2FASRequires() {
    :
}

# ◇ The 2fas source's Describe hook: what it backs up.

source2FASDescribe() {
    echo "2FAS authenticator tokens"
}

# ◇ The 2fas source's Settings hook: the password manager item that holds the export password.

source2FASSettings() {
    sourceSetting passwordItem vault-item "Which password manager item holds the 2FAS export password?"
}

# ◇ The 2fas source's Find hook (see Snapshot sources in valt/snapshot): the 2FAS exports in your downloads directory
#   (see downloadsDir), each with the time in its name, also if a browser or Finder added to it, e.g. ' (1)' or ' 2'.
#   Fails if that directory cannot be read, since a new export in it would be missed.

source2FASFind() {
    local file stamp epoch
    local downloads; downloads="${ downloadsDir; }"
    if [[ -d ${downloads} ]] && ! ls "${downloads}" &> /dev/null; then
        local hint=''
        [[ ${OSTYPE} == darwin* ]] &&
            hint=" Allow your terminal to, in System Settings → Privacy & Security → Files & Folders."
        error "could not look for a new 2FAS export in" path "${downloads}" glue error ", which cannot be read.${hint}"
        return 1
    fi
    for file in "${downloads}"/2fas-backup-*.2fas; do
        [[ -f ${file} ]] || continue
        stamp="${file##*/2fas-backup-}"
        if [[ ${stamp} =~ ^([0-9]{14})([^0-9].*)?\.2fas$ ]] &&
           epoch="${ ( compactTimeEpoch "${BASH_REMATCH[1]}" ) 2> /dev/null; }"; then # else not a time
            printf '%s\t%s\n' "${epoch}" "${file}"
        else
            echo "${file}"
        fi
    done
    return 0
}

# ◇ The 2fas source's Open hook (see snapshotOpen), saying how to make an export.
#
# · ARGS
#
#   mode (string)  backup or restore.
#   [part] (dir)   Its part of the backup, on restore.

source2FASOpen() {
    local item; item="${ sourceSettingValue passwordItem; }"
    local dir; dir="${ tildePath "${ downloadsDir; }"; }"
    local hint; hint="${ snapshotTransferHint; }"
    local how; how="${ show "To make a 2FAS export:" nl nl \
      "  1. In the 2FAS app, use Settings → 2FAS Backup → Export." nl \
      "  2. Use the password kept in your password manager item '" glue blue literal "${item}" glue "'." nl \
      "  3. Copy the file it makes (e.g. 2fas-backup-20261119130716.2fas) to" path "${dir}" glue ", ${hint}" nl \
      ; }"
    snapshotOpen -h "${how}" "$@"
}

# ◇ The 2fas source's Size hook (see snapshotSize).

source2FASSize() { snapshotSize; }

# ◇ The 2fas source's Collect hook (see snapshotCollect).
#
# · ARGS
#
#   dir (dir)  Where to put its data.

source2FASCollect() { snapshotCollect "$@"; }

# ◇ The 2fas source's Restore hook (see snapshotRestore).
#
# · ARGS
#
#   part (dir)  Its part of the backup.

source2FASRestore() { snapshotRestore "$@"; }

# ◇ The 2fas source's Note hook: how to open the restored export, and import it into 2FAS on a phone.
#
# · ARGS
#
#   part (dir)  Its part of the backup.

source2FASNote() {
    local file; file="${ snapshotRestoredFile; }"
    local name="${file##*/}"
    cat << EOF
The 2FAS export is saved, still encrypted to your key, as:

    ${ tildePath "${file}"; }

To restore the tokens to a phone:

1. Open it with the same key as the backup:

       valt decrypt ${name}

   which writes ${name%."${_ageFileExtension}"} (still encrypted by its export password).

2. Copy that .2fas file to the phone, ${ snapshotTransferHint; }.
3. Install 2FAS, then: Settings → 2FAS Backup → Import, and choose the file.
4. Enter the export password: it is in the password manager item '${ sourceSettingValue passwordItem; }'.
5. Delete the .2fas file from the computer and the phone.
EOF
}

# ◇ The 2fas source's Lookup hook: it knows nothing that other sources' settings name.
#
# · ARGS
#
#   kind (string)   What is looked up, e.g. vault-item.
#   value (string)  Its name.

source2FASLookup() { return 1; }

# ◇ The 2fas source's Close hook (see snapshotClose).
#
# · ARGS
#
#   mode (string)  backup or restore.

source2FASClose() { snapshotClose "$@"; }

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'valt/source-2fas' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_valt_source-2fas() {
    require 'valt/source' 'valt/snapshot'
}

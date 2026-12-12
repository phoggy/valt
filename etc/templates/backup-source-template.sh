#!/usr/bin/env bash
# rayvn:new lib/source-${newName}.sh

# The ${newName} backup source (see Backup sources in valt/source): TODO what it backs up. Its NAME, ${newName}, must be
# lowercase letters and digits only, or valt will not use it. As made, a snapshot source
# (see Snapshot sources in valt/snapshot), for data you export by hand: fill in Describe, Find and Note, and Settings if
# it needs any; replace any other hook's call to do that step differently (Collect and Restore must never ask a
# question or show a spinner: valt shows one, and holds back their output; they can add to its line with
# sourceProgress). Try it with:
#
#     valt sources ${projectName}
#     valt backup ${projectName}/${newName}
#
# Use via: valt backup ${projectName}/${newName}

# ◇ The ${newName} source's Requires hook: declares each command it needs that valt does not install, with
#   sourceRequirement, e.g. sourceRequirement mytool 'the MyTool CLI' --brew mytool --nix mytool --url URL. valt
#   offers to install any that are missing. With none, make it ':'.

source${newNameInitialCap}Requires() {
    :
}

# ◇ The ${newName} source's Describe hook: what it backs up, in one line.

source${newNameInitialCap}Describe() {
    echo "TODO: what ${newName} backs up"
}

# ◇ The ${newName} source's Settings hook: declares each setting with sourceSetting, which valt asks for once and
#   remembers. Settings name things, and must never be secrets. Give --choice VALUE DESCRIPTION for each likely value
#   to ask with a menu, and --other LABEL to allow one of your own too. With none, make it ':'.

source${newNameInitialCap}Settings() {
    sourceSetting passwordItem vault-item "Which password manager item holds the ${newName} export password?"
}

# ◇ The ${newName} source's Find hook (see Snapshot sources in valt/snapshot): outputs a line for each new export found,
#   its path; or, if its name holds a better time than its file's, that time (epoch seconds; see compactTimeEpoch), a
#   tab, then its path.

source${newNameInitialCap}Find() {
    local file
    local downloads; downloads="${ downloadsDir; }"
    for file in "${downloads}"/${newName}-export-*; do # TODO: where exports appear, and how they are named
        [[ -f ${file} ]] && echo "${file}"
    done
    return 0
}

# ◇ The ${newName} source's Open hook (see snapshotOpen), saying how to make an export.
#
# · ARGS
#
#   mode (string)  backup or restore.
#   [part] (dir)   Its part of the backup, on restore.

source${newNameInitialCap}Open() {
    local how="To make one, use the app's Export, then copy the file it makes to ${ tildePath "${ downloadsDir; }"; }," # TODO
    snapshotOpen -h "${how} ${ snapshotTransferHint; }." "$@"
}

# ◇ The ${newName} source's Size hook (see snapshotSize).

source${newNameInitialCap}Size() { snapshotSize; }

# ◇ The ${newName} source's Collect hook (see snapshotCollect).
#
# · ARGS
#
#   dir (dir)  Where to put its data.

source${newNameInitialCap}Collect() { snapshotCollect "$@"; }

# ◇ The ${newName} source's Restore hook (see snapshotRestore).
#
# · ARGS
#
#   part (dir)  Its part of the backup.

source${newNameInitialCap}Restore() { snapshotRestore "$@"; }

# ◇ The ${newName} source's Note hook: what is left to do by hand after a restore, e.g. how to open the export and
#   import it.
#
# · ARGS
#
#   part (dir)  Its part of the backup.

source${newNameInitialCap}Note() {
    local file; file="${ snapshotRestoredFile; }"
    cat << EOF
The ${newName} export is saved, still encrypted to your key, as ${ tildePath "${file}"; }. To recover from it:

1. Open it with the same key as the backup:

       valt decrypt ${file##*/}

2. TODO: e.g. import it into the app, with the password in the item '${ sourceSettingValue passwordItem; }'.
EOF
}

# ◇ The ${newName} source's Lookup hook: outputs where something another source's setting names is, or returns 1.
#
# · ARGS
#
#   kind (string)   What is looked up, e.g. vault-item.
#   value (string)  Its name.

source${newNameInitialCap}Lookup() { return 1; }

# ◇ The ${newName} source's Close hook (see snapshotClose).
#
# · ARGS
#
#   mode (string)  backup or restore.

source${newNameInitialCap}Close() { snapshotClose "$@"; }

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN '${projectName}/${libraryName}' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_${projectName}_${libraryName}() {
    require 'valt/source' 'valt/snapshot'
}

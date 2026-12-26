#!/usr/bin/env bash
# REQUIRES: typst Makes the paper keys of the README's quick start.

# The README's commands work as given

main() {
    init "$@"

    testQuickStart

    return 0
}

init() {
    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done

    declare -gx HOME; HOME="${ makeTempDir; }"
    unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME VALT_KEY_FILE
    declare -gx rayvnTest_ValtKeyPassphrase='ribbon corridor gravel unbuckle mosaic salvage'
    declare -gx rayvnTest_NoDisplay=1
    declare -gx USER='alex' # which the first key is named by; there is none in a container
}

# The quick start's lines, run in order, all succeed, and do what their comments say. Without a terminal, setup cannot ask
# its questions, so valt keys, which it runs, is run instead.

testQuickStart() {
    local -a lines
    mapfile -t lines < <(gawk '/^## /{ in_ = /^## Quick Start/ } in_ && /^```/ { if (code) exit; code = 1; next } in_ && code' "${valtHome}/README.md")
    (( ${#lines[@]} >= 6 )) || fail "the quick start was not found: ${lines[*]}"

    mkdir -p "${HOME}/.config/valt" "${HOME}/docs" "${HOME}/work" || fail
    cp "${valtHome}/samples/key-info.json" "${HOME}/.config/valt/" || fail
    echo 'a note' > "${HOME}/docs/note.txt"
    cd "${HOME}/work" || fail
    echo 'my taxes' > taxes.pdf

    local line output
    for line in "${lines[@]}"; do
        line="${line%%  *#*}"
        case "${line}" in
            'valt setup') line='valt keys' ;;
            *USER-TIMESTAMP.valt*)
                local -a archives=(*.valt)
                line="${line//USER-TIMESTAMP.valt/"${archives[0]}"}"
                ;;
        esac
        echo "running: ${line}"
        output="${ bash -c "${line}" 2>&1 < /dev/null; }" || fail "'${line}' failed: ${output}"
    done

    local keys="${HOME}/.config/valt" file
    for file in "${keys}/work.key" "${keys}/work.pub" taxes.pdf taxes.pdf.age taxes.pdf.age.minisig2; do assertFile "${file}"; done
    (( ${ find "${keys}" -name '*.pdf' | wc -l; } >= 2 )) || fail "each key must have a paper key: ${ ls "${keys}"; }"
    assertEqual 'my taxes' "${ cat t.pdf; }"
    assertEqual 'a note' "${ cat note.txt; }"
}

source rayvn.up 'rayvn/test' 'valt/keys'
main "$@"

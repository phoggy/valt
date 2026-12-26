#!/usr/bin/env bash

# The paper key's personal information (the key info file), and filling it in.
# From a web page or an editor; also checks the file, and converts the key.info file earlier versions of valt used.
# Use via: require 'valt/key-info'

#@notes
# ## Key Info File Format
#
# The key info file, key-info.json in the valt config directory, is JSON: the letter's greeting, closing and author,
# the people who can help (contacts, each with a name and the ways to reach them, each with a type and a value) and
# notes. Any other values are kept, for a custom paper key template:
#
#     {
#       "greeting": "Greetings,",
#       "closing": "I hope you never need this!",
#       "author": "Bob Barker",
#       "contacts": [
#         { "name": "Aunt Martha", "ways": [ { "type": "phone", "value": "+44 791 112 4456", "preferred": true },
#                                            { "type": "address", "value": "1 Park Row, Leeds LS1 5AB, UK" } ] }
#       ],
#       "notes": [ "The passphrase is in the envelope in the fire safe." ]
#     }
#
# A way's type is phone, email, social or address. One of a person's ways may be marked preferred, the one to try
# first. An optional authorShortName is how the paper key refers to the author after first giving their full name
# (default: the first word of it), e.g. a nickname, or the given name of a name with the family name first.
#@end

# ◇ Writes the key info web page (a single HTML file with no network access) to a directory, with the current values
#   from the key info file filled in, so that it can be opened in a browser. The page's Save button downloads
#   valt-key-info-ID.json (ID being unique to this page), encrypted with one-time keys that are also embedded in the
#   page, for decryptKeyInfoDownload. The paper key's fonts are embedded too, for the page's preview of the letter
#   (browsers do not load fonts from beside a local page). A copy of the guide installed with valt (see 'valt/guide'),
#   which explains what the page asks for, is written beside it, for the page's links to it.
#
# · ARGS
#
#   keyInfoFile (string)   Path to the key info file; it need not exist.
#   dir (dir)              Directory to write the page to.
#   resultRef (stringRef)  Name of the var to receive the page path.
#   keysRef (stringRef)    Name of the var to receive the page's id and one-time keys, for waitForKeyInfoDownload and
#                          decryptKeyInfoDownload.
#   expires (int)          When the page expires, in epoch seconds: after that it no longer saves.

newKeyInfoPage() {
    local keyInfoFile_="$1" dir_="$2"
    local -n pageRef_=$3
    local -n keysRef_=$4
    local expires_=$5
    local pageFile_="${dir_}/key-info.html"
    local html_; readFile "${_keyInfoPageFile}" html_ || fail
    local json_; captureSecret json_ _pageKeyInfoJson "${keyInfoFile_}" || fail
    local lessThan_='\u003c' # so that a value cannot end the script element, or start a comment in it
    json_="${json_//</"${lessThan_}"}"
    local jsonScript_="<script id=\"key-info-data\" type=\"application/json\">${json_}</script>"
    html_="${html_/'<script id="key-info-data" type="application/json">{}</script>'/"${jsonScript_}"}"

    local id_ encryptionKey_ macKey_
    captureSecret id_ _randomHex 4 || fail
    printf -v id_ '%06d' $(( 16#${id_} % 1000000 )) || fail
    captureSecret encryptionKey_ _randomHex 32 || fail
    captureSecret macKey_ _randomHex 32 || fail
    local keysJson_="{\"id\":\"${id_}\",\"encryptionKey\":\"${encryptionKey_}\",\"macKey\":\"${macKey_}\",\"started\":${EPOCHSECONDS},\"expires\":${expires_}}"
    local keysScript_="<script id=\"key-info-keys\" type=\"application/json\">${keysJson_}</script>"
    _copyGuide "${dir_}/guide.html" # linked to
    html_="${html_//GUIDE_URL/guide.html}"
    html_="${html_/'<script id="key-info-keys" type="application/json">{}</script>'/"${keysScript_}"}"

    local fontsPlaceholder_='<style id="key-info-fonts"></style>'
    {
        printf '%s' "${html_%%"${fontsPlaceholder_}"*}"
        _keyInfoFontsStyle
        printf '%s\n' "${html_#*"${fontsPlaceholder_}"}"
    } > "${pageFile_}" || fail "could not write" path "${pageFile_}"
    pageRef_="${pageFile_}"
    keysRef_="${id_} ${encryptionKey_} ${macKey_}"
}

# ◇ Writes the key info file's values to a file for editing by hand: pretty printed, with every value the page edits.
#   Those not yet set are filled with short placeholders in angle brackets that say what goes there, e.g.
#   "<your full name, e.g. Bob Barker>", and if there is no one yet, a sample person with each type of way to reach
#   them, so that the file explains itself. Placeholders left in are dropped on saving (see tidyKeyInfoDraft).
#
# · ARGS
#
#   keyInfoFile (string)  Path to the key info file; it need not exist.
#   draftFile (string)    Path to write the draft to (best in secure temp storage).

newKeyInfoDraft() {
    local keyInfoFile="$1" draftFile="$2"
    migrateLegacyKeyInfo "${keyInfoFile}"
    local existing='{}'
    [[ -f ${keyInfoFile} ]] && captureSecret existing _keyInfoObject "${keyInfoFile}"
    local page; captureSecret page _pageKeyInfoJson "${keyInfoFile}" || fail
    jq --slurpfile pages <(printf '%s' "${page}") "${_keyInfoJq}"' # not an argument, which other users can see
        def orPlaceholder($placeholder): if text then . else $placeholder end;
        $pages[0] + del(.greeting, .closing, .author, .authorShortName, .contacts, .notes)
        | .greeting |= orPlaceholder("<e.g. Greetings,>")
        | .closing |= orPlaceholder("<e.g. I hope you never need this!>")
        | .author |= orPlaceholder("<your full name, e.g. Bob Barker>")
        | .authorShortName |= orPlaceholder("<optional: what the instructions call you after your full name, e.g. a nickname>")
        | if (.contacts | length) > 0 then . else .contacts = [{
              name: "<someone who has agreed to help, with computer skills, e.g. Pat Helper>",
              ways: [{type: "phone", value: "<phone number>", preferred: true},
                     {type: "email", value: "<email address>"},
                     {type: "social", value: "<e.g. @pat on Signal>"},
                     {type: "address", value: "<postal address>"}]}] end
        | if (.notes | length) > 0 then . else
              .notes = ["<optional: anything else the reader should know, e.g. where to find the passphrase>"] end
    ' < <(printf '%s' "${existing:-{\}}") > "${draftFile}" || fail "could not write" path "${draftFile}"
}

# ◇ Tidies a key info file edited by hand, as the page does on save: placeholders left in (values in angle brackets,
#   see newKeyInfoDraft) are emptied, then ways with no value, people with no name or way, empty notes and an empty
#   short name are dropped. Leaves a file that is not valid JSON alone, for keyInfoProblems to report.
#
# · ARGS
#
#   draftFile (file)  The edited file.

tidyKeyInfoDraft() {
    local draftFile="$1"
    jq -e 'type == "object"' "${draftFile}" > /dev/null 2>&1 || return 0
    local tidy; captureSecret tidy jq "${_keyInfoJq}"'
        walk(if type == "string" and test("^\\s*<.*>\\s*$"; "s") then "" else . end)
        | .contacts = [(.contacts // [])[]? | .ways = [(.ways // [])[]? | select(.value | text)]
                     | select(if .name | text then true else .ways | length > 0 end)]
        | if .notes | type == "array" then .notes = [.notes[] | select(type != "string" or text)] else . end
        | if (.authorShortName // "") | text then . else del(.authorShortName) end
    ' "${draftFile}" || fail "could not read" path "${draftFile}"
    printf '%s\n' "${tidy}" > "${draftFile}" || fail "could not write" path "${draftFile}"
}

# ◇ Decrypts the key info page's download, written with the one-time keys from newKeyInfoPage, into a file for
#   importKeyInfo. Fails, decrypting nothing, unless the download was made with those keys and is unchanged.
#
# · ARGS
#
#   downloadFile (file)  The downloaded valt-key-info.json.
#   keys (string)        The page's id and keys, from newKeyInfoPage.
#   outputFile (string)  Path to write the decrypted JSON to (best in secure temp storage).

decryptKeyInfoDownload() {
    local downloadFile="$1" keys="$2" outputFile="$3"
    local encryptionKey macKey
    read -r _ encryptionKey macKey <<< "${keys}"
    local name; name="${ tildePath "${downloadFile}"; }"
    jq -e '.format == "valt-key-info-encrypted" and .version == 1 and (.iv | type == "string")
           and (.ciphertext | type == "string") and (.mac | type == "string")' "${downloadFile}" > /dev/null 2>&1 \
        || fail "${name} is not from the key info page"
    local iv ciphertext mac
    iv="${ jq -r '.iv' "${downloadFile}"; }" || fail
    ciphertext="${ jq -r '.ciphertext' "${downloadFile}"; }" || fail
    mac="${ jq -r '.mac' "${downloadFile}"; }" || fail
    [[ ${iv} =~ ^[0-9a-f]{32}$ ]] || fail "${name} is not from the key info page"

    # Check the MAC before decrypting anything. (The keys are briefly visible to this user's processes, e.g. with ps,
    # as openssl arguments; they are used once, for a file that only this user can read.)

    local expected; expected="${ printf '%s' "${iv}.${ciphertext}" | openssl dgst -sha256 -hmac "${macKey}" -r; }" \
        || fail "could not check ${name}"
    [[ ${expected%% *} == "${mac}" ]] || fail "${name} was not saved by this key info page, or has been changed"
    printf '%s' "${ciphertext}" | base64 -d | openssl enc -d -aes-256-cbc -K "${encryptionKey}" -iv "${iv}" \
        > "${outputFile}" 2> /dev/null || fail "could not decrypt ${name}"
}

# ◇ Opens the key info page in the default web browser (see openLocalPage in 'valt/guide'). The page must not be on a
#   volume macOS hides from Finder (as rayvn's temp storage is): browsers cannot be given files there.
#
# · ARGS
#
#   pageFile (file)  The page, from newKeyInfoPage.

openKeyInfoPage() {
    local pageFile="$1"
    openLocalPage "${pageFile}"
}

# ◇ Waits for the key info page's download (valt-key-info-ID.json, or a browser's renamed copy such as
#   'valt-key-info-ID (1).json') to appear in a directory after a marker file was created, and outputs its path. If
#   there are several, the most recently modified is used. Downloads from other pages, or from before the marker, are
#   ignored. Checks twice a second (see findKeyInfoDownload), without a prompt: at a terminal, use waitFor in
#   'rayvn/prompt' with findKeyInfoDownload instead, for the time left and ESC to stop.
#
# · ARGS
#
#   downloadsDir (dir)  The browser's downloads directory.
#   markerFile (file)   A file created before the page was opened; only downloads newer than it count.
#   keys (string)       The page's id and keys, from newKeyInfoPage.
#   deadline (int)      When to stop waiting, in epoch seconds.
#
# · RETURNS
#
#   0  a download was found
#   1  the deadline passed first

waitForKeyInfoDownload() {
    local downloadsDir="$1" markerFile="$2" keys="$3" deadline=$4
    local found=''
    while ! findKeyInfoDownload "${downloadsDir}" "${markerFile}" "${keys}" found; do
        (( EPOCHSECONDS < deadline )) || return 1
        sleep 0.5
    done
    echo "${found}"
}

# ◇ Looks once for the key info page's download (see waitForKeyInfoDownload), e.g. as the check for waitFor in
#   'rayvn/prompt'.
#
# · ARGS
#
#   downloadsDir (dir)       The browser's downloads directory.
#   markerFile (file)        A file created before the page was opened; only downloads newer than it count.
#   keys (string)            The page's id and keys, from newKeyInfoPage.
#   resultVar (stringRef)    Name of the var to receive the download's path.
#
# · RETURNS
#
#   0  a download was found
#   1  none yet

findKeyInfoDownload() {
    local downloadsDir_="$1" markerFile_="$2" keys_="$3"
    local -n downloadRef_=$4
    local id_="${keys_%% *}"
    local file_ newest_=''

    # The most recently modified of the downloads made since the marker, e.g. if the page was saved twice

    while IFS= read -r -d '' file_; do
        [[ -z ${newest_} || ${file_} -nt ${newest_} ]] && newest_="${file_}"
    done < <(find "${downloadsDir_}" -maxdepth 1 -type f -name "valt-key-info-${id_}*.json" -newer "${markerFile_}" \
                 -print0 2> /dev/null)
    [[ -n ${newest_} ]] || return 1
    sleep 0.5 # let the browser finish writing it
    downloadRef_="${newest_}"
}

# ◇ Succeeds if a decrypted key info download is the page's Cancel, rather than its Save.
#
# · ARGS
#
#   jsonFile (file)  The decrypted download, from decryptKeyInfoDownload.

isKeyInfoCancel() {
    jq -e '.cancelled == true' "$1" > /dev/null 2>&1
}

# ◇ Imports the key info page's JSON into the key info file, which is replaced. Values in an existing key info file other
#   than those the page sets (e.g. for a custom template) are kept.
#
# · ARGS
#
#   jsonFile (file)       The downloaded JSON.
#   keyInfoFile (string)  Path to the key info file to write.

importKeyInfo() {
    local jsonFile="$1" keyInfoFile="$2"
    assertFile "${jsonFile}"
    jq -e "${_keyInfoJq}"' isValidDownload' "${jsonFile}" > /dev/null 2>&1 \
        || fail "not valid key info:" path "${jsonFile}"
    local existing='{}'
    [[ -f ${keyInfoFile} ]] && captureSecret existing _keyInfoObject "${keyInfoFile}"
    local temp="${keyInfoFile}.new"
    jq --slurpfile existing <(printf '%s' "${existing:-{\}}") "${_keyInfoJq}"' # not an argument, which other users can see
        (normalized | {greeting, closing, author}
                      + (if (.authorShortName // "") | text then {authorShortName: (.authorShortName | oneLine)} else {} end)
                      + {contacts, notes})
        + ($existing[0] | del(.greeting, .closing, .author, .authorShortName, .contacts, .notes))
    ' "${jsonFile}" > "${temp}" || fail "could not write ${temp}"
    chmod 600 "${temp}" && mv "${temp}" "${keyInfoFile}" || fail "could not write" path "${keyInfoFile}"
}

# ◇ Outputs the key info file's values as compact JSON with sorted keys, or nothing if it does not exist, so that two
#   versions can be compared by value whatever their layout.
#
# · ARGS
#
#   keyInfoFile (string)  Path to the key info file.

keyInfoValues() {
    local keyInfoFile="$1"
    [[ -f ${keyInfoFile} ]] || return 0
    jq -cS . "${keyInfoFile}" 2> /dev/null || cat "${keyInfoFile}"
}

# ◇ Outputs what the key info file still needs before a paper key can be made from it, one item per line (e.g. 'a
#   greeting'), or nothing if it is complete.
#
# · ARGS
#
#   keyInfoFile (string)  Path to the key info file; it need not exist.

keyInfoProblems() {
    local keyInfoFile="$1"
    migrateLegacyKeyInfo "${keyInfoFile}"
    if [[ ! -f ${keyInfoFile} ]]; then
        echo "your information, from 'valt key-info'"
    elif ! jq -e . "${keyInfoFile}" > /dev/null 2>&1; then
        echo "valid JSON in ${ tildePath "${keyInfoFile}"; }"
    else
        jq -r "${_keyInfoJq}"' problems[]' "${keyInfoFile}"
    fi
}

# ◇ Succeeds if the key info file is complete, so that a paper key can be made from it (see keyInfoProblems).
#
# · ARGS
#
#   keyInfoFile (string)  Path to the key info file; it need not exist.

isKeyInfoComplete() {
    [[ -z ${ keyInfoProblems "$1"; } ]]
}

# ◇ Converts the key.info file that earlier versions of valt used (a bash file, in the same directory) to the key info
#   file, if that does not exist yet, keeping the old file as key.info.bak. Each contact's ways are split out, their
#   types guessed as the key info page does. Values that are still the old template's samples are left out, unless the
#   file was marked completed. Says so on stderr when it converts. Only converts to the shared key info file
#   (key-info.json), never to a key's own (see keyInfoFileFor in 'valt/paper-keys').
#
# · ARGS
#
#   keyInfoFile (string)  Path to the key info file.

migrateLegacyKeyInfo() {
    local keyInfoFile="$1"
    local legacyFile; legacyFile="${ dirName "${keyInfoFile}"; }/key.info"
    [[ -f ${keyInfoFile} || ! -f ${legacyFile} ]] && return 0
    [[ ${ baseName "${keyInfoFile}"; } == "${_sharedKeyInfoFileName}" ]] || return 0 # not a key's own (see paper-keys)
    local json; captureSecret json _legacyKeyInfoJson "${legacyFile}" || fail "could not convert" path "${legacyFile}"
    local temp="${keyInfoFile}.new"
    printf '%s' "${json}" | jq . > "${temp}" && chmod 600 "${temp}" && mv "${temp}" "${keyInfoFile}" \
        || fail "could not write" path "${keyInfoFile}"
    mv "${legacyFile}" "${legacyFile}.bak" || fail "could not rename" path "${legacyFile}"
    show "Converted" path "${legacyFile}" "to" path "${keyInfoFile}" \
         glue "; the old file is now" path "${legacyFile}.bak" glue "." >&2
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'valt/key-info' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

# Key info, and the page's one-time keys, are captured with captureSecret, and key info is piped to jq, as bash also
# keeps here-strings of 64 KB or more in a file in TMPDIR (on macOS, where that is on disk).

_init_valt_key-info() {
    require 'rayvn/config' 'valt/guide'
    declare -gr _sharedKeyInfoFileName='key-info.json' # the only one converted to (see migrateLegacyKeyInfo)
    declare -gr _keyInfoPageFile="${valtHome}/etc/key-info.html"

    # jq definitions for the key info file and the page's download. A way's type guess (wayType) matches the page's.

    declare -gr _keyInfoJq='
        def wayTypes: ["phone", "email", "social", "address"];
        def text: type == "string" and (gsub("\\s"; "") | length > 0);
        def isValidDownload:
            (.greeting, .closing, .author | text)
            and (.contacts | type == "array" and length > 0 and all(
                (.name | text) and (.ways | type == "array" and length > 0
                                    and all((.type as $t | wayTypes | index($t)) and (.value | text)
                                            and ((.preferred // false) | type == "boolean")))))
            and ((.notes // []) | type == "array" and all(type == "string"))
            and ((.authorShortName // "") | type == "string");
        def oneLine: gsub("\\s*\n\\s*"; " ") | gsub("^\\s+|\\s+$"; "");
        def normalized:
            .greeting |= oneLine | .closing |= oneLine | .author |= oneLine
            | .contacts |= map({name: (.name | oneLine),
                                ways: (reduce .ways[] as $way ({ways: [], preferred: false};
                                           ($way.preferred == true and (.preferred | not)) as $first
                                           | .ways += [{type: $way.type, value: ($way.value | oneLine)}
                                                       + (if $first then {preferred: true} else {} end)]
                                           | .preferred = (.preferred or $first)) | .ways)})
            | .notes = [(.notes // [])[] | oneLine | select(length > 0)];
        def problems:
            [ (if (.greeting | text) then empty else "a greeting" end),
              (if (.closing | text) then empty else "a closing line" end),
              (if (.author | text) then empty else "your name (the signature)" end),
              (if (.contacts | type == "array" and length > 0) then empty else "at least one person who can help" end),
              ((.contacts // []) | if type == "array" then to_entries[] else empty end
               | select((.value.name | text | not)
                        or ([(.value.ways // [])[]? | select(.value | text)] | length == 0)
                        or ([(.value.ways // [])[]? | .type as $t | wayTypes | index($t)] | any(. == null)))
               | "a name and a way (phone, email, social or address) to reach person \(.key + 1)") ];
        def wayType:
            if test("^[^\\s@]+@[^\\s@]+$") then "email"
            elif test("^\\+?[\\d\\s().-]+$") and (gsub("\\D"; "") | length >= 7) then "phone"
            elif test("^https?://\\S+$") or test("^([A-Za-z]+\\s+)?@[\\w.-]+$") then "social"
            else "address" end;
        def parseContact:
            (index(": ")) as $at
            | (if $at != null and $at > 0 then [.[:$at], .[$at + 2:]] else ["", .] end) as [$name, $rest]
            | {name: $name, ways: ([$rest | splits("\\s*,\\s*") | select(length > 0)]
                                   | reduce .[] as $part ([]; ($part | wayType) as $type
                                       | if $type == "address" and length > 0 and .[-1].type == "address"
                                         then .[-1].value += ", " + $part else . + [{type: $type, value: $part}] end))};
    '
    declare -gr _keyInfoFontsDir="${valtHome}/etc/fonts"
    # family (_ for space), file, format, weight (- for a range) and style of each font the page's preview uses
    declare -gr _keyInfoFonts="Google_Sans_Flex GoogleSansFlex[ROND,opsz,slnt,wdth,wght].ttf ttf 100-1000 normal
Shantell_Sans Shantell_Sans-Normal-Regular.otf otf 400 normal
Shantell_Sans Shantell_Sans-Normal-Regular_Italic.otf otf 400 italic
Yellowtail Yellowtail-Regular.ttf ttf 400 normal"
}

# Outputs a style element with the paper key's fonts, as used by the key info page's preview, embedded as data URLs.

_keyInfoFontsStyle() {
    local family file format weight style cssFormat
    echo '<style id="key-info-fonts">'
    while read -r family file format weight style; do
        cssFormat=truetype
        [[ ${format} == otf ]] && cssFormat=opentype
        printf '@font-face { font-family: "%s"; font-weight: %s; font-style: %s; src: url(data:font/%s;base64,' \
               "${family//_/ }" "${weight/-/ }" "${style}" "${format}"
        base64 < "${_keyInfoFontsDir}/${file}" | tr -d '\n' || fail "could not read" path "${file}"
        printf ') format("%s"); }\n' "${cssFormat}"
    done <<< "${_keyInfoFonts}"
    echo '</style>'
}

# Copies the guide installed with valt to a file, writable (in the Nix store it is not), replacing any copy there.

_copyGuide() {
    local file="$1"
    rm -f "${file}" && cp "${ valtGuideFile; }" "${file}" && chmod 644 "${file}" \
        || fail "could not copy the guide to" path "${file}"
}

# Outputs the key info file's JSON on one line, or {} if it is not an object.

_keyInfoObject() {
    jq -c 'if type == "object" then . else {} end' "$1" 2> /dev/null
}

# Outputs the key info file's values that the page edits, as compact JSON with defaults for any that are missing.

_pageKeyInfoJson() {
    local keyInfoFile="$1"
    migrateLegacyKeyInfo "${keyInfoFile}"
    local json='{}'
    [[ -f ${keyInfoFile} ]] && captureSecret json _keyInfoObject "${keyInfoFile}"
    jq -c '{greeting: (.greeting // ""), closing: (.closing // ""), author: (.author // ""),
            authorShortName: (.authorShortName // ""),
            contacts: [(.contacts // [])[]? | {name: (.name // ""),
                                               ways: [(.ways // [])[]? | {type, value}
                                                      + (if .preferred == true then {preferred: true} else {} end)]}],
            notes: [(.notes // [])[]? | tostring]}' < <(printf '%s' "${json:-{\}}")
}

# Outputs a key.info file (the bash format earlier versions of valt used) as key info JSON. Runs in a subshell, so that
# the file's variables do not leak. Its own variables start with '_', which sourceConfigFile does not allow in the file's.

_legacyKeyInfoJson() (
    # Names that start with '_', as the file can set any other

    local _file="$1"
    local -a _names=()
    local _line _name
    while IFS= read -r _line; do
        [[ ${_line} =~ ^([A-Za-z][A-Za-z0-9_]*)= ]] || continue
        _name="${BASH_REMATCH[1]}"
        [[ ${_name} =~ ${_cfgReservedNames} ]] && continue # one that sourceConfigFile does not set
        memberOf "${_name}" _names || _names+=("${_name}")
    done < "${_file}"

    # Only the file's values are wanted, not those of variables with the same names, e.g. in the environment

    (( ${#_names[@]} )) && unset -v "${_names[@]}"
    sourceConfigFile "${_file}"

    # Each value as JSON: arrays as lists (notes always one), others as strings, leaving out 'completed'. jq gets them in
    # pipes, since other users can see its arguments

    local _json='{}' _value
    for _name in "${_names[@]}"; do
        [[ ${_name} == completed || ! -v ${_name} ]] && continue
        local -n _valueRef="${_name}"
        if [[ ${_valueRef@a} == *a* ]]; then
            captureSecret _value jq -Rs 'split("\u0000")[:-1]' \
                < <( (( ${#_valueRef[@]} )) && printf '%s\0' "${_valueRef[@]}") || return 1
        elif [[ ${_name} == notes ]]; then
            captureSecret _value jq -Rs 'if . == "" then [] else [.] end' < <(printf '%s' "${_valueRef}") || return 1
        else
            captureSecret _value jq -Rs . < <(printf '%s' "${_valueRef}") || return 1
        fi
        unset -n _valueRef
        captureSecret _json jq --arg name "${_name}" --slurpfile value <(printf '%s' "${_value}") '.[$name] = $value[0]' \
            < <(printf '%s' "${_json}") || return 1
    done

    # Contacts' ways split out, and, unless completed, the old template's samples left out

    jq --arg completed "${completed:-}" "${_keyInfoJq}"'
        .contacts = [(.contacts // [])[] | select(length > 0) | parseContact]
        | if $completed == "yes" then . else
              (if .greeting == "Greetings," then .greeting = "" else . end)
              | (if .closing == "I hope you never need this!" then .closing = "" else . end)
              | (if .author == "Bob Barker" then .author = "" else . end)
              | (if [.contacts[].name] == ["Billy Bob", "Aunt Martha"] then .contacts = [] else . end)
          end
        | {greeting: (.greeting // ""), closing: (.closing // ""), author: (.author // ""), contacts,
           notes: (.notes // [])} + del(.greeting, .closing, .author, .contacts, .notes)
    ' < <(printf '%s' "${_json}")
)

# Outputs count random bytes as hex.

_randomHex() {
    local count=$1
    od -An -tx1 -N "${count}" /dev/urandom | tr -d ' \n'
}

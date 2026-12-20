#!/usr/bin/env bash

# valt's guide to keys, passphrases and the paper key (etc/guide.html): installed with valt, so that it can be read
# offline and matches the version installed. Opening it, the essentials for when it cannot be opened, and the web
# site's copy, which is made from it.
# Use via: require 'valt/guide'

# ◇ Output the path of the guide installed with valt.

valtGuideFile() {
    echo "${_valtGuideFile}"
}

# ◇ Output the path of the user's copy of the guide installed with valt (guide.html in the valt config directory),
#   updating it first if it differs. Browsers are given the copy: macOS cannot open files for them on a volume hidden
#   from Finder, as the Nix store is.

valtGuideCopy() {
    local copy; copy="${ configDirPath -p valt 'guide.html'; }"
    if ! cmp -s "${_valtGuideFile}" "${copy}"; then
        ensureDir "${ dirName "${copy}"; }"
        rm -f "${copy}" && cp "${_valtGuideFile}" "${copy}" && chmod 644 "${copy}" \
            || fail "could not copy the guide to" path "${copy}" # writable: in the Nix store it is not
    fi
    echo "${copy}"
}

# ◇ Open the guide installed with valt (its copy: see valtGuideCopy) in the default web browser, and note that it has
#   been seen (see valtGuideSeen). Fails if it cannot be opened here, e.g. in an SSH session (see showGuideEssentials).

openValtGuide() {
    local copy; copy="${ valtGuideCopy; }" || return 1
    openLocalPage "${copy}" || return 1
    touch "${ configDirPath -p valt 'guide.seen'; }" || true # only a note: the welcome offers the guide again without it
}

# ◇ Succeeds if the guide has been opened in a browser here, by openValtGuide (as 'valt guide' and the welcome do).
#   Showing its essentials, or where to read it, does not count.

valtGuideSeen() {
    [[ -f ${ configDirPath -p valt 'guide.seen'; } ]]
}

# ◇ Open a local web page (an HTML file) in the default web browser, rather than whatever application opens HTML files:
#   on macOS, the app registered for https links, since the page's own file type may be handled by another app (e.g. an
#   editor). Fails if there is no display to show it on, e.g. in an SSH session (see canOpenUrls). The page must not be
#   on a volume macOS hides from Finder: browsers cannot be given files there.
#
# · ARGS
#
#   pageFile (file)  The page.

openLocalPage() {
    local pageFile="$1"
    canOpenUrls || return 1
    if [[ ${OSTYPE} == darwin* ]]; then
        open -b "${ _defaultBrowserBundleId; }" "${pageFile}"
    else
        xdg-open "${pageFile}"
    fi
}

# ◇ Show the essentials of the guide, and where to read all of it: for when it cannot be opened, e.g. in an SSH session.

showGuideEssentials() {
    show "First, the essentials:" nl
    showList "${ show "Your" bold "private key" "decrypts your files. It is itself encrypted with your" \
                     bold "passphrase" glue ", so both are needed."; }" \
             "${ show "The" bold "paper key" "is a printed backup of it, with instructions and the people who can help."; }" \
             "${ show "Write the passphrase on the paper key or, more securely, keep it elsewhere and say where in the" \
                     "notes."; }" \
             "${ show "If the passphrase is lost, the files" bold "cannot be recovered" glue ", by anyone."; }"
    echo
    show "The guide explains these, and what makes a passphrase strong. Read it on this computer or online:" nl
    show "    " path "${ tildePath "${ valtGuideCopy; }"; }"
    show "    " url "${valtGuideUrl}"
}

# ◇ Write the guide for valt's web site (a Jekyll page): the part of the guide installed with valt between its guide
#   markers, wrapped in etc/guide-site-head.html (its front matter and styles) and etc/guide-site-tail.html (its
#   script).
#
# · ARGS
#
#   outputFile (string)  Path to write the guide to, e.g. guide/index.html in the pages dir.

writeSiteGuide() {
    local outputFile="$1"
    local sections
    sections="${ gawk '/^<!-- guide:end -->$/ { inGuide = 0 } inGuide { print } /^<!-- guide:begin -->$/ { inGuide = 1 }' \
        "${_valtGuideFile}"; }" || fail "could not read" path "${_valtGuideFile}"
    [[ ${sections} == *'id="understand"'*'id="strength"'*'id="detail"'* ]] \
        || fail "the guide's sections were not found between its markers in" path "${_valtGuideFile}"
    ensureDir "${ dirName "${outputFile}"; }"
    {
        cat "${_valtGuideSiteHead}" || fail
        printf '%s\n' "${sections}"
        cat "${_valtGuideSiteTail}" || fail
    } > "${outputFile}" || fail "could not write" path "${outputFile}"
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'valt/guide' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_valt_guide() {
    declare -grx valtGuideUrl='https://rayvn.ink/valt/guide/' # the web site's copy (see writeSiteGuide)
    declare -gr _valtGuideFile="${valtHome}/etc/guide.html"
    declare -gr _valtGuideSiteHead="${valtHome}/etc/guide-site-head.html"
    declare -gr _valtGuideSiteTail="${valtHome}/etc/guide-site-tail.html"
}

# Outputs the bundle id of the macOS default web browser (the https handler), or Safari's if none is set.

_defaultBrowserBundleId() {
    local id
    id="${ defaults export com.apple.LaunchServices/com.apple.launchservices.secure - 2> /dev/null \
           | plutil -convert json -o - - 2> /dev/null \
           | jq -r '[.LSHandlers[]? | select(.LSHandlerURLScheme == "https" or .LSHandlerURLScheme == "http")
                    | .LSHandlerRoleAll // empty] | first // empty' 2> /dev/null; }"
    echo "${id:-com.apple.Safari}"
}

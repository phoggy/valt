#!/usr/bin/env bash

#@notes
# ## Key Info for Each Key
#
# A paper key is personalized from key info (see 'valt/key-info'). Most of it is about the person whose keys they are,
# so the keys share one key info file, key-info.json in the valt config directory. A key can instead have its own,
# NAME.key-info.json next to NAME.key, e.g. a key made for someone else, or one whose passphrase is kept elsewhere;
# 'valt key-info KEY' makes one, starting from a copy of the shared one. A key uses its own key info file if it has
# one, otherwise the shared one (see keyInfoFileFor), so that a change to the shared one reaches every key that uses it.
#@end

# ◇ Outputs the key info file a private key's paper key is made from: its own (see ownKeyInfoFile) if it has one,
#   otherwise the shared one (see sharedKeyInfoFile).
#
# · ARGS
#
#   keyFile (string)  Path to a private key file.

keyInfoFileFor() {
    local ownFile; ownFile="${ ownKeyInfoFile "$1"; }"
    if [[ -f ${ownFile} ]]; then
        echo "${ownFile}"
    else
        echo "${_defaultKeyInfoFile}"
    fi
}

# ◇ Outputs the path of a private key's own key info file, NAME.key-info.json next to NAME.key, whether or not it exists.
#
# · ARGS
#
#   keyFile (string)  Path to a private key file.

ownKeyInfoFile() {
    echo "${1%.${valtPrivateKeySuffix}}.${_keyInfoFileSuffix}"
}

# ◇ Outputs the path of the shared key info file, key-info.json in the valt config directory, used by keys without their
#   own (see keyInfoFileFor).

sharedKeyInfoFile() {
    echo "${_defaultKeyInfoFile}"
}

# ◇ Checks that the key info file is complete, so that a paper key PDF can be made from it, exiting with what it still
#   needs if not (see keyInfoProblems).
#
# · ARGS
#
#   [keyInfoFile] (string)  Path to the key info file (default: ${valtConfigDir}/key-info.json)

preparePaperKey() {
    _assertKeyInfoComplete "${1:-${_defaultKeyInfoFile}}"
}

# ◇ Warns if a valt private key has no paper key, or if its paper key is older than the key or
#   the key info file. Otherwise, when at a terminal, asks whether the paper key has been printed
#   and its copies stored securely. Then, whatever the paper key's state, asks whether the private
#   key file has been backed up. Each question offers to be reminded in a number of days or to stop
#   asking. The answers are kept per paper key and per key file, so a regenerated paper key, or a
#   replaced key, is asked about again. Does nothing for files that are not valt private keys.
#
# · ARGS
#
#   keyFile (string)        Path to a private key file.
#   [keyInfoFile] (string)  Path to the key info file (default: the key's, see keyInfoFileFor)
#
# · ENV VARS
#
#   rayvnTest_PaperKeyAnswers  Test hook: answers to use instead of prompting, in order, separated
#                              by spaces: 'yes', 'stop', 'remind:DAYS' or 'timeout'.

remindPaperKey() {
    local keyFile="$1"
    local keyInfoFile="${2:-}"
    [[ -n ${keyInfoFile} ]] || keyInfoFile="${ keyInfoFileFor "${keyFile}"; }"
    local type; type="${ ( keyType "${keyFile}" ) 2> /dev/null; }"
    [[ ${type} == "${valtPrivateKeySuffix}" ]] || return 0

    migrateLegacyKeyInfo "${keyInfoFile}"
    local paperKeyFile; paperKeyFile="${ _paperKeyFile "${keyFile}"; }"
    local key; key="${ tildePath "${keyFile}"; }"
    local command; command="${ paperKeyCommand "${keyFile}"; }"

    local -a warning=()
    if [[ ! -f "${paperKeyFile}" ]]; then
        warning=("No paper key backup exists for" bold "${key}" glue "; generate one with" bold blue "${command}")
    elif [[ "${keyFile}" -nt "${paperKeyFile}" ]]; then
        warning=("The paper key for" bold "${key}" "is older than the key; regenerate it with" bold blue "${command}")
    elif [[ "${keyInfoFile}" -nt "${paperKeyFile}" ]]; then
        warning=("Your key info has changed since the paper key for" bold "${key}" "was generated; regenerate it with"
                 bold blue "${command}")
    elif [[ -n ${rayvnTest_PaperKeyAnswers:-} ]] || [[ -t 0 && -t 1 ]]; then
        _askAboutPaperKey "${paperKeyFile}" "${keyFile}"
    fi
    if (( ${#warning[@]} )); then
        echo >&2 # apart from the command's output, which it follows
        warn "${warning[@]}"
    fi
    if [[ -n ${rayvnTest_PaperKeyAnswers:-} ]] || [[ -t 0 && -t 1 ]]; then
        _askAboutKeyBackup "${keyFile}" "${paperKeyFile}"
    fi
    return 0
}

# ◇ Outputs the paper command for a private key file, omitting the path if it is the default key.
#
# · ARGS
#
#   keyFile (file)  Path to a private key file.

paperKeyCommand() {
    local keyFile="$1"
    if isDefaultValtKey "${keyFile}"; then
        echo 'valt paper'
    else
        echo "valt paper ${ tildePath "${keyFile}"; }"
    fi
}

# ◇ Generates a paper key PDF from a private key file, storing the output path in a result variable.
#
# · ARGS
#
#   privateKeyFile (string)   Path to the private key file.
#   resultVarRef   (string)   Name of the variable to receive the output paper key file path.
#   [keyInfoFile]  (string)   Path to the key info file (default: the key's, see keyInfoFileFor).
#   [styleFile]    (string)   Path to an optional typst style override file (see etc/key-doc-style.typ).
#   [templateFile] (string)   Path to a typst template file (default: ${valtHome}/etc/key-doc-template.typ).

newPaperKey() {
    local -n newPaperKeyRef=$2
    newPaperKeyRef="${| _makePaperKey "$1" "${@:3}"; }"
}

# ◇ Shows the steps to take after a paper key is generated, as a numbered list, and that valt will ask about them
#   later (see remindPaperKey).
#
# · ARGS
#
#   keyFile (string)    Path to the private key file the paper key was made from, for the step to back it up.
#   [replacing] (bool)  1 if the paper key replaced an earlier one, adding a step to destroy its printed copies
#                       (default: 0).

showPaperKeyNextSteps() {
    local keyFile="$1"
    local replacing=${2:-0}
    local -a steps=(
        "${ show bold "Print" italic primary "at least" bold "one copy."; }"
        "${ show bold "Decide on your passphrase:" "write it on the last page, or, more securely," nl \
               "say in the Notes where to find it."; }"
        "${ show bold "Store copies in secure locations" glue ", e.g. a safe deposit box or fire safe, and/or with" \
               "trusted people."; }"
        "${ show bold "Back up your private key file" glue ":" "copy" path "${keyFile}" nl \
               "to a password manager, USB drive or cloud storage (it is encrypted, so copies are safe)."; }"
    )
    (( replacing )) && steps+=("${ show bold "Destroy any printed copies of the previous paper key" glue \
                                    ", so that its outdated information is not relied upon."; }")
    showHeader 2 "Important Next Steps"
    showList "${steps[@]}"
    echo
    echo "Both passphrase choices have trade-offs. These, and some good places to keep a passphrase, are described in"
    show bold "Where to keep the passphrase" "in the guide: run" bold blue "valt guide" glue "."
    echo
    echo "To remind you of these critical steps, valt will ask whether you have done them the next time you use it,"
    echo "until you confirm them."
}

# ◇ Shows why and how to back up a private key file: copies are safe to keep, since it is encrypted with its
#   passphrase, and without one, losing the computer leaves only the paper key (if any) to recover files with. Says
#   that valt will ask whether it has been backed up until confirmed (see remindPaperKey).
#
# · ARGS
#
#   keyFile (string)  Path to the private key file.

showKeyBackupAdvice() {
    local keyFile="$1"
    echo
    showHeader 2 "Back Up Your Private Key"
    show "Copy" path "${keyFile}" "to at least one other place: a password manager (as an attachment), a USB drive,"
    echo "or cloud storage. It is encrypted with your passphrase, so a copy is useless to anyone without it. Without"
    echo "a copy, losing this computer leaves only a paper key, if you have made one, to recover your files with."
    echo
    echo "To remind you, valt will ask whether you have backed it up the next time you use it, until you confirm it."
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'valt/paper-keys' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

_init_valt_paper-keys() {
    require 'rayvn/config' 'valt/keys' 'valt/key-info'

    currentProjectName='valt' # force, since part of valt project
    local configDir; configDir="${ configDirPath; }"
    declare -gr valtConfigDir="${configDir}"
    declare -gr _defaultKeyInfoFile="${valtConfigDir}/${_sharedKeyInfoFileName}"
    declare -gr _keyInfoFileSuffix='key-info.json' # a key's own: NAME.key-info.json
    declare -gr _defaultTemplateFile="${valtHome}/etc/key-doc-template.typ"
    declare -gr _defaultStyleFile="${valtHome}/etc/key-doc-style.typ"
    declare -gr _paperKeyStateFile="${valtConfigDir}/paper-keys.state" # answers to the paper key and key backup questions
    declare -gr _fontsDir="${valtHome}/etc/fonts"
    declare -gr _logoFile="${valtHome}/etc/valt-logo.svg"

    # File names in the work dir, where the template finds them (the template and style names are fixed, since the
    # template imports the style file)

    declare -gr _templateFileName='template.typ'
    declare -gr _styleFileName='style.typ'
    declare -gr _dataFileName='data.json'
    declare -gr _logoFileName='logo.svg'
    declare -gr _qrCodeFileName='qr.svg'
    declare -gr _armoredKeyFileName='key.pem'
}

# Asks whether the paper key has been printed, whether the passphrase is written on the copies (or where to find it is
# noted), and whether the copies are stored securely, starting from the first not yet answered yes, unless all are done,
# the user stopped the questions, or the reminder date they chose has not passed. Answers are kept in the state file.
# (A paper key's state was backedUp when its questions included the key's backup: see _askAboutKeyBackup.)

_askAboutPaperKey() {
    local pdfFile="$1" keyFile="$2"
    local state remindAfter reminder
    _readPaperKeyState "${pdfFile}" state remindAfter
    [[ ${state} == stored || ${state} == backedUp || ${state} == stopped ]] && return 0
    (( remindAfter > EPOCHSECONDS )) && return 0

    require 'rayvn/prompt'
    local path; path="${ tildePath "${pdfFile}"; }"
    showHeader -u 5 "Paper Key Reminder 📅" "${ show "File" path "${path}"; }"

    if [[ ${state} == new ]]; then
        reminder="Have you printed copies of your paper key?"
        _askPaperKeyQuestion "${pdfFile}" new "${reminder}" || return 0
        _writePaperKeyState "${pdfFile}" printed 0
        state=printed
        echo
    fi
    if [[ ${state} == printed ]]; then
        echo "Write your passphrase, or where to find it, on the last page of each copy."
        echo
        reminder="Have you noted your passphrase?"
        _askPaperKeyQuestion "${pdfFile}" printed "${reminder}" || return 0
        _writePaperKeyState "${pdfFile}" noted 0
        state=noted
        echo
    fi
    if [[ ${state} == noted ]]; then
        echo "Keep the copies in a safe deposit box, a safe or with people you trust."
        echo
        reminder="Are your copies stored somewhere secure?"
        _askPaperKeyQuestion "${pdfFile}" noted "${reminder}" || return 0
        _writePaperKeyState "${pdfFile}" stored 0
        show nl "Great. Your paper keys are now ready if ever needed."
    fi
}

# Asks whether the private key file has been backed up, unless answered yes, or the user stopped the question, or the
# reminder date they chose has not passed: whether or not there is a paper key. Answers are kept in the state file,
# under the key file, so that a replaced key is asked about again. A paper key whose questions were all answered when
# they included this one (its state backedUp) means it was.

_askAboutKeyBackup() {
    local keyFile pdfFile="$2"
    setFileVar keyFile "$1" "private key file" # resolved, so that however its path is given, it is the same record
    local state remindAfter paperState
    _readPaperKeyState "${keyFile}" state remindAfter
    [[ ${state} == backedUp || ${state} == stopped ]] && return 0
    if [[ ${state} == new && -f ${pdfFile} ]]; then
        _readPaperKeyState "${pdfFile}" paperState remindAfter
        [[ ${paperState} == backedUp ]] && { _writePaperKeyState "${keyFile}" backedUp 0; return 0; }
        _readPaperKeyState "${keyFile}" state remindAfter
    fi
    (( remindAfter > EPOCHSECONDS )) && return 0

    require 'rayvn/prompt'
    local path; path="${ tildePath "${keyFile}"; }"
    showHeader -u 5 "Key Backup Reminder 📅" "${ show "File" path "${path}"; }"
    echo "Keep a copy in e.g. a password manager, on a USB drive or in cloud storage."
    echo
    local reminder="Have you backed up your key file?"
    _askPaperKeyQuestion "${keyFile}" "${state}" "${reminder}" \
        "OK, no more questions about backing up this key. Replacing it will ask again." || return 0
    _writePaperKeyState "${keyFile}" backedUp 0
    show nl "Great. Your private key is backed up."
}

# Asks a yes / remind me / stop asking question about the paper key (or, for its backup, the key file), in its current
# state. Succeeds on yes; otherwise records the reminder date (asking for the number of days) or that the user stopped
# the questions, saying so (with the optional fourth arg, if stopped), and fails. No answer (a timeout, or ESC) means
# remind tomorrow. Keep the question short, so that with its hint it fits on a line: show any advice above it.

_askPaperKeyQuestion() {
    local pdfFile="$1" state="$2" question="$3"
    local stoppedMessage="${4:-OK, no more questions about this paper key. Regenerating it will ask again.}"
    local answer days=1
    if [[ -n ${rayvnTest_PaperKeyAnswers:-} ]]; then
        answer="${rayvnTest_PaperKeyAnswers%% *}"
        rayvnTest_PaperKeyAnswers="${rayvnTest_PaperKeyAnswers#"${answer}"}"
        rayvnTest_PaperKeyAnswers="${rayvnTest_PaperKeyAnswers# }"
        [[ ${answer} == remind:* ]] && { days="${answer#remind:}"; answer=remind; }
    else
        local -a choices=('yes' 'remind me later' 'stop asking')
        local choice
        if choose "${ echo "${question}"; }" choices choice; then
            answer="${ case ${choice} in 0) echo yes ;; 1) echo remind ;; 2) echo stop ;; esac; }"
            [[ ${answer} == remind ]] && _askReminderDays days
        else
            answer=timeout
        fi
    fi

    case ${answer} in
        yes) return 0 ;;
        stop)
            _writePaperKeyState "${pdfFile}" stopped 0
            show nl "${stoppedMessage}"
            ;;
        *)
            _writePaperKeyState "${pdfFile}" "${state}" $(( EPOCHSECONDS + days * 86400 ))
            if (( days == 0 )); then
                show nl "OK, I'll ask again the next time you use valt."
            else
                show nl "OK, I'll ask again the next time you use valt after ${ plural ${days} day; }."
            fi
            ;;
    esac
    return 1
}

# Asks for a number of days until the next reminder (default 7; 0 means the next time it applies), setting the named
# var. No answer means 1.

_askReminderDays() {
    local -n daysRef_=$1
    local input
    while true; do
        request "In how many days? (default 7, 0 for the next time)" input false || { daysRef_=1; return 0; }
        [[ -z ${input} ]] && input=7
        if [[ ${input} =~ ^[0-9]+$ ]]; then
            daysRef_=$(( 10#${input} )) # 10#: so that e.g. 07 is not read as octal
            return 0
        fi
        warn "Please enter a whole number of days."
    done
}

# Sets the named vars to the paper key's state ('new', 'printed', 'noted' (the passphrase, or where to find it, is on the
# copies), 'stored' or 'stopped') and the epoch seconds before which not to ask again. The state is 'new' unless
# recorded for this PDF's current contents, so a regenerated paper key starts over.

_readPaperKeyState() {
    local pdfFile="$1"
    local -n stateRef_=$2
    local -n remindAfterRef_=$3
    stateRef_=new
    remindAfterRef_=0
    [[ -f ${_paperKeyStateFile} ]] || return 0
    local fingerprint; fingerprint="${ _paperKeyFingerprint "${pdfFile}"; }"
    # (record* names, so as not to hide the caller's vars from the namerefs, e.g. 'state')
    local recordPath recordPrint recordState recordRemindAfter
    while IFS=$'\t' read -r recordPath recordPrint recordState recordRemindAfter; do
        if [[ ${recordPath} == "${pdfFile}" && ${recordPrint} == "${fingerprint}" ]]; then
            stateRef_="${recordState}"
            remindAfterRef_="${recordRemindAfter:-0}"
        fi
    done < "${_paperKeyStateFile}"
}

# Records the paper key's state and reminder time, replacing any earlier record for its path.

_writePaperKeyState() {
    local pdfFile="$1" state="$2" remindAfter="$3"
    local fingerprint; fingerprint="${ _paperKeyFingerprint "${pdfFile}"; }"
    local -a lines=()
    local line
    if [[ -f ${_paperKeyStateFile} ]]; then
        while IFS= read -r line; do
            [[ ${line%%$'\t'*} == "${pdfFile}" ]] || lines+=("${line}")
        done < "${_paperKeyStateFile}"
    fi
    lines+=("${pdfFile}"$'\t'"${fingerprint}"$'\t'"${state}"$'\t'"${remindAfter}")
    printf '%s\n' "${lines[@]}" > "${_paperKeyStateFile}" || fail "could not write" path "${_paperKeyStateFile}"
}

# Forgets the answers for a paper key, so that its questions are asked again.

_clearPaperKeyState() {
    local pdfFile="$1"
    [[ -f ${_paperKeyStateFile} ]] || return 0
    local -a lines=()
    local line
    while IFS= read -r line; do
        [[ ${line%%$'\t'*} == "${pdfFile}" ]] || lines+=("${line}")
    done < "${_paperKeyStateFile}"
    if (( ${#lines[@]} )); then
        printf '%s\n' "${lines[@]}" > "${_paperKeyStateFile}" || fail "could not write" path "${_paperKeyStateFile}"
    else
        rm -f "${_paperKeyStateFile}" || fail
    fi
}

_paperKeyFingerprint() {
    sha256sum < "$1" | head -c 16
}

# Sets REPLY to the path of the paper key made. Args: privateKeyFile [keyInfoFile] [styleFile] [templateFile]

_makePaperKey() {
    _assertValtKey "$1"
    local privateKeyFile="$1"
    local keyInfoFile="${2:-}"
    [[ -n ${keyInfoFile} ]] || keyInfoFile="${ keyInfoFileFor "${privateKeyFile}"; }"
    local styleFile="${3:-}"
    local templateFile="${4:-}"
    local paperKeyFile; paperKeyFile="${ _paperKeyFile "${privateKeyFile}"; }"
    local workDir; _initSecureTempDir workDir

    [[ -n "${styleFile}" ]] && assertFile "${styleFile}"
    [[ -n "${templateFile}" ]] && assertFile "${templateFile}" || templateFile="${_defaultTemplateFile}"

    _assertKeyInfoComplete "${keyInfoFile}"
    _newPaperKey "${privateKeyFile}" "${keyInfoFile}" "${templateFile}" "${styleFile}" "${workDir}" "${paperKeyFile}"
    REPLY="${paperKeyFile}"
}

_paperKeyFile() {
    local keyFile="$1"
    local keyDir; keyDir="${ dirName "${keyFile}"; }"
    local keyName; keyName="${ baseName "${keyFile}"; }"
    echo "${keyDir}/${keyName//./-}.pdf"
}

_initSecureTempDir() {
    local resultVarName="$1"
    local isRamBacked
    makeSecureTempDir "${resultVarName}" isRamBacked
    (( isRamBacked )) && return 0
    local shortage; shortage="${ secureTempShortage; }"
    warn "Secure temp storage unavailable${shortage:+ (${shortage})}. Your key info (e.g. contact details), and" nl \
         "  the key file, which stays encrypted, will be on disk while the paper key is made."
    showSecureTempAdvice
}

# Exits, saying what it still needs and how to fill it in, unless the key info file is complete.

_assertKeyInfoComplete() {
    local keyInfoFile="$1"
    local -a problems=()
    mapfile -t problems < <(keyInfoProblems "${keyInfoFile}")
    (( ${#problems[@]} )) || return 0
    echo
    show "Your key info" path "${keyInfoFile}" "is not complete yet. It needs:"
    showList "${problems[@]}"
    echo
    show "Fill it in with" bold blue "valt key-info" glue ", then try again."
    bye
}

_newPaperKey() {
    local keyFile="$1"
    local keyInfoFile="$2"
    local templateFile="$3"
    local styleFile="$4"
    local workDir="$5"
    local outputFile="$6"

    # Copy the template, style and logo files to the work dir

    cp "${templateFile}" "${workDir}/${_templateFileName}" || fail
    cp "${styleFile:-${_defaultStyleFile}}" "${workDir}/${_styleFileName}" || fail
    cp "${_logoFile}" "${workDir}/${_logoFileName}" || fail

    # Create QR code using the best error correction level we can given the file size

    local qrCodeFile="${workDir}/${_qrCodeFileName}"
    _createQRCodeSvg "${keyFile}" "${qrCodeFile}"
    assertFileExists "${qrCodeFile}"

    # Write the key in armored form, and a checksum, as a backup in case of QR code issues

    armorKeyFile "${keyFile}" > "${workDir}/${_armoredKeyFileName}" || fail
    local checksum; checksum="${ sha256sum "${keyFile}" | head -c 16; }"

    # Write the document data (key info values and generated values) and compile the PDF. System fonts are ignored
    # (the bundled ones are used) unless a style file is given, which may use any installed font.

    _writeDocumentData "${keyInfoFile}" "${checksum}" "${keyFile}" "${workDir}/${_dataFileName}"
    _assertTypstVersion
    local -a typstArgs=(--root "${workDir}" --font-path "${_fontsDir}")
    [[ -z ${styleFile} ]] && typstArgs+=(--ignore-system-fonts)
    if ! typst compile "${typstArgs[@]}" "${workDir}/${_templateFileName}" "${outputFile}"; then
        local sources; sources="${ tildePath "${templateFile}"; }"
        [[ -n ${styleFile} ]] && sources+=" (${_styleFileName} is ${ tildePath "${styleFile}"; })"
        fail "could not generate the paper key PDF from ${sources}; see the errors above"
    fi

    # Set the creator (typst sets the title, author, subject and keywords from the template)

    local creator; creator="${ projectVersion valt; }, ${valtProjectUrl}"
    exiftool -Creator="${creator}" -overwrite_original "${outputFile}" > /dev/null || fail

    # Encrypt with a strong owner password so that permissions cannot be changed, ensuring
    # that the user password is empty so viewing does not require a password. The owner
    # password should never be required. Note that if we ever want actual form fields,
    # the --modify option must be changed to allow filling.

    local ownerPW; captureSecret ownerPW phraze
    local userPW=''

    qpdf "${outputFile}" \
      --encrypt "${userPW}" "${ownerPW}" 256 --modify=none -- \
      --replace-input  || fail
}

# Fails unless typst 0.15 or later, the first to support the variable fonts in etc/fonts, is installed.

_assertTypstVersion() {
    local version major minor rest
    version="${ typst --version 2> /dev/null; }" || fail "typst is required to generate the paper key PDF"
    version="${version#typst }"
    version="${version%% *}"
    IFS=. read -r major minor rest <<< "${version}"
    (( major > 0 || minor >= 15 )) || fail "typst ${version} is too old: the paper key PDF needs typst 0.15 or later"
}

# Writes the data the template reads: every value in the key info file ('notes' always a list), plus a 'generated'
# object with the date, the key checksum, the key file's name (without its directory, which the reader's copy will not
# share), the date the key was created (see _keyCreatedDate), the work dir names of the logo, QR code and armored key
# files, and valt's release tag (see valtReleaseTag). Args: keyInfoFile checksum keyFile outputFile

_writeDocumentData() {
    local keyInfoFile="$1"
    local checksum="$2"
    local keyFile="$3"
    local outputFile="$4"
    jq --arg date "${ date '+%B %-d, %Y'; }" --arg checksum "${checksum}" --arg keyFile "${ baseName "${keyFile}"; }" \
       --arg keyCreated "${ _keyCreatedDate "${keyFile}"; }" \
       --arg logo "${_logoFileName}" --arg qrCode "${_qrCodeFileName}" --arg armoredKey "${_armoredKeyFileName}" \
       --arg releaseTag "${ valtReleaseTag; }" '
        .notes = (.notes // [])
        | .generated = {date: $date, checksum: $checksum, keyFile: $keyFile, keyCreated: $keyCreated, logo: $logo, qrCode: $qrCode,
                        armoredKey: $armoredKey, releaseTag: $releaseTag}
    ' "${keyInfoFile}" > "${outputFile}" || fail "could not read" path "${keyInfoFile}"
}

# Outputs the date a private key was created, e.g. 'March 10, 2026', from the '# created:' line of its public key file
# (NAME.pub, next to it), which is plain text, unlike the key; outputs nothing if there is none. Args: keyFile

_keyCreatedDate() {
    local publicKeyFile="${1%."${valtPrivateKeySuffix}"}.${valtPublicKeySuffix}"
    [[ -f ${publicKeyFile} ]] || return 0
    local line; line="${ grep -m1 "^${_ageCreatedPrefix}" "${publicKeyFile}"; }" || return 0
    [[ ${line#"${_ageCreatedPrefix}"} =~ ^([0-9]{4})-([0-9]{2})-([0-9]{2}) ]] || return 0
    local -a months=(January February March April May June July August September October November December)
    local month=$(( 10#${BASH_REMATCH[2]} )) day=$(( 10#${BASH_REMATCH[3]} ))
    (( month >= 1 && month <= 12 )) || return 0
    echo "${months[month - 1]} ${day}, ${BASH_REMATCH[1]}"
}

_createQRCodeSvg() {
    local inputFile="$1"
    local outputFile="$2"
    local size; size=$(( ${ wc -c < "${inputFile}"; } ))
    local level

    # Use the best error correction level we can given the file size
    #
    #    ┌───────┬───────────┐
    #    │ Level │ Max bytes │
    #    ├───────┼───────────┤
    #    │ L     │ 2953      │
    #    ├───────┼───────────┤
    #    │ M     │ 1817      │
    #    ├───────┼───────────┤
    #    │ Q     │ 1273      │
    #    ├───────┼───────────┤
    #    │ H     │ 858       │
    #    └───────┴───────────┘

    local level;
    if (( size <= 858 )); then
        level=H
    elif (( size <= 1273 )); then
        level=Q
    elif (( size <= 1817 )); then
        level=M
    elif (( size <= 2953 )); then
        level=L
    else
        fail "cannot construct QR code, data size too large"
    fi
    qrtool encode -r "${inputFile}" -l "${level}" -t svg -o "${outputFile}" || fail
}


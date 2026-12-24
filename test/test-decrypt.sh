#!/usr/bin/env bash

main() {
    init "$@"

    testDecryptFile
    testDecryptToOutput
    testDecryptStdin
    testDecryptPassphrase
    testRoundTripMultiLine
    testFailedDecryptLeavesNothing
    testFailedDecryptKeepsExisting
    testFailedEncryptLeavesNothing
    testInterruptedWriteLeavesNothing
    testWriteFileKeepsPermissions
    testWriteFileKeepsLinks
    testWriteFileToDevice
    testFailedPlacingRestores
    testFailedRestoreKeepsCopy
    testPlacingIsNotInterrupted

    return 0
}

init() {
    while (( $# )); do
        case "$1" in
            --debug*) setDebug "$@"; shift $? ;;
        esac
        shift
    done

    rayvnTest_ValtKeyPassphrase='valt-test-passphrase-12345'
    skipKeyPassphraseAdvice=1
    declare -g testKeyDir pubFile keyFile testText testFile encryptedFile
    testKeyDir="${ makeTempDir; }"
    newValtKeys 'test' "${testKeyDir}" pubFile keyFile
    testText='The quick brown fox jumps over the lazy dog.'
    testFile="${ makeTempFile test.txt; }"
    echo "${testText}" > "${testFile}"
    encryptedFile="${ makeTempFile test.age; }"
    encrypt "${testFile}" -R "${pubFile}" -o "${encryptedFile}"
}

testDecryptFile() {
    local decrypted
    decrypted="${ decrypt -i "${keyFile}" "${encryptedFile}"; }"
    assertEqual "${testText}" "${decrypted}"
}

testDecryptToOutput() {
    local outFile; outFile="${ makeTempFile; }"
    decrypt -i "${keyFile}" "${encryptedFile}" -o "${outFile}"
    local content; readFile "${outFile}" content
    assertContains "${testText}" "${content}"
}

testDecryptStdin() {
    local outFile; outFile="${ makeTempFile; }"
    cat "${encryptedFile}" | decrypt -i "${keyFile}" -o "${outFile}"
    local content; readFile "${outFile}" content
    assertContains "${testText}" "${content}"
}

testDecryptPassphrase() {
    local phraseEncFile; phraseEncFile="${ makeTempFile; }"
    encrypt "${testFile}" -p -o "${phraseEncFile}"
    local decrypted
    decrypted="${ decrypt -p "${phraseEncFile}"; }"
    assertEqual "${testText}" "${decrypted}"
}

testRoundTripMultiLine() {
    local original
    original='Line 1: "quotes", $VARS, & <special> chars'
    original+=$'\nLine 2: unicode — em dash and café'
    original+=$'\nLine 3: trailing'
    local encFile; encFile="${ makeTempFile; }"
    echo "${original}" | encrypt -R "${pubFile}" -o "${encFile}"
    local result
    result="${ decrypt -i "${keyFile}" "${encFile}"; }"
    assertEqual "${original}" "${result}"
}

# Makes an encrypted file that fails to decrypt only after some of it has been, setting the named var to its path

newTruncatedFile() {
    local -n truncatedRef=$1
    local dir; dir="${ makeTempDir; }"
    head -c 400000 /dev/zero > "${dir}/zeros"
    encrypt "${dir}/zeros" -R "${pubFile}" -o "${dir}/whole.age" || fail
    truncatedRef="${dir}/cut.age"
    head -c 300000 "${dir}/whole.age" > "${truncatedRef}"
}

testFailedDecryptLeavesNothing() {
    local truncated; newTruncatedFile truncated
    local dir; dir="${ makeTempDir; }"
    assertEqual 0 "${ ( decrypt -i "${keyFile}" "${truncated}" 2> /dev/null; ) | gawk 'END { print (NR == 0) }'; }" \
        "the test file must decrypt partly"
    decrypt -i "${keyFile}" "${truncated}" -o "${dir}/out" 2> /dev/null
    assertEqual 1 $? "a file that is cut short must fail"
    assertEqual '' "${ ls -A "${dir}"; }"
    decrypt -i "${keyFile}" -o "${dir}/out" < "${truncated}" 2> /dev/null
    assertEqual 1 $? "so must standard input"
    assertEqual '' "${ ls -A "${dir}"; }"
}

testFailedDecryptKeepsExisting() {
    local truncated; newTruncatedFile truncated
    local dir; dir="${ makeTempDir; }"
    echo 'good' > "${dir}/out"
    decrypt -i "${keyFile}" "${truncated}" -o "${dir}/out" 2> /dev/null
    assertEqual 1 $?
    assertEqual 'good' "${ cat "${dir}/out"; }"
    assertEqual 'out' "${ ls -A "${dir}"; }"
}

testFailedEncryptLeavesNothing() {
    local dir; dir="${ makeTempDir; }"
    ( encrypt "${testFile}" -r 'age1notarecipient' -o "${dir}/out.age" ) &> /dev/null
    assertNotEqual 0 $?
    assertEqual '' "${ ls -A "${dir}"; }"
    if (( EUID )); then # root can read it anyway
        echo 'unreadable' > "${dir}/in"
        chmod 000 "${dir}/in"
        ( encrypt "${dir}/in" -R "${pubFile}" -o "${dir}/out.age" ) &> /dev/null
        assertNotEqual 0 $? "an input that cannot be read must fail, not be encrypted as an empty file"
        assertEqual 'in' "${ ls -A "${dir}"; }"
    fi
}

# What was decrypted before ctrl-c, or being killed, must not be left in a hidden file. Uses a terminal, since a test may
# run in the background, where ctrl-c is ignored.

testInterruptedWriteLeavesNothing() {
    command -v expect > /dev/null || { echo "expect is not installed: skipped"; return 0; }
    local dir; dir="${ makeTempDir; }"
    mkdir "${dir}/out" || fail
    # lint-skip-start (scripts for other programs to run)
    # The program that says it has started is the one to interrupt: a shell might not yet have started its sleep
    cat > "${dir}/write.sh" << 'EOF'
source rayvn.up 'valt/decrypt'
slowly() { echo secret; echo "hidden: $(ls -A "$1")"  > /dev/tty; bash -c 'echo started > /dev/tty; exec sleep 20'; }
[[ $2 == pipeline ]] && echo | _writeFile "$1/file" slowly "$1" || _writeFile "$1/file" slowly "$1"
EOF
    # It uses bash's own kill: given a process group, Ubuntu 22.04's can signal every process instead, and 24.04's signals
    # it but then fails, which ends expect at once
    cat > "${dir}/interrupt.exp" << 'EOF'
set timeout 60
spawn -noecho bash [lindex $argv 1] [lindex $argv 2] [lindex $argv 3]
expect {
    started {
        if {[lindex $argv 0] eq "INT"} { send "\x03" } else { exec bash -c "kill -TERM -- -[exp_pid]" }
        exp_continue
    }
    eof { puts "ended" }
    timeout { puts "TIMED OUT" }
}
EOF
    # lint-skip-end
    local signal how output left
    for signal in INT TERM; do
        for how in directly pipeline; do
            output="${ expect "${dir}/interrupt.exp" ${signal} "${dir}/write.sh" "${dir}/out" ${how} 2>&1; }" ||
                fail "could not interrupt it with ${signal}, ${how}:" nl "${output}"
            assertContains "hidden: .valt-" "${output}" "the output must first be hidden"
            assertContains "ended" "${output}"
            left="${ find "${dir}/out" -mindepth 1; }"
            if [[ -n ${left} ]]; then
                sleep 2 # is it there to stay?
                fail "nothing may be left after ${signal}, ${how}, but there was:" nl "${left}" nl "and 2 seconds later:" nl \
                    "${ find "${dir}/out" -mindepth 1; }" nl "output:" nl "${output}"
            fi
        done
    done
}

# Fails unless a file has the permissions. Args: mode file [message]

assertMode() {
    local mode; mode="${ stat -c %a "$2" 2> /dev/null || stat -f %Mp%Lp "$2"; }"
    assertEqual "$1" "${mode#0}" "${3:-the permissions of ${2##*/}}"
}

testWriteFileKeepsPermissions() {
    local dir; dir="${ makeTempDir; }"
    ( umask 022; decrypt -i "${keyFile}" "${encryptedFile}" -o "${dir}/new" )
    assertMode 644 "${dir}/new"
    ( umask 077; decrypt -i "${keyFile}" "${encryptedFile}" -o "${dir}/private" )
    assertMode 600 "${dir}/private"
    chmod 640 "${dir}/new"
    ( umask 022; decrypt -i "${keyFile}" "${encryptedFile}" -o "${dir}/new" )
    assertMode 640 "${dir}/new" "a file that is replaced must keep its permissions"
    (( EUID )) || return 0
    chmod 440 "${dir}/new"
    local output; output="${ ( decrypt -i "${keyFile}" "${encryptedFile}" -o "${dir}/new" ) 2>&1; }"
    assertNotEqual 0 $? "a read-only file must not be replaced"
    assertContains "no permission to write" "${output}"

    # In a read-only directory, an existing file can still be written

    mkdir "${dir}/fixed"; echo old > "${dir}/fixed/out"; chmod 555 "${dir}/fixed"
    decrypt -i "${keyFile}" "${encryptedFile}" -o "${dir}/fixed/out"
    local status=$?
    chmod 755 "${dir}/fixed"
    assertEqual 0 ${status}
    assertEqual "${testText}" "${ cat "${dir}/fixed/out"; }"
}

testWriteFileKeepsLinks() {
    local dir; dir="${ makeTempDir; }"
    echo old > "${dir}/target"
    ln -s target "${dir}/link"
    ln "${dir}/target" "${dir}/hard"
    ln -s later "${dir}/dangling"
    decrypt -i "${keyFile}" "${encryptedFile}" -o "${dir}/link" || fail
    decrypt -i "${keyFile}" "${encryptedFile}" -o "${dir}/dangling" || fail
    [[ -L ${dir}/link && -L ${dir}/dangling ]] || fail "a link must stay a link"
    assertEqual "${testText}" "${ cat "${dir}/target"; }"
    assertEqual "${testText}" "${ cat "${dir}/hard"; }" "a hard link must still be the same file"
    assertEqual "${testText}" "${ cat "${dir}/later"; }"

    local truncated; newTruncatedFile truncated
    rm "${dir}/later"
    decrypt -i "${keyFile}" "${truncated}" -o "${dir}/dangling" 2> /dev/null
    assertEqual 1 $?
    assertFileDoesNotExist "${dir}/later"
}

testWriteFileToDevice() {
    decrypt -i "${keyFile}" "${encryptedFile}" -o /dev/null || fail
    [[ -c /dev/null ]] || fail "/dev/null was replaced"
    assertEqual "${testText}" "${ decrypt -i "${keyFile}" "${encryptedFile}" -o /dev/stdout | cat; }"
    local dir; dir="${ makeTempDir; }"
    ( decrypt -i "${keyFile}" "${encryptedFile}" -o /dev/stdout ) > "${dir}/redirected" || fail
    assertEqual "${testText}" "${ cat "${dir}/redirected"; }"
    mkfifo "${dir}/pipe"
    cat "${dir}/pipe" > "${dir}/read" &
    decrypt -i "${keyFile}" "${encryptedFile}" -o "${dir}/pipe" || fail
    wait $!
    assertEqual "${testText}" "${ cat "${dir}/read"; }"
    [[ -p ${dir}/pipe ]] || fail "the pipe was replaced"
}

# When what was made cannot be put in place, e.g. since the disk is full, what was there must be put back. A cat that
# writes only part of the output stands in for a full disk.

testFailedPlacingRestores() {
    local dir; dir="${ makeTempDir; }"
    local name output
    echo 'old content' > "${dir}/file"; chmod 640 "${dir}/file"
    ln "${dir}/file" "${dir}/hard"
    ln -s file "${dir}/link"
    ln -s missing "${dir}/dangling"
    for name in file link dangling; do
        output="${ (
            cat() { [[ $1 == */output ]] && { echo 'part'; return 1; }; command cat "$@"; }
            decrypt -i "${keyFile}" "${encryptedFile}" -o "${dir}/${name}" ) 2>&1; }"
        assertEqual 1 $? "must fail: ${name}"
        assertContains "could not write" "${output}"
        assertEqual 'old content' "${ cat "${dir}/hard"; }" "after ${name}"
        assertEqual $'dangling\nfile\nhard\nlink' "${ ls -A "${dir}"; }" "after ${name}"
    done
    assertMode 640 "${dir}/file"
    [[ -L ${dir}/link && -L ${dir}/dangling ]] || fail "a link must stay a link"
}

# Being stopped while the output is put in place must wait until it is

testPlacingIsNotInterrupted() {
    local dir; dir="${ makeTempDir; }"
    echo 'old content' > "${dir}/file"
    (
        cat() { [[ $1 == */output ]] && kill -TERM ${BASHPID}; command cat "$@"; }
        decrypt -i "${keyFile}" "${encryptedFile}" -o "${dir}/file"
    ) || fail "was interrupted"
    assertEqual "${testText}" "${ cat "${dir}/file"; }"
}

# If what was there cannot be put back either, it must be kept, saying where

testFailedRestoreKeepsCopy() {
    local dir; dir="${ makeTempDir; }"
    echo 'old content' > "${dir}/file"
    local output; output="${ (
        cat() { [[ $1 == */output || $1 == */output.previous ]] && return 1; command cat "$@"; }
        decrypt -i "${keyFile}" "${encryptedFile}" -o "${dir}/file" ) 2>&1; }"
    assertEqual 1 $?
    local -a kept=("${dir}"/file.previous-*)
    assertEqual 'old content' "${ cat "${kept[0]}"; }"
    assertContains "file.previous-" "${output}"
}

source rayvn.up 'rayvn/test' 'valt/keys'
main "$@"

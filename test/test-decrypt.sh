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
    testKilledWriteIsRemovedLater
    testKilledWriteIsRemovedWhenItCanBe
    testKilledReplacementIsKept
    testKilledWhileKeepingCopy
    testUnreadableRecordIsKept
    testKilledArchiveReplacementIsKept
    testKilledExtractIsRemoved
    testRecordsOfOthersAreKept
    testLoadsWithoutConfigDir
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

# Runs a script that uses valt/decrypt in its own bash, and must end by killing itself. Args: script args...

runKilled() {
    local script="source rayvn.up 'valt/decrypt' 'valt/archive'; $1"; shift
    env HOME="${killedHome}" rayvnTest_ModifiableFunctions=1 bash -c "${script}; exit 0" bash "$@" &> /dev/null
    assertEqual 137 $? "it must have been killed"
}

# Runs the next command that uses valt/decrypt: loading it is enough. Outputs what it says.

runNext() {
    env HOME="${killedHome}" bash -c "source rayvn.up 'valt/decrypt'; echo loaded" 2>&1
}

# Writes half a file with _writeFile, then is killed. Args: dir

runKilledWrite() {
    runKilled 'half() { echo secret; kill -KILL $$; sleep 1; }; _writeFile "$1/file" half' "$1"
    assertContains '.valt-' "${ ls -A "$1"; }" "it must have been left hidden, or this tests nothing"
}

# What was decrypted when killed cannot be removed then, so the next command must

testKilledWriteIsRemovedLater() {
    local dir; dir="${ makeTempDir; }"
    declare -g killedHome; killedHome="${ makeTempDir; }"
    runKilledWrite "${dir}"
    assertEqual 'loaded' "${ runNext; }" "it must be removed silently"
    assertEqual '' "${ ls -A "${dir}"; }" "the next command must remove it"
    assertEqual '' "${ find "${killedHome}" -path '*unfinished*'; }" "nothing may stay noted"
}

# What is on a disk that is not there, or is read only, is removed once it can be

testKilledWriteIsRemovedWhenItCanBe() {
    local parent; parent="${ makeTempDir; }"
    local dir="${parent}/disk"
    declare -g killedHome; killedHome="${ makeTempDir; }"
    mkdir "${dir}" || fail
    runKilledWrite "${dir}"
    mv "${dir}" "${parent}/away" || fail
    assertEqual 'loaded' "${ runNext; }"
    mkdir "${dir}" || fail # where it is mounted can be there without it
    assertEqual 'loaded' "${ runNext; }"
    rmdir "${dir}" && mv "${parent}/away" "${dir}" || fail
    if (( EUID )); then # nothing is read only to root
        chmod 500 "${dir}"
        assertEqual 'loaded' "${ runNext; }" "it must say nothing if it cannot be removed yet"
        chmod 700 "${dir}"
    fi
    assertContains '.valt-' "${ ls -A "${dir}"; }"
    assertEqual 'loaded' "${ runNext; }"
    assertEqual '' "${ ls -A "${dir}"; }" "it must be removed once it can be"
}

# If killed while replacing a file, what the file had may be only in the hidden directory

testKilledReplacementIsKept() {
    local dir output previous; dir="${ makeTempDir; }"
    declare -g killedHome; killedHome="${ makeTempDir; }"
    echo 'before' > "${dir}/file"
    # The second cat is the one that writes to the file
    runKilled 'n=0; cat() { (( ++n == 2 )) && kill -KILL $$ ${BASHPID}; command cat "$@"; }; _writeFile "$1/file" echo after' \
        "${dir}"
    previous="${ find "${dir}" -name 'output.previous'; }"
    assertEqual 'before' "${ cat "${previous}"; }" "it must have been killed while replacing it, or this tests nothing"
    output="${ runNext; }"
    assertContains "stopped while it was replacing a file" "${output}"
    assertEqual 'before' "${ cat "${previous}"; }" "what the file had must be kept"
    assertEqual 'loaded' "${ runNext; }" "it must be said only once"
}

# If killed while it copies what a file has, before replacing it, the subshell that does so goes on: if the next command
# removes the hidden directory meanwhile, it must stop without touching the file

testKilledWhileKeepingCopy() {
    local dir; dir="${ makeTempDir; }"
    declare -g killedHome; killedHome="${ makeTempDir; }"
    echo 'before' > "${dir}/file"
    # The first cat is the one that copies the file
    runKilled 'n=0; dir="$1"
        cat() {
            (( ++n == 1 )) || { command cat "$@"; return; }
            kill -KILL $$
            while [[ ! -e ${dir}/go ]]; do sleep 0.1; done
            command cat "$@"
        }
        fail() { echo "$*" > "${dir}/stopped"; exit 1; }
        _writeFile "$1/file" echo after' "${dir}"
    assertContains '.valt-' "${ ls -A "${dir}"; }" "it must have been left hidden, or this tests nothing"
    assertEqual 'loaded' "${ runNext; }"
    touch "${dir}/go"
    local i
    for (( i = 0; i < 100; i++ )); do [[ -s ${dir}/stopped ]] && break; sleep 0.1; done
    assertContains "could not keep a copy" "${ cat "${dir}/stopped"; }"
    assertEqual 'before' "${ cat "${dir}/file"; }" "the file must not be touched"
}

# A record that cannot be read, e.g. one made as root, must not be taken for an empty one

testUnreadableRecordIsKept() {
    (( EUID )) || return 0 # root can read it anyway
    local dir record; dir="${ makeTempDir; }"
    declare -g killedHome; killedHome="${ makeTempDir; }"
    runKilledWrite "${dir}"
    record="${ find "${killedHome}" -path '*/unfinished/*'; }"
    chmod 000 "${record}" || fail
    assertEqual 'loaded' "${ runNext; }" "it must be left silently"
    chmod 600 "${record}" || fail "it must be kept"
    assertEqual 'loaded' "${ runNext; }"
    assertEqual '' "${ ls -A "${dir}"; }"
}

# As testKilledReplacementIsKept, for an archive, which is moved rather than copied

testKilledArchiveReplacementIsKept() {
    local dir output previous; dir="${ makeTempDir; }"
    declare -g killedHome; killedHome="${ makeTempDir; }"
    echo 'content' > "${dir}/input"
    # Killed once the existing archive has been moved. Its name has the time in it, so make it when the new one's is known.
    runKilled 'mv() { command mv "$@" || return 1; [[ ${!#} != */previous ]] || kill -KILL $$ ${BASHPID}; }
        export rayvnTest_ValtKeyPassphrase="$4"
        outDir="$1"
        _publicReadMe() { echo readme > "$1"; echo before > "${outDir}/$2"; }
        newSecureArchive -C "$1" input -i "$2" -R "$3" -n test -o "$1"' \
        "${dir}" "${keyFile}" "${pubFile}" "${rayvnTest_ValtKeyPassphrase}"
    previous="${ find "${dir}" -path '*/.valt-*/previous'; }"
    assertEqual 'before' "${ cat "${previous}"; }" "it must have been killed while replacing it, or this tests nothing"
    output="${ runNext; }"
    assertContains "stopped while it was replacing a file" "${output}"
    assertEqual 'before' "${ cat "${previous}"; }" "the archive that was there must be kept"
}

# Files being extracted can have any names, and must not be taken for ones being replaced

testKilledExtractIsRemoved() {
    local dir; dir="${ makeTempDir; }"
    declare -g killedHome; killedHome="${ makeTempDir; }"
    runKilled '_newOutputDir new "$1/"; echo a > "${new}/notes"; echo b > "${new}/notes.previous"; kill -KILL $$' "${dir}"
    assertContains '.valt-' "${ ls -A "${dir}"; }"
    assertEqual 'loaded' "${ runNext; }"
    assertEqual '' "${ ls -A "${dir}"; }"
}

# The hidden directories of commands that may be running must be left: here, or in another container or computer

testRecordsOfOthersAreKept() {
    local dir table; dir="${ makeTempDir; }"
    declare -g killedHome; killedHome="${ makeTempDir; }"
    local records="${killedHome}/.config/valt/unfinished"
    table="${ _processTableId; }"
    assertNotEqual 'unknown' "${table}"
    mkdir -p "${dir}/.valt-running" "${dir}/.valt-elsewhere" "${dir}/.valt-old" "${dir}/other" "${records}" || fail
    printf '%s\0' "${dir}/.valt-running" > "${records}/${table}-$$-1"
    printf '%s\0' "${dir}/.valt-elsewhere" > "${records}/another-99999999-1"
    printf '%s\0' "${dir}/.valt-old" "${dir}/other" > "${records}/another-99999999-2"
    touch -t 202601010000 "${records}/another-99999999-2"
    assertEqual 'loaded' "${ runNext; }"
    assertEqual '.valt-elsewhere .valt-running other ' "${ ls -A "${dir}" | env LC_ALL=C sort | tr '\n' ' '; }"
}

# Loading the library must not need a config directory that can be made

testLoadsWithoutConfigDir() {
    (( EUID )) || return 0 # root can make it anyway
    declare -g killedHome; killedHome="${ makeTempDir; }"
    mkdir -p "${killedHome}/.config/rayvn" || fail
    chmod 500 "${killedHome}/.config"
    local output; output="${ runNext; }"
    chmod 700 "${killedHome}/.config"
    assertEqual 'loaded' "${output}"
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

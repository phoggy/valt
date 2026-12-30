#!/usr/bin/env bash

main() {
    init "$@"

    # Archive creation
    testBasicArchiveCreation
    testOuterArchiveStructure
    testPubArchiveStructure
    testExtractPublicArchive
    testExtractPublicArchiveRefusesOptions
    testEncryptedArchiveStructure
    testPayloadContents
    testSignaturesVerify
    testVerifySecureArchive
    testVerifyFailsOnTamperedOuter
    testVerifyFailsOnTamperedPayload
    testVerifyMissingArchiveFails
    testVerifyMissingIdentityFails

    # README content
    testPublicReadmeStructure
    testPublicReadmeRecoverCommand
    testPublicReadmeNoNotes
    testPublicReadmeWithNotes
    testPrivateReadmeStructure
    testReadmesManualSteps
    testPrivateReadmeNoNotes
    testPrivateReadmeWithNotes
    testReadmeKeepsSpecialCharacters

    # Options
    testForceOverwrite
    testFailedWriteLeavesNothing
    testFailedInnerTarFails
    testForceReplacesArchive
    testFailedPublicKeepsArchive
    testArchivePlacingIsNotInterrupted
    testNoForceFailsOnConflict
    testCustomName
    testDefaultTimeZoneIsLocal
    testMacMetadataKeptByDefault
    testNoMacMetadata
    testNoPublicCompanion
    testCustomOutputDir
    testSpacesInNameAndOutputDir
    testDecliningDiskTempFails
    testAsksBeforeDecryptingOnDisk
    testRestoreAsksOnceAboutDisk

    # Extract
    testExtractSecureArchive
    testExtractKeepsFileNames
    testExtractSecureArchiveCustomOutputDir
    testExtractSecureArchiveFailsOnTamperedOuter
    testExtractKeepsExistingFiles
    testFailedExtractReplacesNothing
    testExtractMovesProtectedEntries
    testExtractMergesProtectedDirectories
    testExtractIntoUnwritableParent
    testExtractKeepsFullDirectory
    testFailedPlacingKeepsTheRest
    testPlaceOnAnotherVolume
    testFailedCopyToAnotherVolume
    testRestoreNixForSigner
    testInstalledChoice
    testExtractIgnoresUnknownKeywords
    testExtractFindsExistingOddNames
    testExtractKeepsPermissions
    testExtractKeepsExistingDirPermissions

    # Manifests
    testManifestInsideEncryptionAndSigned
    testDefaultManifest
    testInvalidManifestRejected
    testHostileManifest
    testManifestHandlerDecidesExtraction
    testDefaultManifestHandled
    testRestorePathways
    testShowRestoreCommands
    testArchiveBrewTap
    testReadmeRestoreSection
    testDecryptCommandRestoresInsteadOfExtracting
    testOldWardnBackup
    testMissingJqStopsExtraction

    # Included files, in archives made by valt 0.3.6
    testShowIncludedFiles
    testArchiveNameWithoutUser
    testDiskTempSaysWhy

    # Validation
    testMissingIdentityFails
    testMissingRecipientFails
    testRecipientPrivateKeyWithOwnPassphrase
    testMissingInputFails

    # Signature kinds: post-quantum (SLH-DSA) by default, Ed25519 for keys made by valt 0.5 and earlier
    testPostQuantumSignatureNames
    testReadmeVerifyCommandsWork
    testReadmeColumnsAligned
    testEd25519KeyArchive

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
    skipReadPasswordStrength=1

    declare -g pubFile keyFile testInputDir archiveOutputDir archiveFile archivePubFile
    declare -g outerExtractDir innerExtractDir payloadExtractDir

    local testKeyDir; testKeyDir="${ makeTempDir; }"
    newValtKeys 'test' "${testKeyDir}" pubFile keyFile

    testInputDir="${ makeTempDir; }"
    echo 'hello from file1' > "${testInputDir}/file1.txt"
    echo 'hello from file2' > "${testInputDir}/file2.txt"
    mkdir -p "${testInputDir}/subdir"
    echo 'nested content' > "${testInputDir}/subdir/file3.txt"

    archiveOutputDir="${ makeTempDir; }"
    archiveFile="${ newSecureArchive -C "${testInputDir}" file1.txt file2.txt subdir -i "${keyFile}" -R "${pubFile}" -n test -o "${archiveOutputDir}"; }"
    archivePubFile="${archiveFile}.pub"

    # Extract layers once for reuse across tests
    outerExtractDir="${ makeTempDir; }"
    tar xJf "${archiveFile}" -C "${outerExtractDir}" || fail "failed to extract outer archive"

    innerExtractDir="${ makeTempDir; }"
    decrypt -i "${keyFile}" -o "${innerExtractDir}/decrypted.tar.xz" "${outerExtractDir}/${_archiveEncryptedName}" || fail
    tar xJf "${innerExtractDir}/decrypted.tar.xz" -C "${innerExtractDir}" || fail "failed to expand inner archive"

    payloadExtractDir="${ makeTempDir; }"
    tar xJf "${innerExtractDir}/${_archivePayloadName}" -C "${payloadExtractDir}" || fail "failed to extract payload"
}

# ─── Creation ────────────────────────────────────────────────────────────────

testBasicArchiveCreation() {
    assertFile "${archiveFile}"
    assertFile "${archivePubFile}"
    assertContains 'test-' "${archiveFile}"
    assertContains '.valt' "${archiveFile}"
}

testOuterArchiveStructure() {
    assertFile "${outerExtractDir}/${_archiveEncryptedName}"
    assertFile "${outerExtractDir}/${_archiveEncryptedSigName}"
    assertFile "${outerExtractDir}/${_archiveSigPubName}"
    assertFile "${outerExtractDir}/${_archiveAgePubName}"
    assertFile "${outerExtractDir}/${_archiveReadMeName}"
}

testPubArchiveStructure() {
    local pubExtractDir; pubExtractDir="${ makeTempDir; }"
    tar xJf "${archivePubFile}" -C "${pubExtractDir}" || fail "failed to extract pub archive"
    assertFile "${pubExtractDir}/${_archiveEncryptedSigName}"
    assertFile "${pubExtractDir}/${_archiveSigPubName}"
    assertFile "${pubExtractDir}/${_archiveAgePubName}"
    assertFile "${pubExtractDir}/${_archiveReadMeName}"
    assertFalse "pub archive must not contain encrypted tar" test -f "${pubExtractDir}/${_archiveEncryptedName}"
}

testExtractPublicArchive() {
    local outputDir; outputDir="${ makeTempDir; }"
    local file; file="${ newSecureArchive -C "${testInputDir}" file1.txt \
        -i "${keyFile}" -R "${pubFile}" -n pub-extract -o "${outputDir}"; }"
    rm "${file}.pub" || fail "test setup: failed to remove existing pub archive"

    extractPublicArchive "${file}"

    local pubArchive="${file}.pub"
    assertFile "${pubArchive}"
    local extractDir; extractDir="${ makeTempDir; }"
    tar xJf "${pubArchive}" -C "${extractDir}" || fail
    assertFile "${extractDir}/${_archiveEncryptedSigName}"
    assertFile "${extractDir}/${_archiveSigPubName}"
    assertFile "${extractDir}/${_archiveAgePubName}"
    assertFile "${extractDir}/${_archiveReadMeName}"
    assertFalse "pub archive must not contain encrypted tar" test -f "${extractDir}/${_archiveEncryptedName}"
}

# A file name in the archive, which is not verified, must not be taken by tar for an option, which could run a command

testExtractPublicArchiveRefusesOptions() {
    local dir; dir="${ makeTempDir; }"
    ( cd "${dir}" && echo x > ./--checkpoint=1 && tar cJf bad.valt -- --checkpoint=1 ) || fail
    local output; output="${ ( extractPublicArchive "${dir}/bad.valt" ) 2>&1; }" && fail "it must be refused"
    assertContains 'not a secure archive' "${output}"
    assertFileDoesNotExist "${dir}/bad.valt.pub"
}

testEncryptedArchiveStructure() {
    assertFile "${innerExtractDir}/${_archivePayloadName}"
    assertFile "${innerExtractDir}/${_archivePayloadSigName}"
    assertFile "${innerExtractDir}/${_archiveSigPubName}"
    assertFile "${innerExtractDir}/${_archiveAgePubName}"
    assertFile "${innerExtractDir}/${_archiveReadMeName}"
}

testPayloadContents() {
    assertFile "${payloadExtractDir}/file1.txt"
    assertFile "${payloadExtractDir}/file2.txt"
    assertFile "${payloadExtractDir}/subdir/file3.txt"
    assertInFile 'hello from file1' "${payloadExtractDir}/file1.txt"
    assertInFile 'nested content' "${payloadExtractDir}/subdir/file3.txt"
}

testSignaturesVerify() {
    assertTrue "outer signature must verify" \
        verifyFileSignature "${pubFile}" \
                            "${outerExtractDir}/${_archiveEncryptedName}" \
                            "${outerExtractDir}/${_archiveEncryptedSigName}"
    assertTrue "payload signature must verify" \
        verifyFileSignature "${pubFile}" \
                            "${innerExtractDir}/${_archivePayloadName}" \
                            "${innerExtractDir}/${_archivePayloadSigName}"
}

testVerifySecureArchive() {
    verifySecureArchive "${archiveFile}" -i "${keyFile}"
}

testVerifyFailsOnTamperedOuter() {
    local tamperDir; tamperDir="${ makeTempDir; }"
    tar xJf "${archiveFile}" -C "${tamperDir}" || fail
    echo 'tampered' >> "${tamperDir}/${_archiveEncryptedName}"
    local tamperedArchive="${tamperDir}/tampered.valt"
    tar cJf "${tamperedArchive}" -C "${tamperDir}" "${_archiveFiles[@]}" || fail
    ( verifySecureArchive "${tamperedArchive}" -i "${keyFile}" ) 2> /dev/null \
        && fail "must fail when encrypted archive is tampered"
    return 0
}

testVerifyFailsOnTamperedPayload() {
    local outerDir; outerDir="${ makeTempDir; }"
    tar xJf "${archiveFile}" -C "${outerDir}" || fail

    # Decrypt, tamper with payload, re-encrypt, re-sign
    local innerDir; innerDir="${ makeTempDir; }"
    decrypt -i "${keyFile}" -o "${innerDir}/decrypted.tar.xz" "${outerDir}/${_archiveEncryptedName}" || fail
    tar xJf "${innerDir}/decrypted.tar.xz" -C "${innerDir}" || fail
    echo 'tampered' >> "${innerDir}/${_archivePayloadName}"

    # Re-package the tampered inner tar (without re-signing) and re-encrypt
    local r; r="${ recipient "${keyFile}"; }"
    tar cJf - -C "${innerDir}" "${_archiveEncryptedFiles[@]}" \
        | encrypt -r "${r}" -o "${outerDir}/${_archiveEncryptedName}" || fail
    signFile "${keyFile}" "${outerDir}/${_archiveEncryptedName}" \
             "${outerDir}/${_archiveEncryptedSigName}" || fail

    local tamperedArchive="${outerDir}/tampered-payload.valt"
    tar cJf "${tamperedArchive}" -C "${outerDir}" "${_archiveFiles[@]}" || fail
    ( verifySecureArchive "${tamperedArchive}" -i "${keyFile}" ) 2> /dev/null \
        && fail "must fail when payload is tampered"
    return 0
}

testVerifyMissingArchiveFails() {
    ( verifySecureArchive "/nonexistent/path.valt" -i "${keyFile}" ) 2> /dev/null \
        && fail "must fail with nonexistent archive"
    return 0
}

testVerifyMissingIdentityFails() {
    ( verifySecureArchive "${archiveFile}" ) 2> /dev/null \
        && fail "must fail without identity"
    return 0
}

# ─── README ──────────────────────────────────────────────────────────────────

testPublicReadmeStructure() {
    local readme="${outerExtractDir}/${_archiveReadMeName}"
    assertInFile 'SECURE ARCHIVE' "${readme}"
    assertInFile 'test-' "${readme}"
    assertInFile "made by ${ _archiveUser; } on the computer named " "${readme}"
    assertInFile 'encrypted.tar.xz.age' "${readme}"
    assertInFile 'Extract with valt' "${readme}"
    assertInFile 'Extract Manually' "${readme}"
    assertInFile 'age -d' "${readme}"
    assertInFile 'minisign -V' "${readme}"
}

# The README says how to recover with Nix: with the valt release current when it was made (see valtReleaseTag), and
# with the latest version

testPublicReadmeRecoverCommand() {
    local readme="${outerExtractDir}/${_archiveReadMeName}"
    assertInFile 'Extract with Nix' "${readme}"
    assertInFile "nix run github:phoggy/valt/${ valtReleaseTag; }#recover -- decrypt test-" "${readme}"
    assertInFile 'nix run github:phoggy/valt#recover -- decrypt test-' "${readme}"
    assertNotInFile '${RECOVER_COMMANDS}' "${readme}"
    assertNotInFile 'phoggy.github.io' "${readme}"
}

testPublicReadmeNoNotes() {
    assertNotInFile '▋ Notes' "${outerExtractDir}/${_archiveReadMeName}"
}

testPublicReadmeWithNotes() {
    local outputDir; outputDir="${ makeTempDir; }"
    local file; file="${ newSecureArchive -C "${testInputDir}" file1.txt file2.txt subdir \
        -i "${keyFile}" -R "${pubFile}" -n noted -o "${outputDir}" -u 'keep these files safe'; }"
    local extractDir; extractDir="${ makeTempDir; }"
    tar xJf "${file}" -C "${extractDir}" || fail
    assertInFile '▋ Notes' "${extractDir}/${_archiveReadMeName}"
    assertInFile 'keep these files safe' "${extractDir}/${_archiveReadMeName}"
}

testPrivateReadmeStructure() {
    local readme="${innerExtractDir}/${_archiveReadMeName}"
    assertInFile 'SECURE ARCHIVE CONTENTS' "${readme}"
    assertInFile 'test-' "${readme}"
    assertInFile "made by ${ _archiveUser; } on the computer named " "${readme}"
    assertInFile 'payload.tar' "${readme}"
    assertInFile 'Verify' "${readme}"
    assertInFile 'minisign -V' "${readme}"
    assertNotInFile 'age -d' "${readme}"
}

# The commands that each README lists for extracting by hand work as given, and put the contents in a directory of their
# own, showing them. Those of age are left out, as they ask for the passphrase: what they make is copied instead.

testReadmesManualSteps() {
    local source dir line output
    local -a lines
    for source in "${outerExtractDir}" "${innerExtractDir}"; do
        dir="${ makeTempDir; }"
        cp "${source}"/* "${dir}" && cp "${innerExtractDir}/decrypted.tar.xz" "${dir}" || fail
        mapfile -t lines < <(gawk '/^▋/{ in_ = /Extract Manually/ } in_ && /^       (minisign|tar|mkdir) /' "${dir}/${_archiveReadMeName}")
        (( ${#lines[@]} >= 2 )) || fail "no commands found in ${source}"
        for line in "${lines[@]}"; do
            output="${ bash -c "cd ${dir@Q} && ${line}" 2>&1; }" || fail "'${line}' failed: ${output}"
        done
        assertContains 'subdir/file3.txt' "${output}" "the last command must show the files"
        assertInFile 'nested content' "${dir}/extracted/subdir/file3.txt"
        [[ ! -e ${dir}/file1.txt ]] || fail "the contents must not be among the archive's own files"
    done
}

testPrivateReadmeNoNotes() {
    assertNotInFile '▋ Notes' "${innerExtractDir}/${_archiveReadMeName}"
}

testPrivateReadmeWithNotes() {
    local outputDir; outputDir="${ makeTempDir; }"
    local file; file="${ newSecureArchive -C "${testInputDir}" file1.txt file2.txt subdir \
        -i "${keyFile}" -R "${pubFile}" -n noted-private -o "${outputDir}" -u 'private note here'; }"
    local outerDir; outerDir="${ makeTempDir; }"
    tar xJf "${file}" -C "${outerDir}" || fail
    local innerDir; innerDir="${ makeTempDir; }"
    decrypt -i "${keyFile}" -o "${innerDir}/decrypted.tar.xz" "${outerDir}/${_archiveEncryptedName}" || fail
    tar xJf "${innerDir}/decrypted.tar.xz" -C "${innerDir}" || fail
    assertInFile '▋ Notes' "${innerDir}/${_archiveReadMeName}"
    assertInFile 'private note here' "${innerDir}/${_archiveReadMeName}"
}

# An '&' or a backslash in the notes or the archive's name is kept (unquoted, bash would replace an '&' in the
# replacement of ${var//pattern/replacement} with what was matched, and drop a backslash)

testReadmeKeepsSpecialCharacters() {
    local outputDir; outputDir="${ makeTempDir; }"
    local file; file="${ newSecureArchive -C "${testInputDir}" file1.txt -i "${keyFile}" -R "${pubFile}" -n 'R&D' \
        -o "${outputDir}" -u 'Deeds & wills: AT&T folder, C:\Users\alex'; }"
    local extractDir; extractDir="${ makeTempDir; }"
    tar xJf "${file}" -C "${extractDir}" || fail
    local readme; readFile "${extractDir}/${_archiveReadMeName}" readme
    assertContains 'Deeds & wills: AT&T folder, C:\Users\alex' "${readme}"
    assertContains "decrypt ${ baseName "${file}"; } -i <private-key-file>" "${readme}"
    [[ ${readme} != *'${'* ]] || fail "no placeholder may be left in the README"
}

# ─── Options ─────────────────────────────────────────────────────────────────

# Archive names include a timestamp to the second. Tests that predict a name start at the beginning of a second, so the
# archive is created within the same second.

waitForNewSecond() {
    local second; second="${ date '+%S'; }"
    while [[ ${ date '+%S'; } == "${second}" ]]; do
        sleep 0.05
    done
}

testForceOverwrite() {
    local outputDir; outputDir="${ makeTempDir; }"
    waitForNewSecond
    local ts; ts="${ timeStamp UTC; }"
    touch "${outputDir}/overwrite-${ts}.valt" "${outputDir}/overwrite-${ts}.valt.pub"
    local file; file="${ newSecureArchive -C "${testInputDir}" file1.txt \
        -i "${keyFile}" -R "${pubFile}" -n overwrite -z UTC -o "${outputDir}" --force; }"
    assertFile "${file}"
}

testNoForceFailsOnConflict() {
    local outputDir; outputDir="${ makeTempDir; }"
    waitForNewSecond
    local ts; ts="${ timeStamp UTC; }"
    touch "${outputDir}/conflict-${ts}.valt"
    ( newSecureArchive -C "${testInputDir}" file1.txt \
        -i "${keyFile}" -R "${pubFile}" -n conflict -z UTC -o "${outputDir}" ) 2> /dev/null \
        && fail "must fail when archive already exists"
    return 0
}

testDefaultTimeZoneIsLocal() {
    local outputDir; outputDir="${ makeTempDir; }"
    local file; file="${ newSecureArchive -C "${testInputDir}" file1.txt -i "${keyFile}" -R "${pubFile}" -n zone -o "${outputDir}"; }"
    [[ ${file} == "${outputDir}"/zone-*_"${ date '+%Z'; }".valt ]] || fail "the archive name must use the local time zone: ${file}"
}

# macOS metadata (here a Finder tag) of the INPUT files is kept unless --no-mac-metadata, and never kept for the
# archive's own files. macOS only: other systems' tar does not record it.

newTaggedArchive() {
    local -n taggedArchiveRef=$1; shift
    local inputDir; inputDir="${ makeTempDir; }"
    echo 'tagged' > "${inputDir}/tagged.txt"
    xattr -w com.apple.metadata:_kMDItemUserTags '("Red\n6")' "${inputDir}/tagged.txt" || fail
    local outputDir; outputDir="${ makeTempDir; }"
    taggedArchiveRef="${ newSecureArchive -C "${inputDir}" tagged.txt -i "${keyFile}" -R "${pubFile}" -n tagged -o "${outputDir}" "$@"; }"
    local metadataHeaders; metadataHeaders="${ xz -dc "${taggedArchiveRef}" | grep -ac 'LIBARCHIVE.xattr'; }"
    assertEqual 0 "${metadataHeaders}" "the archive's own files must have no macOS metadata"
}

testMacMetadataKeptByDefault() {
    (( onMacOS && _bsdTar )) && command -v xattr > /dev/null || return 0 # only macOS tar keeps it (not GNU tar, e.g. in Nix)
    local archive; newTaggedArchive archive
    local destDir; destDir="${ makeTempDir; }"
    extractSecureArchive -i "${keyFile}" -o "${destDir}" "${archive}" > /dev/null 2>&1 || fail "extract failed"
    assertContains '_kMDItemUserTags' "${ xattr "${destDir}/tagged.txt"; }" "the Finder tag must be kept by default"
}

testNoMacMetadata() {
    (( onMacOS )) && command -v xattr > /dev/null || return 0
    local archive; newTaggedArchive archive --no-mac-metadata
    local destDir; destDir="${ makeTempDir; }"
    extractSecureArchive -i "${keyFile}" -o "${destDir}" "${archive}" > /dev/null 2>&1 || fail "extract failed"
    assertEqual 'tagged' "${ cat "${destDir}/tagged.txt"; }"
    [[ ${ xattr "${destDir}/tagged.txt"; } != *_kMDItemUserTags* ]] || fail "--no-mac-metadata must drop the Finder tag"
}

testNoPublicCompanion() {
    local outputDir; outputDir="${ makeTempDir; }"
    local file; file="${ newSecureArchive -C "${testInputDir}" file1.txt -i "${keyFile}" -R "${pubFile}" -n nopub -o "${outputDir}" --no-public; }"
    assertFile "${file}"
    assertFileDoesNotExist "${file}.pub"
}

testCustomName() {
    local outputDir; outputDir="${ makeTempDir; }"
    local file; file="${ newSecureArchive "${testInputDir}" -i "${keyFile}" -R "${pubFile}" \
        -n myarchive -o "${outputDir}"; }"
    assertContains 'myarchive-' "${file}"
}

testCustomOutputDir() {
    local outputDir; outputDir="${ makeTempDir; }"
    local file; file="${ newSecureArchive "${testInputDir}" -i "${keyFile}" -R "${pubFile}" \
        -n outdir-test -o "${outputDir}"; }"
    assertContains "${outputDir}" "${file}"
    assertFile "${file}"
}

testSpacesInNameAndOutputDir() {
    local outputDir; outputDir="${ makeTempDir; }/My Backups"
    mkdir "${outputDir}" || fail
    local file; file="${ newSecureArchive -C "${testInputDir}" file1.txt -i "${keyFile}" -R "${pubFile}" -n 'tax 2026' \
        -o "${outputDir}"; }" || fail "a space in the name or output directory must work"
    assertContains "${outputDir}/tax 2026-" "${file}"
    assertFile "${file}"
    assertFile "${file}.pub"
    assertTrue "the archive must verify" verifySecureArchive "${file}" -i "${keyFile}"
}

# Not making an archive because the user does not want temp files on disk is a failure, so that, for example,
# 'valt archive create docs && rm -rf docs' does not delete docs

testDecliningDiskTempFails() {
    local outputDir; outputDir="${ makeTempDir; }"
    local answer output script
    local -x rayvnTest_NoRamTemp=1 rayvnTest_ValtKeyPassphrase="${rayvnTest_ValtKeyPassphrase}"
    # lint-skip-start (a script for another shell)
    script='
        rayvnTest_ModifiableFunctions=1
        source rayvn.up valt/archive
        confirm() { local -n answerRef=$4; [[ ${answer} == canceled ]] && return 1; answerRef=${answer}; }
        newSecureArchive "$@"'
    # lint-skip-end
    for answer in 0 canceled; do
        output="${ answer="${answer}" bash -c "${script}" bash -C "${testInputDir}" file1.txt \
            -i "${keyFile}" -R "${pubFile}" -n declined -o "${outputDir}" 2>&1; }"
        assertNotEqual 0 $? "declining (${answer}) must fail"
        assertContains 'no archive was made' "${output}"
        assertEqual '' "${ ls "${outputDir}"; }" "no archive may be made"
    done
    output="${ answer=1 bash -c "${script}" bash -C "${testInputDir}" file1.txt -i "${keyFile}" \
        -R "${pubFile}" -n accepted -o "${outputDir}" 2>&1; }"
    assertEqual 0 $? "continuing must make the archive: ${output}"
}

# Opening or checking an archive also asks before decrypting it on disk, once, and does nothing if declined

testAsksBeforeDecryptingOnDisk() {
    local outputDir; outputDir="${ makeTempDir; }"
    local answer only output script
    local -x rayvnTest_NoRamTemp=1 rayvnTest_ValtKeyPassphrase="${rayvnTest_ValtKeyPassphrase}"
    # lint-skip-start (a script for another shell)
    script='
        rayvnTest_ModifiableFunctions=1
        source rayvn.up valt/archive
        confirm() { echo ASKED; local -n answerRef=$4; [[ ${answer} == canceled ]] && return 1; answerRef=${answer}; }
        [[ ${only} != extract ]] && verifySecureArchive "$1" -i "$2"
        [[ ${only} != verify ]] && extractSecureArchive "$1" -i "$2" -o "$3"
        exit 0'
    # lint-skip-end
    for answer in 0 canceled; do
        for only in verify extract; do
            output="${ only="${only}" answer="${answer}" bash -c "${script}" _ "${archiveFile}" "${keyFile}" "${outputDir}" 2>&1; }"
            assertNotEqual 0 $? "declining (${answer}) to ${only} must fail"
            assertContains 'the archive was not decrypted' "${output}"
            assertEqual '' "${ ls "${outputDir}"; }" "nothing may be extracted"
        done
    done
    output="${ only='' answer=1 bash -c "${script}" _ "${archiveFile}" "${keyFile}" "${outputDir}" 2>&1; }"
    assertEqual 0 $? "continuing must verify and extract: ${output}"
    assertEqual 1 "${ grep -c ASKED <<< "${output}"; }" "it must ask once"
    assertFile "${outputDir}/file1.txt"
}

# A restore has asked about the disk already, so opening its archive does not ask again

testRestoreAsksOnceAboutDisk() {
    local output
    # lint-skip-start (a script for another shell)
    output="${ rayvnTest_NoRamTemp=1 bash -c '
        rayvnTest_ModifiableFunctions=1
        source rayvn.up valt/archive valt/source
        confirm() { echo ASKED; local -n answerRef=$4; answerRef=1; }
        _sourceSecureDir workDir 10 "the restored data"
        _makeInnerDir "$1" innerDir
        [[ -d ${workDir} && -d ${innerDir} ]] && echo MADE' _ "${archiveFile}" 2>&1; }"
    # lint-skip-end
    assertContains MADE "${output}"
    assertEqual 1 "${ grep -c ASKED <<< "${output}"; }" "it must ask once: ${output}"
}

# ─── Extract ─────────────────────────────────────────────────────────────────

testExtractSecureArchive() {
    local outputDir; outputDir="${ makeTempDir; }"
    extractSecureArchive "${archiveFile}" -i "${keyFile}" -o "${outputDir}"
    assertFile "${outputDir}/file1.txt"
    assertFile "${outputDir}/file2.txt"
    assertFile "${outputDir}/subdir/file3.txt"
    assertInFile 'hello from file1' "${outputDir}/file1.txt"
    assertInFile 'nested content' "${outputDir}/subdir/file3.txt"
}

# File names are kept as they are: macOS tar, by default, would decompose accented letters (ñ into n and a combining ~)

testExtractKeepsFileNames() {
    local name=$'ñandú – café.txt' dirName=$'déjà vu'
    local inputDir; inputDir="${ makeTempDir; }"
    mkdir "${inputDir}/${dirName}" || fail
    echo 'accented' > "${inputDir}/${name}" || fail
    echo 'nested' > "${inputDir}/${dirName}/${name}" || fail
    local outputDir; outputDir="${ makeTempDir; }"
    local archive
    archive="${ newSecureArchive -C "${inputDir}" "${name}" "${dirName}" -i "${keyFile}" -R "${pubFile}" -n accents \
        -o "${outputDir}"; }" || fail "could not make the archive"
    local destDir; destDir="${ makeTempDir; }"
    extractSecureArchive "${archive}" -i "${keyFile}" -o "${destDir}" > /dev/null 2>&1 || fail "extract failed"
    local -a found=()
    mapfile -t found < <(cd "${destDir}" && find . -type f | sort)
    assertEqual "${ printf '%s\n' "./${dirName}/${name}" "./${name}" | sort; }" "${ printf '%s\n' "${found[@]}"; }" \
        "file names must be extracted exactly as they were archived"
}

testExtractSecureArchiveCustomOutputDir() {
    local outputDir; outputDir="${ makeTempDir; }"
    extractSecureArchive "${archiveFile}" -i "${keyFile}" -o "${outputDir}"
    assertFile "${outputDir}/file1.txt"
}

testExtractSecureArchiveFailsOnTamperedOuter() {
    local tamperDir; tamperDir="${ makeTempDir; }"
    tar xJf "${archiveFile}" -C "${tamperDir}" || fail
    echo 'tampered' >> "${tamperDir}/${_archiveEncryptedName}"
    local tamperedArchive="${tamperDir}/tampered-extract.valt"
    tar cJf "${tamperedArchive}" -C "${tamperDir}" "${_archiveFiles[@]}" || fail
    local outputDir; outputDir="${ makeTempDir; }"
    ( extractSecureArchive "${tamperedArchive}" -i "${keyFile}" -o "${outputDir}" ) 2> /dev/null \
        && fail "must fail when encrypted archive is tampered"
    return 0
}

# Nothing is extracted if it would replace anything, unless --force is given; other files in the directory do not matter

testExtractKeepsExistingFiles() {
    local destDir; destDir="${ makeTempDir; }"
    mkdir "${destDir}/subdir" || fail
    echo 'other work' > "${destDir}/subdir/other.txt" || fail
    echo 'newer work' > "${destDir}/subdir/file3.txt" || fail
    local output; output="${ ( extractSecureArchive "${archiveFile}" -i "${keyFile}" -o "${destDir}" ) 2>&1; }"
    assertNotEqual 0 $? "extracting over an existing file must fail"
    output="${ stripAnsi "${output}"; }"
    assertContains 'use --force to overwrite' "${output}"
    assertContains 'subdir/file3.txt' "${output}"
    assertEqual 'newer work' "${ cat "${destDir}/subdir/file3.txt"; }" "the existing file must be kept"
    assertFileDoesNotExist "${destDir}/file1.txt"

    extractSecureArchive "${archiveFile}" -i "${keyFile}" -o "${destDir}" --force > /dev/null || fail "--force must extract"
    assertEqual 'nested content' "${ cat "${destDir}/subdir/file3.txt"; }"
    assertEqual 'other work' "${ cat "${destDir}/subdir/other.txt"; }"
    assertFile "${destDir}/file1.txt"

    # A file where the archive has a directory, and a link where it has a file, would be replaced too

    destDir="${ makeTempDir; }"
    echo 'a file' > "${destDir}/subdir" || fail
    assertFalse "a file must not be replaced by a directory" \
        eval '( extractSecureArchive "${archiveFile}" -i "${keyFile}" -o "${destDir}" ) 2> /dev/null'
    assertEqual 'a file' "${ cat "${destDir}/subdir"; }"
    output="${ ( extractSecureArchive "${archiveFile}" -i "${keyFile}" -o "${destDir}" ) 2>&1; }"
    assertEqual 1 "${ grep -c 'subdir' <<< "${output}"; }" "it must be listed once: ${output}"
    rm "${destDir}/subdir" || fail
    ln -s missing "${destDir}/file1.txt" || fail
    assertFalse "a dangling link must not be replaced" \
        eval '( extractSecureArchive "${archiveFile}" -i "${keyFile}" -o "${destDir}" ) 2> /dev/null'
    [[ -L ${destDir}/file1.txt ]] || fail "the link must be kept"
}

# tar lists some characters in names as escapes, and an archive need not list the directories of its files

testExtractFindsExistingOddNames() {
    local inputDir; inputDir="${ makeTempDir; }"
    local names=($'new\nline' $'tab\there' 'back\slash' $'x\0015' $'del\x7f' 'ñandú – café 🔥.txt' "it's \"quoted\"" 'star*[a]') name
    mkdir "${inputDir}/dir" || fail
    echo 'nested' > "${inputDir}/dir/nested.txt" || fail
    for name in "${names[@]}"; do
        echo 'archived' > "${inputDir}/${name}" || fail
    done
    local archive; archive="${ newSecureArchive -C "${inputDir}" dir/nested.txt "${names[@]}" -i "${keyFile}" -R "${pubFile}" \
        -n odd -o "${ makeTempDir; }"; }" || fail "could not make the archive"
    local destDir
    for name in "${names[@]}" dir; do
        destDir="${ makeTempDir; }"
        echo 'existing' > "${destDir}/${name}" || fail
        assertFalse "an existing file must stop the extraction: ${name@Q}" \
            eval '( extractSecureArchive "${archive}" -i "${keyFile}" -o "${destDir}" ) > /dev/null 2>&1'
        assertEqual 'existing' "${ cat "${destDir}/${name}"; }" "the existing file must be kept: ${name@Q}"
    done
    destDir="${ makeTempDir; }"
    extractSecureArchive "${archive}" -i "${keyFile}" -o "${destDir}" > /dev/null || fail "extracting to an empty directory failed"
    assertEqual 'archived' "${ cat "${destDir}/${names[0]}"; }"
}

# If extracting fails partway, e.g. because the disk is full, no incomplete file may have its final name, nor replace a
# good one. The stand-in tar extracts a cut short file, then fails.

testFailedExtractReplacesNothing() {
    local destDir; destDir="${ makeTempDir; }"
    echo 'good copy' > "${destDir}/file1.txt" || fail
    local shimDir; shimDir="${ makeTempDir; }"
    printf '%s\n' '#!/usr/bin/env bash' \
        'if [[ " $* " == *" -xpJf "* ]]; then echo hel > "${!#}/file1.txt"; echo "disk full" >&2; exit 1; fi' \
        "exec '${ command -v tar; }' \"\$@\"" > "${shimDir}/tar" && chmod +x "${shimDir}/tar" || fail
    local output; output="${ ( PATH="${shimDir}:${PATH}"; extractSecureArchive "${archiveFile}" -i "${keyFile}" \
        -o "${destDir}" --force ) 2>&1; }"
    assertNotEqual 0 $? "it must fail"
    assertContains "could not extract all of the archive's files" "${output}"
    assertEqual 'good copy' "${ cat "${destDir}/file1.txt"; }" "the good copy must be kept"
    local kept; kept="${ ls -Ad "${destDir}"/incomplete-extract-*; }"
    assertEqual 'hel' "${ cat "${kept}/file1.txt"; }" "what was extracted must be kept, elsewhere"
    assertContains "${kept##*/}" "${output}" "and it must say where"
    assertEqual 2 "${ ls -A "${destDir}" | wc -l | tr -d ' '; }" "nothing else may be left"
}

# Directories that cannot simply be renamed: without write permission and, on macOS, locked or with an access control
# list that denies deleting them, as ~/Documents has

testExtractMovesProtectedEntries() {
    local inputDir; inputDir="${ makeTempDir; }"
    mkdir "${inputDir}/readonly" "${inputDir}/Documents" || fail
    echo 'in readonly' > "${inputDir}/readonly/file" || fail
    echo 'in documents' > "${inputDir}/Documents/file" || fail
    echo 'locked' > "${inputDir}/locked" || fail
    chmod 555 "${inputDir}/readonly" || fail
    if (( onMacOS )); then
        /bin/chmod +a 'group:everyone deny delete' "${inputDir}/Documents" || fail
        /usr/bin/chflags uchg "${inputDir}/locked" || fail
    fi
    local archive; archive="${ newSecureArchive -C "${inputDir}" readonly Documents locked -i "${keyFile}" -R "${pubFile}" \
        -n protected -o "${ makeTempDir; }"; }" || fail "could not make the archive"
    local destDir; destDir="${ makeTempDir; }"
    extractSecureArchive "${archive}" -i "${keyFile}" -o "${destDir}" || fail "extract failed"
    assertEqual 'in readonly' "${ cat "${destDir}/readonly/file"; }"
    assertEqual 'in documents' "${ cat "${destDir}/Documents/file"; }"
    assertMode 555 "${destDir}/readonly"
    assertEqual 3 "${ ls -A "${destDir}" | wc -l | tr -d ' '; }" "no hidden directory may be left"
    if (( onMacOS && _bsdTar )); then # GNU tar (e.g. in Nix) keeps neither in an archive
        assertContains 'deny delete' "${ /bin/ls -lde "${destDir}/Documents"; }" "its access control list must be kept"
        assertContains 'uchg' "${ /bin/ls -lO "${destDir}/locked"; }" "its lock must be kept"
        assertEqual 'locked' "${ cat "${destDir}/locked"; }"
    fi
    local dir
    for dir in "${inputDir}" "${destDir}"; do
        _removeTree "${dir}" || fail "could not remove" path "${dir}"
        assertFileDoesNotExist "${dir}"
    done
}

# The output directory need not be writable if those in it that the archive has files for are, e.g. for / or /Users

testExtractIntoUnwritableParent() {
    local inputDir; inputDir="${ makeTempDir; }"
    mkdir -p "${inputDir}/alex" "${inputDir}/bob" && echo 'mine' > "${inputDir}/alex/file" || fail
    local archive; archive="${ newSecureArchive -C "${inputDir}" alex/file -i "${keyFile}" -R "${pubFile}" -n parent \
        -o "${ makeTempDir; }"; }" || fail "could not make the archive"
    local destDir; destDir="${ makeTempDir; }"
    mkdir "${destDir}/alex" && chmod 555 "${destDir}" || fail
    local output; output="${ ( extractSecureArchive "${archive}" -i "${keyFile}" -o "${destDir}" ) 2>&1; }"
    local status=$?
    chmod 755 "${destDir}" || fail
    assertEqual 0 ${status} "it must extract: ${output}"
    assertEqual 'mine' "${ cat "${destDir}/alex/file"; }"
    assertEqual 'file' "${ ls -A "${destDir}/alex"; }" "nothing else may be left"
}

# Directories are merged into those that exist, even if archived locked, or read only

testExtractMergesProtectedDirectories() {
    local inputDir; inputDir="${ makeTempDir; }"
    mkdir "${inputDir}/readonly" "${inputDir}/locked" || fail
    echo 'one' > "${inputDir}/readonly/file" || fail
    echo 'two' > "${inputDir}/locked/file" || fail
    chmod 555 "${inputDir}/readonly" || fail
    (( onMacOS )) && { /usr/bin/chflags uchg "${inputDir}/locked" || fail; }
    local archive; archive="${ newSecureArchive -C "${inputDir}" readonly locked -i "${keyFile}" -R "${pubFile}" -n merged \
        -o "${ makeTempDir; }"; }" || fail "could not make the archive"
    local destDir; destDir="${ makeTempDir; }"
    mkdir "${destDir}/readonly" "${destDir}/locked" || fail
    extractSecureArchive "${archive}" -i "${keyFile}" -o "${destDir}" || fail "extract failed"
    assertEqual 'one' "${ cat "${destDir}/readonly/file"; }"
    assertEqual 'two' "${ cat "${destDir}/locked/file"; }"
    assertEqual 2 "${ ls -A "${destDir}" | wc -l | tr -d ' '; }" "no hidden directory may be left"
    _removeTree "${inputDir}" || fail
}

# A file cannot replace a directory that has others in it: nothing may be extracted, even with --force

testExtractKeepsFullDirectory() {
    local destDir; destDir="${ makeTempDir; }"
    mkdir "${destDir}/file2.txt" || fail
    echo 'other work' > "${destDir}/file2.txt/other" || fail
    echo 'newer work' > "${destDir}/file1.txt" || fail
    local output; output="${ ( extractSecureArchive "${archiveFile}" -i "${keyFile}" -o "${destDir}" --force ) 2>&1; }"
    assertNotEqual 0 $? "it must fail"
    assertContains "a directory that is not empty" "${output}"
    assertEqual 'newer work' "${ cat "${destDir}/file1.txt"; }"
    assertEqual 'other work' "${ cat "${destDir}/file2.txt/other"; }"
}

# If a file cannot be put in place, the others are, and it is kept, even if the archive's own directory is protected

testFailedPlacingKeepsTheRest() {
    local inputDir; inputDir="${ makeTempDir; }"
    mkdir "${inputDir}/closed" || fail
    echo 'open' > "${inputDir}/open.txt" || fail
    echo 'new' > "${inputDir}/closed/file" || fail
    (( onMacOS )) && { /bin/chmod +a 'group:everyone deny delete' "${inputDir}" || fail; }
    local archive; archive="${ newSecureArchive -C "${inputDir}" . -i "${keyFile}" -R "${pubFile}" -n closed \
        -o "${ makeTempDir; }"; }" || fail "could not make the archive"
    local destDir; destDir="${ makeTempDir; }"
    mkdir "${destDir}/closed" && echo 'old' > "${destDir}/closed/file" && chmod 555 "${destDir}/closed" || fail
    local output; output="${ ( extractSecureArchive "${archive}" -i "${keyFile}" -o "${destDir}" --force ) 2>&1; }"
    local status=$?
    chmod 755 "${destDir}/closed" || fail
    if (( EUID )); then # root can write in it
        assertNotEqual 0 ${status} "it must fail"
        assertContains "could not put all of the archive's files in" "${output}"
        assertEqual 'old' "${ cat "${destDir}/closed/file"; }"
        assertEqual 'open' "${ cat "${destDir}/open.txt"; }"
        local -a kept=("${destDir}"/incomplete-extract-*)
        assertEqual 'new' "${ cat "${kept[0]}/closed/file"; }" "the file that could not be put in place must be kept"
    fi
    _removeTree "${inputDir}" || fail
}

# Files are copied, then renamed, into a directory on another volume (where the two temp directories are on different ones)

testPlaceOnAnotherVolume() {
    local to; to="${ makeTempDir; }"
    local from; from="${ mktemp -d "${TMPDIR:-/tmp}/valt-test-XXXXXX"; }" || fail
    [[ ${ _deviceOf "${from}"; } != "${ _deviceOf "${to}"; }" ]] || echo "only one volume to test with"
    mkdir "${from}/dir" "${to}/dir" || fail
    echo 'new' > "${from}/dir/file" || fail
    echo 'old' > "${to}/dir/file" || fail
    ln -s missing "${from}/link" || fail
    chmod 640 "${from}/dir/file" || fail
    _placeExtracted "${from}" "${to}" || { rm -rf "${from}"; fail "it must succeed"; }
    assertEqual 'new' "${ cat "${to}/dir/file"; }"
    assertMode 640 "${to}/dir/file"
    assertEqual 'missing' "${ readlink "${to}/link"; }"
    assertEqual 2 "${ ls -A "${to}" | wc -l | tr -d ' '; }" "nothing else may be left"
    rm -rf "${from}"
}

# If copying to another volume fails partway, e.g. because it is full, the good file there is kept. A directory above it
# that is on yet another volume, and not writable, does not matter if nothing goes directly into it. Volumes, and a full
# one, are pretended.

testFailedCopyToAnotherVolume() {
    local from to; from="${ makeTempDir; }"; to="${ makeTempDir; }"
    mkdir -p "${from}/home/alex" "${to}/home/alex" || fail
    echo 'new and longer' > "${from}/home/alex/file" || fail
    echo 'good' > "${to}/home/alex/file" || fail
    chmod 555 "${to}/home" || fail
    local script='
        rayvnTest_ModifiableFunctions=1
        source rayvn.up "valt/archive"
        _deviceOf() { [[ $1 == "${toDir}" || $1 == "${toDir}/home" ]] && echo 3 || echo 2; }
        if [[ -n ${full} ]]; then
            _deviceOf() { [[ $1 == "${toDir}"* ]] && echo 3 || echo 2; }
            cp() { echo cut > "${@: -1}/file"; return 1; }
        fi
        _placeExtracted "${fromDir}" "${toDir}"'
    local output; output="${ full=1 fromDir="${from}" toDir="${to}" bash -c "${script}" 2>&1; }"
    assertNotEqual 0 $? "it must fail when the copy does"
    assertEqual 'good' "${ cat "${to}/home/alex/file"; }" "the good file must be kept"
    assertEqual 'file' "${ ls -A "${to}/home/alex"; }" "no partial copy may be left"
    assertEqual 'new and longer' "${ cat "${from}/home/alex/file"; }" "what was extracted must be kept"

    output="${ full='' fromDir="${from}" toDir="${to}" bash -c "${script}" 2>&1; }"
    assertEqual 0 $? "a directory that nothing goes into need not be writable: ${output}"
    assertEqual 'new and longer' "${ cat "${to}/home/alex/file"; }"
    chmod 755 "${to}/home" || fail
}

# A valt that only Nix runs is not installed

testInstalledChoice() {
    local script='rayvnTest_ModifiableFunctions=1; source rayvn.up "valt/archive"
        _archiveInstalledChoice valt; valtCommand() { echo "nix run x --"; }; _archiveInstalledChoice valt; _archiveInstalledChoice abc'
    assertEqual $'Restore with valt (installed)\nRestore with this valt\nRestore with abc (installed)' "${ bash -c "${script}"; }"
}

# GNU tar must not warn of macOS details that it does not know: here, a made-up one, in a pax header

testExtractIgnoresUnknownKeywords() {
    if ! tar --version | grep -q 'GNU tar'; then echo "GNU tar only"; return 0; fi
    local dir; dir="${ makeTempDir; }"
    echo 'text' > "${dir}/file" || fail
    tar -C "${dir}" --format=pax --pax-option='LIBARCHIVE.creationtime:=1' -cJf "${dir}/payload.tar" file || fail
    [[ ${ tar tJf "${dir}/payload.tar" 2>&1; } == *'unknown extended header'* ]] || fail "plain tar must warn"
    mkdir "${dir}/out" || fail
    assertEqual '' "${ ( _extractPayload "${dir}/payload.tar" "${dir}/out" 0 ) 2>&1; }"
    assertEqual 'text' "${ cat "${dir}/out/file"; }"
}

# Restoring with --from needs a valt that has it, so not the release that made the backup if that is older

testRestoreNixForSigner() {
    local file; file="${ makeTempFile; }"
    local -A expected=([v0.10.0]=/release [v0.9.1]=/release [v0.11.0]=/v0.11.0 [v1.0.0]=/v1.0.0) tag
    for tag in "${!expected[@]}"; do
        echo "{\"tool\": \"valt\", \"restore\": {\"nix\": \"github:phoggy/valt/${tag}\"}}" > "${file}" || fail
        assertEqual "github:phoggy/valt${expected[${tag}]}" "${ _archiveRestoreNix "${file}" alex.pub; }"
        assertEqual "github:phoggy/valt/${tag}" "${ _archiveRestoreNix "${file}"; }"
    done
}

# rayvn's umask (0077) must not take the group's and others' permissions from the files extracted

testExtractKeepsPermissions() {
    local inputDir; inputDir="${ makeTempDir; }"
    local -A modes=([plain]=644 [script]=755 [shared]=664 [private]=600 [readonly]=444 [dir]=775) # [dir] is a directory
    local name
    mkdir "${inputDir}/dir" || fail
    for name in "${!modes[@]}"; do
        [[ ${name} == dir ]] || echo "${name}" > "${inputDir}/${name}" || fail
        chmod "${modes[${name}]}" "${inputDir}/${name}" || fail
    done
    local archive; archive="${ newSecureArchive -C "${inputDir}" "${!modes[@]}" -i "${keyFile}" -R "${pubFile}" -n modes \
        -o "${ makeTempDir; }"; }" || fail "could not make the archive"
    local destDir; destDir="${ makeTempDir; }"
    extractSecureArchive "${archive}" -i "${keyFile}" -o "${destDir}" > /dev/null || fail "extract failed"
    for name in "${!modes[@]}"; do
        assertMode "${modes[${name}]}" "${destDir}/${name}"
    done
}

assertMode() {
    local mode; mode="${ _fileMode "$2"; }"
    assertEqual "$1" "${mode#0}" "permissions of $2" # macOS gives four digits
}

# Directories that already exist keep their permissions, including the output directory, for which an archive made with
# '-C DIR .' has an entry: opening them would expose their other files

testExtractKeepsExistingDirPermissions() {
    local inputDir; inputDir="${ makeTempDir; }"
    mkdir "${inputDir}/docs" "${inputDir}/readonly" "${inputDir}/new" || fail
    echo 'archived' > "${inputDir}/docs/file" || fail
    chmod 755 "${inputDir}" "${inputDir}/docs" "${inputDir}/new" && chmod 555 "${inputDir}/readonly" || fail
    local archive; archive="${ newSecureArchive -C "${inputDir}" . -i "${keyFile}" -R "${pubFile}" -n dirs \
        -o "${ makeTempDir; }"; }" || fail "could not make the archive"
    local destDir; destDir="${ makeTempDir; }"
    mkdir "${destDir}/docs" "${destDir}/readonly" || fail
    chmod 700 "${destDir}" "${destDir}/docs" && chmod 750 "${destDir}/readonly" || fail
    local force
    for force in '' --force; do
        extractSecureArchive "${archive}" -i "${keyFile}" -o "${destDir}" ${force} > /dev/null || fail "extract failed"
        assertEqual 'archived' "${ cat "${destDir}/docs/file"; }"
        assertMode 700 "${destDir}"
        assertMode 700 "${destDir}/docs"
        assertMode 750 "${destDir}/readonly"
        assertMode 755 "${destDir}/new"
    done
}

# ─── Validation ──────────────────────────────────────────────────────────────

testMissingIdentityFails() {
    ( newSecureArchive "${testInputDir}" -R "${pubFile}" ) 2> /dev/null \
        && fail "must fail without identity"
    return 0
}

# A recipient may be given as a private key, which has a passphrase of its own: it is only read once, before the
# maker's key is unlocked

testRecipientPrivateKeyWithOwnPassphrase() {
    local dir bobPub bobKey; dir="${ makeTempDir; }"
    ( rayvnTest_ValtKeyPassphrase='bob-test-passphrase-98765'; newValtKeys bob "${dir}" bobPub bobKey ) > /dev/null 2>&1 || fail
    echo hello > "${dir}/hello.txt"
    local archive; archive="${ env -u rayvnTest_ValtKeyPassphrase rayvnTest_ModifiableFunctions=1 mine="${rayvnTest_ValtKeyPassphrase}" bash -c '
        source rayvn.up "valt/archive"
        _prepareKey() {
            [[ -n ${rayvnTest_ValtKeyPassphrase} ]] && return 0
            [[ $1 == */bob.key ]] && rayvnTest_ValtKeyPassphrase=bob-test-passphrase-98765 || rayvnTest_ValtKeyPassphrase="${mine}"
        }
        eval "_original${ declare -f recipient; }"
        recipient() { local rayvnTest_ValtKeyPassphrase="${rayvnTest_ValtKeyPassphrase}"; _prepareKey "$1"; _originalrecipient "$1"; }
        newSecureArchive "$2/hello.txt" -i "$1" -R "$2/bob.key" -o "$2"' - "${keyFile}" "${dir}"; }" || fail "could not make it"
    assertFile "${archive}"
}

testMissingRecipientFails() {
    ( newSecureArchive "${testInputDir}" -i "${keyFile}" ) 2> /dev/null \
        && fail "must fail without recipient"
    return 0
}

testMissingInputFails() {
    ( newSecureArchive -i "${keyFile}" -R "${pubFile}" ) 2> /dev/null \
        && fail "must fail without input files"
    return 0
}

# With no USER, as in a container, an archive is still named after the user

testArchiveNameWithoutUser() {
    local archive; archive="${ unset USER; newSecureArchive -C "${testInputDir}" file1.txt -i "${keyFile}" -R "${pubFile}" \
        -o "${ makeTempDir; }" 2> /dev/null; }" || fail "creating the archive failed"
    assertContains "/${ id -un; }-20" "${archive}"
    assertEqual 'valt' "${ unset USER; id() { echo 1234; return 1; }; _archiveUser; }" "a user with only a number has no name"
}

# With RAM-backed temp storage, opening an archive says nothing about the disk (without, see testAsksBeforeDecryptingOnDisk)

testDiskTempSaysWhy() {
    local archive; archive="${ newSecureArchive -C "${testInputDir}" file1.txt -i "${keyFile}" -R "${pubFile}" -n disk \
        -o "${ makeTempDir; }" 2> /dev/null; }" || fail "creating the archive failed"
    local output
    output="${ extractSecureArchive -i "${keyFile}" -o "${ makeTempDir; }" "${archive}" 2>&1 > /dev/null; }"
    [[ ${output} != *'on disk'* ]] || fail "RAM-backed storage must not warn"

    # The reason is given when it is too little space

    output="${ rayvnTest_ValtKeyPassphrase="${rayvnTest_ValtKeyPassphrase}" bash -c '
        rayvnTest_ModifiableFunctions=1; source rayvn.up "valt/archive"
        makeSecureTempDir() { local -n _dirRef=$1 _ramRef=$2; _dirRef="${ makeTempDir; }"; _ramRef=0; }
        secureTempShortage() { echo "it needs $1 MB"; }
        confirm() { local -n answerRef=$4; answerRef=1; }
        verifySecureArchive -i "$1" "$2"
    ' - "${keyFile}" "${archive}" 2>&1; }" || fail "${output}"
    assertContains 'to decrypt the archive in (it needs 66 MB).' "${output}"
}

# ─── Included files ──────────────────────────────────────────────────────────

# showIncludedFiles shows an older archive's included files (see Included files) in name order, each with its note, or
# else how to open it

testShowIncludedFiles() {
    local included; included="${ makeTempDir; }"
    touch "${included}/tokens.2fas.age" "${included}/other.txt.age" "${included}/notes.txt"
    printf 'Authenticator tokens.\nImport them in the app.\n' > "${included}/tokens.2fas.age.note"
    local output; output="${ stripAnsi "${ showIncludedFiles "${included}" 'Where they are:' "${keyFile}" 2>&1; }"; }"
    assertContains 'Included Files Found' "${output}"
    assertContains 'Where they are:' "${output}"
    assertContains 'tokens.2fas.age (note follows)' "${output}"
    assertContains 'Import them in the app.' "${output}"
    assertContains 'other.txt.age (no note)' "${output}"
    assertContains "Open it with the same key: valt decrypt ${included}/other.txt.age -i ${keyFile}" "${output}" # instead of a note
    [[ ${output} != *notes.txt* ]] || fail "only .age and .valt files are shown: ${output}"
    [[ ${output%%tokens.2fas.age*} == *other.txt.age* ]] || fail "files must be in name order: ${output}"
    assertEqual '' "${ showIncludedFiles "${ makeTempDir; }"; }"
}

# ─── Manifests ───────────────────────────────────────────────────────────────

# Writes a manifest like another program's to a file, setting the named var to its path; with 'no-nix', it offers no Nix way.

newManifestFile() {
    local -n _nmfRef=$1
    local nix='"nix": "github:alex/notekeeper/v0.2.0#restore",'
    [[ ${2:-} == no-nix ]] && nix=''
    _nmfRef="${ makeTempDir; }/manifest.json"
    cat > "${_nmfRef}" << MANIFEST
{ "kind": "notekeeper backup", "tool": "notekeeper", "version": "0.2.0", "extract": "discouraged",
  "restore": { "args": ["restore", "{archive}", "-i", "{identity}"], ${nix} "brew": "alex/tap/notekeeper" } }
MANIFEST
}

# Creates an archive of the test input with a manifest, setting the named vars to the archive and manifest paths.

newManifestArchive() {
    local -n _nmaArchiveRef=$1
    local -n _nmaManifestRef=$2
    newManifestFile _nmaManifestRef
    local outputDir; outputDir="${ makeTempDir; }"
    _nmaArchiveRef="${ newSecureArchive -C "${testInputDir}" file1.txt -i "${keyFile}" -R "${pubFile}" -n test -o "${outputDir}" \
        -m "${_nmaManifestRef}"; }" || fail "creating an archive with a manifest failed"
}

testManifestInsideEncryptionAndSigned() {
    local archive manifest; newManifestArchive archive manifest
    local outer inner; outer="${ makeTempDir; }"; inner="${ makeTempDir; }"
    tar xJf "${archive}" -C "${outer}" || fail
    [[ ! -e ${outer}/${_archiveManifestName} ]] || fail "the manifest must not be outside the encryption"
    decrypt -i "${keyFile}" -o "${inner}/decrypted.tar.xz" "${outer}/${_archiveEncryptedName}" || fail
    tar xJf "${inner}/decrypted.tar.xz" -C "${inner}" || fail
    assertEqual "${ jq -c . "${manifest}"; }" "${ jq -c 'del(.valtVersion, .archiveVersion)' "${inner}/${_archiveManifestName}"; }" \
        "the manifest given must be kept, with only the versions added"
    assertEqual "${_archiveVersion}" "${ jq -r .archiveVersion "${inner}/${_archiveManifestName}"; }"
    [[ -n ${ jq -r '.valtVersion // empty' "${inner}/${_archiveManifestName}"; } ]] || fail "the valt version must be added"
    verifyFileSignature "${keyFile}" "${inner}/${_archiveManifestName}" "${inner}/${_archiveManifestSigName}"
}

# An archive made without a manifest gets the default: a valt secure archive, with the versions it was made with

testDefaultManifest() {
    local manifest="${innerExtractDir}/${_archiveManifestName}"
    assertFile "${manifest}"
    verifyFileSignature "${keyFile}" "${manifest}" "${innerExtractDir}/${_archiveManifestSigName}"
    assertEqual 'valt secure archive' "${ jq -r .kind "${manifest}"; }"
    assertEqual 'valt' "${ jq -r .tool "${manifest}"; }"
    assertEqual "${ jq -r .valtVersion "${manifest}"; }" "${ jq -r .version "${manifest}"; }"
    assertEqual 'null' "${ jq -r .restore "${manifest}"; }" "the default manifest offers no restore"
}

testInvalidManifestRejected() {
    local bad; bad="${ makeTempDir; }/bad.json"
    echo '{ "tool": "notekeeper" }' > "${bad}" # no kind
    local output; output="${ ( newSecureArchive -C "${testInputDir}" file1.txt -i "${keyFile}" -R "${pubFile}" -n bad \
        -o "${ makeTempDir; }" -m "${bad}" ) 2>&1; }"
    assertContains "not a valid archive manifest" "${output}"
    echo '{ "kind": "x", "tool": "rm -rf", "restore": { "args": [] } }' > "${bad}" # not a command name
    output="${ ( newSecureArchive -C "${testInputDir}" file1.txt -i "${keyFile}" -R "${pubFile}" -n bad \
        -o "${ makeTempDir; }" -m "${bad}" ) 2>&1; }"
    assertContains "not a valid archive manifest" "${output}"
}

# What a received manifest says is used to run a program, so it is checked again, and shown as a shell would need it

testHostileManifest() {
    local good; newManifestFile good
    _isArchiveManifest "${good}" || fail "a valid manifest must be accepted"
    local bad; bad="${ makeTempDir; }/bad.json"
    local change
    for change in '.tool = "/tmp/x"' '.tool = "-x"' '.restore.nix = "--impure"' '.restore.nix = "a b"' \
                  '.restore.brew = "--cask"' '.restore.args += ["a\u001b[2Kb"]' '.restore.args += ["a\u202eb"]' \
                  '.restore.args += ["a\u3164b"]' '.restore.nix = "github:ph\u043eggy/valt"' '., .' \
                  '.kind = "x\u001b[31m"' '.version = "1\n2"' '.restore.args = "x"'; do
        jq "${change}" "${good}" > "${bad}" || fail
        _isArchiveManifest "${bad}" && fail "it must not be accepted: ${change}"
        ( runArchiveRestore "${bad}" installed a.valt a.key ) > /dev/null 2>&1 && fail "it must not be run: ${change}"
    done
    jq '.kind = "x\u001b[31m\u0007"' "${good}" > "${bad}" || fail
    assertEqual 'a x[31m, made with notekeeper 0.2.0' "${ _archiveManifestAbout "${bad}"; }"

    jq '.tool = "bash" | .restore.args = ["-c", "echo hi; rm x > ~/y"]' "${good}" > "${bad}" || fail
    local command; command="${ showArchiveRestoreCommand "${bad}" installed a.valt a.key; }"
    local -a words=(); eval "words=(${command})"
    assertEqual 'echo hi; rm x > ~/y' "${words[2]}" "an argument must stay one if the command is copied: ${command}"
    assertEqual 3 "${#words[@]}"

    # Whoever sends an archive also names it

    assertEqual '<private-key-file>' "${ _quotedPath '<private-key-file>'; }"
    [[ ${ _quotedPath $'<\e[2K>'; } != *$'\e'* ]] || fail "only a placeholder must be left as it is"

    command="${ showArchiveRestoreCommand "${good}" installed $'/x/my\e[2K notes.valt' '~/my keys/a.key'; }"
    assertEqual "notekeeper restore \$'/x/my\\E[2K notes.valt' -i ~/my\\ keys/a.key" "${command}"
}

handlerSaysNo() { cp "$1" "${handledManifest}"; return 1; }
handlerSaysYes() { cp "$1" "${handledManifest}"; return 0; }

testManifestHandlerDecidesExtraction() {
    local archive manifest; newManifestArchive archive manifest
    declare -g handledManifest; handledManifest="${ makeTempDir; }/handled.json"
    local outputDir; outputDir="${ makeTempDir; }"
    extractSecureArchive "${archive}" -i "${keyFile}" -o "${outputDir}" --manifest-handler handlerSaysNo || fail
    assertFileDoesNotExist "${outputDir}/file1.txt"
    assertEqual "${ jq -c . "${manifest}"; }" "${ jq -c 'del(.valtVersion, .archiveVersion)' "${handledManifest}"; }" "the handler must get the manifest"
    extractSecureArchive "${archive}" -i "${keyFile}" -o "${outputDir}" --manifest-handler handlerSaysYes || fail
    assertFile "${outputDir}/file1.txt"
}

# With the default manifest, the handler is given it (here deciding not to extract), and valt decrypt extracts quietly

testDefaultManifestHandled() {
    declare -g handledManifest; handledManifest="${ makeTempDir; }/handled.json"
    local outputDir; outputDir="${ makeTempDir; }"
    extractSecureArchive "${archiveFile}" -i "${keyFile}" -o "${outputDir}" --manifest-handler handlerSaysNo || fail
    assertEqual 'valt secure archive' "${ jq -r .kind "${handledManifest}"; }"
    local output; output="${ rayvnTest_ValtKeyPassphrase="${rayvnTest_ValtKeyPassphrase}" valt decrypt "${archiveFile}" \
        -i "${keyFile}" -o "${outputDir}" 2>&1 < /dev/null; }"
    assertEqual 0 $? "decrypt must succeed: ${output}"
    assertFile "${outputDir}/file1.txt"
    [[ ${output} != *'This archive is'* ]] || fail "a plain valt archive needs no explaining: ${output}"
}

# The program installed comes first, then Nix, then Homebrew, which is not offered once the program is installed

testRestorePathways() {
    local manifest noNix; newManifestFile manifest; newManifestFile noNix no-nix
    local -a pathways
    local -x rayvnTest_ArchiveCommands
    rayvnTest_ArchiveCommands='notekeeper nix brew'; archiveRestorePathways "${manifest}" pathways
    assertEqual 'installed nix' "${pathways[*]}"
    rayvnTest_ArchiveCommands='nix brew'; archiveRestorePathways "${manifest}" pathways
    assertEqual 'nix brew' "${pathways[*]}"
    rayvnTest_ArchiveCommands='brew'; archiveRestorePathways "${manifest}" pathways
    assertEqual 'brew' "${pathways[*]}"
    rayvnTest_ArchiveCommands='nix'; archiveRestorePathways "${noNix}" pathways
    assertEqual '' "${pathways[*]}" "a manifest with no Nix way must not offer Nix"
    rayvnTest_ArchiveCommands=''; archiveRestorePathways "${manifest}" pathways
    assertEqual '' "${pathways[*]}"
}

testShowRestoreCommands() {
    local manifest; newManifestFile manifest
    local output; output="${ showArchiveRestoreCommands "${manifest}" backup.valt '<key>'; }"
    assertContains 'notekeeper restore backup.valt -i <key>' "${output}"
    assertContains 'nix run github:alex/notekeeper/v0.2.0#restore -- restore backup.valt -i <key>' "${output}"
    assertContains $'brew tap alex/tap\n    brew trust --tap alex/tap\n    brew install alex/tap/notekeeper' \
        "${output}" "a third-party tap is tapped and trusted before installing from it"
}

testArchiveBrewTap() {
    assertEqual 'rayvn-central/tap' "${ _archiveBrewTap rayvn-central/tap/wardn; }"
    assertEqual '' "${ _archiveBrewTap wardn; }" "a formula from Homebrew's own tap needs no tap"
}

testReadmeRestoreSection() {
    local archive manifest; newManifestArchive archive manifest
    local outer; outer="${ makeTempDir; }"
    tar xJf "${archive}" -C "${outer}" || fail
    local readme; readFile "${outer}/${_archiveReadMeName}" readme
    assertContains '▋ Restore' "${readme}"
    assertContains 'This archive is a notekeeper backup, made with notekeeper 0.2.0.' "${readme}"
    assertContains "nix run github:alex/notekeeper/v0.2.0#restore -- restore ${ baseName "${archive}"; } -i <private-key-file>" \
        "${readme}"
    [[ ${ cat "${outerExtractDir}/${_archiveReadMeName}"; } != *'▋ Restore'* ]] || fail "an archive without a manifest needs no Restore section"
}

# Without a terminal, valt decrypt shows how to restore rather than extracting; --extract extracts, with a warning

testDecryptCommandRestoresInsteadOfExtracting() {
    local archive manifest; newManifestArchive archive manifest
    local outputDir; outputDir="${ makeTempDir; }"
    local output; output="${ rayvnTest_ValtKeyPassphrase="${rayvnTest_ValtKeyPassphrase}" valt decrypt "${archive}" \
        -i "${keyFile}" -o "${outputDir}" 2>&1 < /dev/null; }"
    assertEqual 0 $? "decrypt must succeed: ${output}"
    output="${ stripAnsi "${output}"; }"
    assertContains 'This archive is a notekeeper backup, made with notekeeper 0.2.0.' "${output}"
    assertContains "restore ${archive} -i" "${output}"
    assertFileDoesNotExist "${outputDir}/file1.txt"

    output="${ rayvnTest_ValtKeyPassphrase="${rayvnTest_ValtKeyPassphrase}" valt decrypt "${archive}" -i "${keyFile}" \
        -o "${outputDir}" --extract 2>&1 < /dev/null; }"
    assertEqual 0 $? "decrypt --extract must succeed: ${output}"
    assertContains 'extracting its files as asked' "${ stripAnsi "${output}"; }"
    assertFile "${outputDir}/file1.txt"
}

# A backup made by wardn 0.2 or earlier restores only with wardn 0.3.2, run by Nix: not with the wardn installed, nor
# the one Homebrew installs, which no longer can

testOldWardnBackup() {
    local dir; dir="${ makeTempDir; }"
    cat > "${dir}/manifest.json" << 'MANIFEST'
{ "kind": "wardn vault backup", "tool": "wardn", "version": "0.2.0", "extract": "discouraged",
  "restore": { "args": ["restore", "{archive}", "-i", "{identity}"],
               "nix": "github:phoggy/wardn/v0.2.0#restore", "brew": "rayvn-central/tap/wardn" } }
MANIFEST
    local archive; archive="${ newSecureArchive -C "${testInputDir}" file1.txt -i "${keyFile}" -R "${pubFile}" -n test \
        -o "${dir}" -m "${dir}/manifest.json"; }" || fail
    local command="nix run github:phoggy/wardn/v0.3.2#restore -- restore ${archive} -i"
    local -x rayvnTest_ValtKeyPassphrase="${rayvnTest_ValtKeyPassphrase}"
    local available output
    for available in 'wardn nix brew' 'wardn brew'; do
        output="${ rayvnTest_ArchiveCommands="${available}" valt decrypt "${archive}" -i "${keyFile}" -o "${dir}" 2>&1 < /dev/null; }"
        output="${ stripAnsi "${output}"; }"
        assertContains "${command}" "${output}"
        [[ ${output} != *installed:* && ${output} != *brew* && ${output} != *v0.2.0#* ]] ||
            fail "only the command that works must be shown: ${output}"
        [[ ${available} == *nix* ]] || assertContains "That needs Nix, which is not on this computer" "${output}"
    done
    assertFileDoesNotExist "${dir}/file1.txt"

    output="${ valt restore "${archive}" -i "${keyFile}" -o "${dir}" 2>&1 < /dev/null; }" && fail "valt cannot restore it"
    output="${ stripAnsi "${output}"; }"
    assertContains "made by wardn 0.2 or earlier, which valt cannot restore" "${output}"
    assertContains "${command}" "${output}"
}

# Without jq, valt cannot tell what an archive is, so it must not extract one that should be restored

testMissingJqStopsExtraction() {
    local archive manifest; newManifestArchive archive manifest
    local dir; dir="${ makeTempDir; }"
    local output
    output="${ (
        command() { [[ $* != '-v jq' ]] && builtin command "$@"; } # as if jq were not installed
        jq() { return 127; }
        extractSecureArchive "${archive}" -i "${keyFile}" -o "${dir}" --manifest-handler true
    ) 2>&1; }" && fail "extracting without jq must fail"
    assertContains "jq is not installed" "${output}"
    assertFileDoesNotExist "${dir}/file1.txt"
}

# ─── Signature kinds ─────────────────────────────────────────────────────────

testPostQuantumSignatureNames() {
    assertFile "${outerExtractDir}/encrypted.tar.xz.age.minisig2"
    assertFile "${outerExtractDir}/minisign2.pub"
    assertFile "${innerExtractDir}/payload.tar.minisig2"
    assertFile "${innerExtractDir}/manifest.json.minisig2"
    assertFile "${innerExtractDir}/minisign2.pub"
    assertEqual 'slh-dsa' "${ minisignAlgorithm "${outerExtractDir}/minisign2.pub"; }"
    assertInFile 'Version 2.0 or later, for its post-quantum (SLH-DSA) signatures.' \
        "${outerExtractDir}/${_archiveReadMeName}"
}

# The commands the READMEs give work as written, with minisign's default signature file names

testReadmeVerifyCommandsWork() {
    assertInFile 'minisign -V -p minisign2.pub -m encrypted.tar.xz.age' "${outerExtractDir}/${_archiveReadMeName}"
    assertInFile 'minisign -V -p minisign2.pub -m payload.tar' "${innerExtractDir}/${_archiveReadMeName}"
    ( cd "${outerExtractDir}" && minisign -V -p minisign2.pub -m encrypted.tar.xz.age -q ) ||
        fail "the public README's verify command must work"

    # Comparing the public key with the one in the private key

    assertInFile "age -d <key> | grep 'minisign2.pub'" "${outerExtractDir}/${_archiveReadMeName}"
    local fromKey; fromKey="${ decrypt -p "${keyFile}" | grep 'minisign2.pub'; }" || fail
    assertContains "${ tail -n 1 "${outerExtractDir}/minisign2.pub"; }" "${fromKey}"
    assertInFile "${ tail -n 1 "${outerExtractDir}/minisign2.pub"; }" "${pubFile}"
    ( cd "${innerExtractDir}" && minisign -V -p minisign2.pub -m payload.tar -q ) ||
        fail "the private README's verify command must work"
}

# The descriptions in the README's file trees line up, whatever the signature file names

testReadmeColumnsAligned() {
    local readme column
    for readme in "${outerExtractDir}/${_archiveReadMeName}" "${innerExtractDir}/${_archiveReadMeName}"; do
        column="${ gawk '/[├└]── / && / {2,}[A-Z(]/ { match($0, / {2,}[A-Z(]/); print RSTART + RLENGTH - 1 }' \
                   "${readme}" | sort -u; }"
        assertEqual 1 "${ wc -l <<< "${column}" | tr -d ' '; }" "the file tree in ${readme##*/} must be aligned"
    done
}

testEd25519KeyArchive() {
    local edKey="${valtHome}/test/fixtures/ed25519.key" edPub="${valtHome}/test/fixtures/ed25519.pub"
    local outputDir; outputDir="${ makeTempDir; }"
    local file; file="${ newSecureArchive -C "${testInputDir}" file1.txt -i "${edKey}" -R "${edPub}" -n ed \
        -o "${outputDir}"; }"
    local outerDir; outerDir="${ makeTempDir; }"
    tar xJf "${file}" -C "${outerDir}" || fail
    assertFile "${outerDir}/encrypted.tar.xz.age.minisig"
    assertFile "${outerDir}/minisign.pub"
    assertFileDoesNotExist "${outerDir}/minisign2.pub"
    assertNotInFile 'Version 2.0 or later' "${outerDir}/${_archiveReadMeName}"
    ( cd "${outerDir}" && minisign -V -p minisign.pub -m encrypted.tar.xz.age -q ) ||
        fail "the README's verify command must work for an Ed25519 key"

    verifySecureArchive "${file}" -i "${edKey}"
    local extractDir; extractDir="${ makeTempDir; }"
    extractSecureArchive -i "${edKey}" -o "${extractDir}" "${file}"
    assertInFile 'hello from file1' "${extractDir}/file1.txt"

    rm "${file}.pub" || fail
    extractPublicArchive "${file}"
    local pubDir; pubDir="${ makeTempDir; }"
    tar xJf "${file}.pub" -C "${pubDir}" || fail
    assertFile "${pubDir}/encrypted.tar.xz.age.minisig"
    assertFile "${pubDir}/minisign.pub"

    _useArchiveSignatures slh-dsa # as for the other tests
}

# When either file cannot be written, e.g. because the disk is full, neither may be left. A tar
# that fails part way through the last file stands in for a full disk.

testFailedWriteLeavesNothing() {
    local dir outDir; dir="${ makeTempDir; }"; outDir="${ makeTempDir; }"
    head -c 100000 /dev/urandom > "${dir}/photos"
    local output
    local bin; bin="${ makeTempDir; }"
    cat > "${bin}/tar" << EOF
#!/usr/bin/env bash
[[ \$1 == cJ && " \$* " == *" ${_archiveEncryptedName} "* ]] && { head -c 5000 /dev/zero; echo "tar: Write error" >&2; exit 1; }
exec "${ command -v tar; }" "\$@"
EOF
    chmod +x "${bin}/tar"
    output="${ ( PATH="${bin}:${PATH}"
        newSecureArchive -C "${dir}" photos -i "${keyFile}" -R "${pubFile}" -n full -o "${outDir}" ) 2>&1; }"
    assertNotEqual 0 $?
    assertContains "could not write" "${output}"
    assertEqual '' "${ ls -A "${outDir}"; }"

    # With --force, both of what was there must stay. The name has the time in it, so make it for the next few seconds.

    local i now
    now=${EPOCHSECONDS}
    for (( i = 0; i < 20; i++ )); do
        local stamp; printf -v stamp '%(%Y-%m-%d_%H.%M.%S_%Z)T' $(( now + i ))
        echo old > "${outDir}/full-${stamp}.valt"
        echo old > "${outDir}/full-${stamp}.valt.pub"
    done
    output="${ ( newSecureArchive -C "${dir}" photos -i "${keyFile}" -R "${pubFile}" -n full -o "${outDir}" ) 2>&1; }"
    assertContains "already exists" "${output}" "the names made here must be the ones used"
    output="${ ( PATH="${bin}:${PATH}"
        newSecureArchive -C "${dir}" photos -f -i "${keyFile}" -R "${pubFile}" -n full -o "${outDir}" ) 2>&1; }"
    assertContains "could not write" "${output}"
    assertEqual 40 "${ ls -A "${outDir}" | wc -l | tr -d ' '; }"
    assertEqual old "${ cat "${outDir}"/* | sort -u; }"
}

# A tar that fails before its output is encrypted must fail the archive

testFailedInnerTarFails() {
    local bin outDir; bin="${ makeTempDir; }"; outDir="${ makeTempDir; }"
    cat > "${bin}/tar" << EOF
#!/usr/bin/env bash
"${ command -v tar; }" "\$@" || exit
[[ \$1 == cJ && " \$* " == *" ${_archivePayloadName} "* ]] && exit 1
exit 0
EOF
    chmod +x "${bin}/tar"
    local output; output="${ ( PATH="${bin}:${PATH}"
        newSecureArchive -C "${testInputDir}" file1.txt -i "${keyFile}" -R "${pubFile}" -n inner -o "${outDir}" ) 2>&1; }"
    assertNotEqual 0 $?
    assertContains "could not encrypt the archive" "${output}"
    assertEqual '' "${ ls -A "${outDir}"; }"
}

# --force replaces an archive even if read only, but not what it links to

testForceReplacesArchive() {
    local outDir; outDir="${ makeTempDir; }"
    local i stamp now=${EPOCHSECONDS} archive
    echo old > "${outDir}/target"
    for (( i = 0; i < 20; i++ )); do # the name has the time in it
        printf -v stamp '%(%Y-%m-%d_%H.%M.%S_%Z)T' $(( now + i ))
        ln -s target "${outDir}/again-${stamp}.valt"
        echo old > "${outDir}/again-${stamp}.valt.pub"
        chmod 444 "${outDir}/again-${stamp}.valt.pub"
    done
    archive="${ newSecureArchive -C "${testInputDir}" file1.txt -f -i "${keyFile}" -R "${pubFile}" -n again -o "${outDir}"; }" || fail
    assertEqual old "${ cat "${outDir}/target"; }" "what the archive's name links to must stay"
    assertEqual 41 "${ ls -A "${outDir}" | wc -l | tr -d ' '; }" "the names made here must be the ones used"
    ( verifySecureArchive "${archive}" -i "${keyFile}" ) || fail
    (( ${ wc -c < "${archive}.pub"; } > 100 )) || fail "the public companion was not replaced"
}

# If the public companion cannot be put in place, an archive that was there must stay with its own

testFailedPublicKeepsArchive() {
    local force outDir output i stamp now
    for force in 0 1; do
        outDir="${ makeTempDir; }"
        now=${EPOCHSECONDS}
        for (( i = 0; force && i < 20; i++ )); do # the name has the time in it
            printf -v stamp '%(%Y-%m-%d_%H.%M.%S_%Z)T' $(( now + i ))
            echo old > "${outDir}/keep-${stamp}.valt"
            echo old > "${outDir}/keep-${stamp}.valt.pub"
        done
        output="${ (
            mv() {
                [[ $* == *".valt.pub "*".valt.pub" ]] && return 1
                command mv "$@"
            }
            newSecureArchive -C "${testInputDir}" file1.txt -f -i "${keyFile}" -R "${pubFile}" -n keep -o "${outDir}" ) 2>&1; }"
        assertNotEqual 0 $?
        assertContains "could not write" "${output}"
        if (( force )); then
            assertEqual 40 "${ ls -A "${outDir}" | wc -l | tr -d ' '; }"
            assertEqual old "${ cat "${outDir}"/* | sort -u; }"
        else
            assertEqual '' "${ ls -A "${outDir}"; }"
        fi
    done
}

testArchivePlacingIsNotInterrupted() {
    local outDir; outDir="${ makeTempDir; }"
    (
        mv() { [[ $* == *".valt.pub "*".valt.pub" ]] && kill -TERM ${BASHPID}; command mv "$@"; }
        newSecureArchive -C "${testInputDir}" file1.txt -i "${keyFile}" -R "${pubFile}" -n both -o "${outDir}" > /dev/null
    ) || fail "was interrupted"
    assertEqual 2 "${ ls -A "${outDir}" | wc -l | tr -d ' '; }"
}

source rayvn.up 'rayvn/test' 'valt/archive' 'valt/decrypt'
main "$@"

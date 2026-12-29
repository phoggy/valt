#!/usr/bin/env bash
# shellcheck disable=SC2155

# Password/phrase breach testing.
# Use via: require 'valt/pwned'

# ◇ Check whether a password appears in the HaveIBeenPwned breach database via k-anonymity API.
#
# · ARGS
#
#   passRef        (stringRef)  Name of var containing the password to check.
#   apiErrorRef    (intRef)     Name of var to receive the curl exit code (default: 0); 8, curl's code for a weird reply,
#                               if the reply is not a list of hashes and counts.
#   breachCountRef (intRef)     Name of var to receive the breach count (default: 0).
#
# · RETURNS
#
#   0  Password not found in breach database.
#   1  API request failed; apiErrorRef contains the curl exit code.
#   2  Password found; breachCountRef contains the number of times it appeared.

hasNotBeenPwned() {
    local -n passwordRef_=$1
    local -n apiErrorRef_=$2; apiErrorRef_=0
    local -n breachCountRef_=$3; breachCountRef_=0
    local +x hash_; captureSecret hash_ _pwnedHash "${passwordRef_}"
    local prefix_=${hash_:0:5}
    local +x suffix_=${hash_:5}
    local results_; results_=${ curl -m 10 -s --fail -H 'Add-Padding: true' "${_pwnedPasswordsApiUrl}/range/${prefix_}"; }
    local apiResult_=$?
    (( apiResult_ )) || _isPwnedReply "${results_}" || apiResult_=8
    apiErrorRef_=${apiResult_}
    if (( apiResult_ )); then
        return 1  # Unable to check
    fi

    # Each line is SUFFIX:COUNT. Matched here, since other users can see the arguments of a program such as grep

    local rest_ count_=''
    while IFS=: read -r rest_ count_; do
        [[ ${rest_} == "${suffix_}" ]] && break
        count_=''
    done < <(printf '%s\n' "${results_}")
    if [[ -n ${count_} ]]; then
        count_=$(( 10#${count_%$'\r'} )) # only digits, see _isPwnedReply
        if (( count_ > 0 )); then
            breachCountRef_=${count_}
            return 2  # has been pwned
        fi
    fi
    return 0 # has not been pwned
}

PRIVATE_CODE="--+-+-----+-++(-++(---++++(---+( ⚠️ BEGIN 'valt/pwned' PRIVATE ⚠️ )+---)++++---)++-)++-+------+-+--"

# Map a curl exit code (as returned via hasNotBeenPwned's apiErrorVar) to a short,
# user-friendly description, so callers don't have to show a bare number. Falls back to a
# generic "curl error N" for codes not covered here — see 'man curl' EXIT CODES for the full
# list; this covers the ones actually plausible for a simple HTTPS GET like the pwned check.
_curlErrorMessage() {
    local code="$1"
    local -A messages=(
        [1]='unsupported protocol'
        [3]='malformed URL'
        [5]='could not resolve proxy'
        [6]='could not resolve host'
        [7]='could not connect to host'
        [8]='unexpected reply from the server'
        [18]='transfer ended prematurely'
        [22]='server returned an HTTP error'
        [26]='local read error'
        [28]='request timed out'
        [35]='SSL connection failed'
        [47]='too many redirects'
        [52]='server returned an empty response'
        [55]='failed sending data'
        [56]='failed receiving data'
        [60]='SSL certificate could not be verified'
        [67]='login denied'
        [77]='problem reading SSL CA certificate'
        [78]='remote resource not found'
        [91]='SSL client certificate error'
    )
    echo "${messages[${code}]:-curl error ${code}}"
}

_init_valt_pwned() {
    # rayvnTest_PwnedApiUrl lets tests use a local (e.g. file://) copy of the range API.
    declare -grx _pwnedPasswordsApiUrl="${rayvnTest_PwnedApiUrl:-https://api.pwnedpasswords.com}"
}

# Succeeds if a reply is what the range API sends: one or more lines, each the rest of a hash and a count. Anything else,
# e.g. a proxy's error page, says nothing about the password. Args: reply

_isPwnedReply() {
    printf '%s' "$1" | gawk '!/^[0-9A-F]{35}:[0-9]{1,15}\r?$/ { bad = 1; exit } END { exit (bad || NR == 0) }'
}

# Outputs a password's SHA-1 hash in uppercase hex. Args: password

_pwnedHash() {
    printf '%s' "$1" | sha1sum | cut -d' ' -f1 | tr '[:lower:]' '[:upper:]'
}


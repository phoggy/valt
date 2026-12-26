#!/usr/bin/env bash

# The recovery package's qrtool (see flake.nix), for decoding a paper key's QR code. qrtool itself says nothing, and
# succeeds, when it finds no code in an image, leaving an empty key file; this fails instead, and says what to try next.
# It is run by whoever recovers, without valt or rayvn, so it uses neither.

qrtool='@qrtool@' # set when the package is built

[[ $1 == decode ]] || exec "${qrtool}" "$@"

decoded="$(mktemp)" || exit 1
trap 'rm -f "${decoded}"' EXIT
"${qrtool}" "$@" > "${decoded}"
status=$?
if (( status == 0 )) && [[ -s ${decoded} ]]; then
    cat "${decoded}"
    exit
fi
{
    echo
    if (( status )); then
        echo "The image could not be read. If it is not a PNG or JPEG file (an iPhone's photos are often HEIC),"
        echo "convert it to one: open it, then save, export or take a screenshot of it as PNG or JPEG."
    else
        echo "No QR code could be read in the image."
    fi
    echo
    echo "The key file was not made: if there is one, it is empty. Try another photo: closer, so that the code fills"
    echo "it, straight above the page, flat, sharp and evenly lit. Or use a scanner, at 300 dpi or more. If none"
    echo "works, use the text on the page after the QR code instead, as the paper key explains."
} >&2
(( status )) || status=1
exit "${status}"

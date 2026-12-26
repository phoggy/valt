#!/usr/bin/env bash

# Generated bash completion for the valt CLI — DO NOT EDIT.
# Regenerate via 'rayvn args bin/valt'.

# Scan PATH for rayvn project roots (dev layout: <root>/bin/, Nix layout:
# <prefix>/bin/ with rayvn.pkg under share/) and output their project names, one per line.
__rayvnCompletionProjects() {
    local dir pkg IFS=:
    for dir in $PATH; do
        [[ -d "${dir}" ]] || continue
        for pkg in "${dir}/../rayvn.pkg" "${dir}/../share/"*/rayvn.pkg; do
            [[ -f "${pkg}" ]] && gawk -F"'" '/^projectName=/{print $2; exit}' "${pkg}" 2> /dev/null
        done
    done | sort -u
}

__valtComplete() {
    local cur prev words cword
    if declare -F _init_completion > /dev/null 2>&1; then
        _init_completion || return
    else
        cur="${COMP_WORDS[COMP_CWORD]}"
        prev="${COMP_WORDS[COMP_CWORD-1]}"
        words=("${COMP_WORDS[@]}")
        cword="${COMP_CWORD}"
    fi

    if (( cword == 1 )); then
        COMPREPLY=($(compgen -W "backup config decrypt default-key encrypt guide key-info keys paper pass-check passphrase password public-key restore setup sources verify archive -v --version -h --help" -- "${cur}"))
        return
    fi

    case "${words[1]}" in
        archive)
            if (( cword == 2 )); then
                COMPREPLY=($(compgen -W "create extract verify" -- "${cur}"))
                return
            fi
            ;;
    esac

    case "${words[1]} ${words[2]:-}" in
        "archive create")
            [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--force --help --identity --name --no-mac-metadata --no-self --output-dir --recipient --recipient-file --user-text --zone -f -h -i -n -o -r -R -u -z" -- "${cur}")); return; }
            case "${prev}" in
                --identity|-i) COMPREPLY=($(compgen -f -- "${cur}")); return ;;
                --output-dir|-o) COMPREPLY=($(compgen -d -- "${cur}")); return ;;
                --recipient-file|-R) COMPREPLY=($(compgen -f -- "${cur}")); return ;;
            esac
            local relIdx_=$(( cword - 3 ))
            ;;
        "archive extract")
            [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--extract --force --from --help --identity --output-dir -f -h -i -o" -- "${cur}")); return; }
            case "${prev}" in
                --from) COMPREPLY=($(compgen -f -- "${cur}")); return ;;
                --identity|-i) COMPREPLY=($(compgen -f -- "${cur}")); return ;;
                --output-dir|-o) COMPREPLY=($(compgen -d -- "${cur}")); return ;;
            esac
            local relIdx_=$(( cword - 3 ))
            (( relIdx_ == 0 )) && { COMPREPLY=($(compgen -f -- "${cur}")); return; }
            ;;
        "archive verify")
            [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--from --help --identity -h -i" -- "${cur}")); return; }
            case "${prev}" in
                --from) COMPREPLY=($(compgen -f -- "${cur}")); return ;;
                --identity|-i) COMPREPLY=($(compgen -f -- "${cur}")); return ;;
            esac
            local relIdx_=$(( cword - 3 ))
            (( relIdx_ == 0 )) && { COMPREPLY=($(compgen -f -- "${cur}")); return; }
            ;;
        *)
            case "${words[1]}" in
                backup)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--force --help --identity --name --no-self --output-dir --recipient --recipient-file --yes --zone -f -h -i -n -o -r -R -y -z" -- "${cur}")); return; }
                    case "${prev}" in
                        --identity|-i) COMPREPLY=($(compgen -f -- "${cur}")); return ;;
                        --output-dir|-o) COMPREPLY=($(compgen -d -- "${cur}")); return ;;
                        --recipient-file|-R) COMPREPLY=($(compgen -f -- "${cur}")); return ;;
                    esac
                    local relIdx_=$(( cword - 2 ))
                    ;;
                config)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--edit --help --path --unset -h" -- "${cur}")); return; }
                    local relIdx_=$(( cword - 2 ))
                    ;;
                decrypt)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--extract --force --from --help --identity --output -f -h -i -o" -- "${cur}")); return; }
                    case "${prev}" in
                        --from) COMPREPLY=($(compgen -f -- "${cur}")); return ;;
                        --identity|-i) COMPREPLY=($(compgen -f -- "${cur}")); return ;;
                    esac
                    local relIdx_=$(( cword - 2 ))
                    (( relIdx_ == 0 )) && { COMPREPLY=($(compgen -f -- "${cur}")); return; }
                    ;;
                default-key)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--clear --help -h" -- "${cur}")); return; }
                    local relIdx_=$(( cword - 2 ))
                    (( relIdx_ == 0 )) && { COMPREPLY=($(compgen -f -- "${cur}")); return; }
                    ;;
                encrypt)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--armor --delete --force --help --identity --no-self --no-sign --output --recipient --recipient-file --verify -a -f -h -i -o -r -R" -- "${cur}")); return; }
                    case "${prev}" in
                        --identity|-i) COMPREPLY=($(compgen -f -- "${cur}")); return ;;
                        --recipient-file|-R) COMPREPLY=($(compgen -f -- "${cur}")); return ;;
                    esac
                    local relIdx_=$(( cword - 2 ))
                    ;;
                guide)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--help -h" -- "${cur}")); return; }
                    ;;
                key-info)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--downloads --edit --help --key-info --name --own --timeout -d -e -h -k -n -t" -- "${cur}")); return; }
                    case "${prev}" in
                        --downloads|-d) COMPREPLY=($(compgen -d -- "${cur}")); return ;;
                    esac
                    local relIdx_=$(( cword - 2 ))
                    (( relIdx_ == 0 )) && { COMPREPLY=($(compgen -f -- "${cur}")); return; }
                    ;;
                keys)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--allow-weak-passphrase --default --force --help --key-info --name --no-advice --no-default --no-pdf --no-verify --output-dir --quick --style --template --update-signing -c -d -f -h -k -n -o -q -t" -- "${cur}")); return; }
                    case "${prev}" in
                        --key-info|-k) COMPREPLY=($(compgen -f -- "${cur}")); return ;;
                        --output-dir|-o) COMPREPLY=($(compgen -d -- "${cur}")); return ;;
                        --style|-c) COMPREPLY=($(compgen -f -- "${cur}")); return ;;
                        --template|-t) COMPREPLY=($(compgen -f -- "${cur}")); return ;;
                    esac
                    ;;
                paper)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--help --key-info --name --style --template -c -h -k -n -t" -- "${cur}")); return; }
                    case "${prev}" in
                        --key-info|-k) COMPREPLY=($(compgen -f -- "${cur}")); return ;;
                        --style|-c) COMPREPLY=($(compgen -f -- "${cur}")); return ;;
                        --template|-t) COMPREPLY=($(compgen -f -- "${cur}")); return ;;
                    esac
                    local relIdx_=$(( cword - 2 ))
                    (( relIdx_ == 0 )) && { COMPREPLY=($(compgen -f -- "${cur}")); return; }
                    ;;
                pass-check)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--breach-only --help --threat-level --use-case -b -h -t -u" -- "${cur}")); return; }
                    case "${prev}" in
                        --threat-level|-t) COMPREPLY=($(compgen -W "casual motivated professional nation-state" -- "${cur}")); return ;;
                        --use-case|-u) COMPREPLY=($(compgen -W "account file" -- "${cur}")); return ;;
                    esac
                    ;;
                passphrase)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--count --help --separator --words -h -n -s -w" -- "${cur}")); return; }
                    ;;
                password)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--count --help --max --min -h -n" -- "${cur}")); return; }
                    ;;
                public-key)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--force --help --output -f -h -o" -- "${cur}")); return; }
                    local relIdx_=$(( cword - 2 ))
                    (( relIdx_ == 0 )) && { COMPREPLY=($(compgen -f -- "${cur}")); return; }
                    ;;
                restore)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--from --help --identity --output-dir -h -i -o" -- "${cur}")); return; }
                    case "${prev}" in
                        --from) COMPREPLY=($(compgen -f -- "${cur}")); return ;;
                        --identity|-i) COMPREPLY=($(compgen -f -- "${cur}")); return ;;
                        --output-dir|-o) COMPREPLY=($(compgen -d -- "${cur}")); return ;;
                    esac
                    local relIdx_=$(( cword - 2 ))
                    (( relIdx_ == 0 )) && { COMPREPLY=($(compgen -f -- "${cur}")); return; }
                    ;;
                setup)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--help -h" -- "${cur}")); return; }
                    ;;
                sources)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--help -h" -- "${cur}")); return; }
                    local relIdx_=$(( cword - 2 ))
                    (( relIdx_ >= 0 )) && { COMPREPLY=($(compgen -W "$(__rayvnCompletionProjects)" -- "${cur}")); return; }
                    ;;
                verify)
                    [[ "${cur}" == -* ]] && { COMPREPLY=($(compgen -W "--from --help --identity -h -i" -- "${cur}")); return; }
                    case "${prev}" in
                        --from) COMPREPLY=($(compgen -f -- "${cur}")); return ;;
                        --identity|-i) COMPREPLY=($(compgen -f -- "${cur}")); return ;;
                    esac
                    local relIdx_=$(( cword - 2 ))
                    ;;
            esac
            ;;
    esac
}

complete -F __valtComplete valt

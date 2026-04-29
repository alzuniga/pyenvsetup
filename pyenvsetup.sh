#!/bin/bash
: '
   File:           pyenvsetup
   Author:         Al Zuniga
   Purpose:        Setup a Python programming environment
   Usage:          Checks user system for required Python software and
                   modules, and installs any missing Python software and/or
                   modules.
   Requirements:   Requires sudo privileges (not root)
   Date:           2023-08-23
   Copyright:      Copyright 2023 Al Zuniga
   License:        MIT
   License Summary:
                   Permission is hereby granted, free of charge, to any
                   person obtaining a copy of this software and associated
                   documentation files (the "Software"), to deal in the
                   Software without restriction, including without limitation
                   the rights to use, copy, modify, merge, publish, distribute,
                   sublicense, and/or sell copies of the Software,
                   and to permit persons to whom the Software is furnished to
                   do so, subject to the following conditions:

                   The above copyright notice and this permission notice shall
                   be included in all copies or substantial portions of
                   the Software.

                   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY
                   KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE
                   WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR
                   PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS
                   OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR
                   OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR
                   OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE
                   SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
'

set -euo pipefail
set -o pipefail

declare -r SCRIPT_NAME="PYENVSETUP"
declare -r SCRIPT_VERSION="0.06 Secure"
declare -r LOG_DIR="${HOME}/.pyenvsetup"
declare -r LOG_FILE="${LOG_DIR}/setup.log"

# Approved packages (whitelist for security)
declare -a APPROVED_PACKAGES=("python3" "python3-pip" "python3-virtualenv")

cleanup_on_error() {
    local line_num=$1
    log_error "Script failed at line $line_num"
    log_error "Command: $BASH_COMMAND"
    echo ""
    echo "[!] Setup failed. Review logs at: $LOG_FILE"
    exit 1
}

trap 'cleanup_on_error ${LINENO}' ERR

init_logging() {
    mkdir -p "$LOG_DIR" || {
        echo "[ERROR] Failed to create log directory: $LOG_DIR"
        exit 1
    }

    {
        echo ""
        echo "=========================================="
        echo "PYENVSETUP - Session Started: $(date '+%Y-%m-%d %H:%M:%S')"
        echo "=========================================="
    } >> "$LOG_FILE"
}

log_info() {
    local timestamp
    timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo "[${timestamp}] [INFO] $*" | tee -a "$LOG_FILE"
}

log_error() {
    local timestamp
    timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo "[${timestamp}] [ERROR] $*" | tee -a "$LOG_FILE" >&2
}

validate_input_yes_no() {
    local prompt="$1"
    local response
    local timeout=30

    while true; do
        echo ""
        if ! read -r -t "$timeout" -p "$prompt" response; then
            log_error "Input timeout - no response provided"
            return 1
        fi

        response="${response,,}"

        case "$response" in
            y|yes)
                return 0
                ;;
            n|no)
                return 1
                ;;
            *)
                echo "[!] Invalid response. Please enter 'yes' or 'no'"
                ;;
        esac
    done
}

validate_package_names() {
    local package
    for package in "$@"; do
        local found=0
        for approved in "${APPROVED_PACKAGES[@]}"; do
            if [[ "$package" == "$approved" ]]; then
                found=1
                break
            fi
        done

        if (( !found )); then
            log_error "Unapproved package: $package"
            return 1
        fi
    done
    return 0
}

main(){
    clear
    echo -e "$SCRIPT_NAME version: $SCRIPT_VERSION"
    echo -e "-------------------------------\n"

    init_logging
    log_info "Starting Python environment setup"

    check_user_privilege
    upd_upgrd_all_pkgs
    is_python_installed
    install_virtualenv

    echo -e "\n##### INSTALLATION COMPLETE #####\n"
    echo -e "[+] Your Python environment is now setup.\n"

    display_versions

    log_info "Setup completed successfully"
    echo -e "[+] Setup log saved to: $LOG_FILE\n"
}

check_user_privilege(){
    echo -e "\n##### USER PRIVILEGE CHECK #####\n"

    log_info "Checking user privilege level"

    if [[ "$EUID" -eq 0 ]]; then
        log_error "Script running as root/sudo"
        echo "[-] INCORRECT USER LEVEL: Running with root/sudo."
        echo "[!] Do not run ${SCRIPT_NAME} as root/sudo."
        echo -e "    ${SCRIPT_NAME} will ask for sudo privileges as needed.\n"
        echo -e "Exiting...\n"
        exit 1
    else
        echo -e "[+] CORRECT USER LEVEL: Running as a normal user.\n"
        log_info "User privilege check passed"
        sudo -k || true
    fi
}

upd_upgrd_all_pkgs(){
    echo -e "\n##### PACKAGE MANAGER UPDATE #####\n"

    log_info "Updating package manager"
    echo -e "[+] Updating the package manager...\n"

    if sudo apt update >> "$LOG_FILE" 2>&1; then
        log_info "Package manager update succeeded"
    else
        log_error "Package manager update failed"
        return 1
    fi

    echo -e "\n##### PACKAGE MANAGER UPGRADE #####\n"

    log_info "Checking for upgradeable packages"
    local upgradeable_packages
    upgradeable_packages=$(sudo apt list -u -q 2>/dev/null | grep "/" | cut -d "/" -f1) || true

    if [[ -n "$upgradeable_packages" ]]; then
        echo -e "[+] Upgradeable Packages:\n"
        echo -e "$upgradeable_packages\n"
        log_info "Found upgradeable packages: $(echo $upgradeable_packages | tr '\n' ' ')"

        if validate_input_yes_no "[?] Continue with upgrade (yes/no)?: "; then
            echo "[+] Updating packages. This may take a few minutes..."
            log_info "User approved package upgrade"

            if sudo apt upgrade -y >> "$LOG_FILE" 2>&1; then
                echo -e "[+] Packages updated.\n"
                log_info "Package upgrade completed successfully"
            else
                log_error "Package upgrade failed"
                return 1
            fi
        else
            echo -e "[!] Skipping package upgrades.\n"
            log_info "User declined package upgrades"
        fi
    else
        echo -e "[+] No packages to upgrade.\n"
        log_info "No upgradeable packages found"
    fi

    return 0
}

is_python_installed(){
    echo -e "\n##### PYTHON INSTALLATION CHECK #####\n"

    log_info "Checking for Python and pip installation"

    local packages=()

    if [[ "$(command -v python3)" ]]; then
        echo "[+] INSTALLED: $(command -v python3)"
        log_info "Python3 already installed"
    else
        packages+=("python3")
    fi

    if [[ "$(command -v pip)" ]] || [[ "$(command -v pip3)" ]]; then
        echo "[+] INSTALLED: $(command -v pip || command -v pip3)"
        log_info "Pip already installed"
    else
        packages+=("python3-pip")
    fi

    if (( ${#packages[@]} )); then
        echo -e "[-] NOT FOUND: ${packages[*]}"
        log_info "Missing packages: ${packages[*]}"

        if validate_input_yes_no "[?] Install ${packages[*]} (yes/no)?: "; then
            echo -e "\n[+] Installing ${packages[*]}. This may take a few minutes..."
            log_info "Installing packages: ${packages[*]}"

            if validate_package_names "${packages[@]}"; then
                if sudo apt install -y "${packages[@]}" >> "$LOG_FILE" 2>&1; then
                    log_info "Package installation completed successfully"
                    sudo -K || true
                else
                    log_error "Package installation failed"
                    return 1
                fi
            else
                log_error "Package validation failed"
                return 1
            fi
        else
            log_error "User declined to install required packages"
            echo -e "\n[!] Skipping installation."
            echo -e "[-] MISSING: ${packages[*]} required, but not installed.\n"
            echo -e "Exiting...\n"
            exit 1
        fi
    fi

    return 0
}

install_virtualenv(){
    echo -e "\n##### INSTALLING VIRTUALENV #####\n"

    log_info "Virtualenv installation check"

    if validate_input_yes_no "[?] Install virtualenv (yes/no)?: "; then
        echo -e "\n[+] Installing virtualenv. This may take a few minutes..."
        log_info "Installing python3-virtualenv package"

        if sudo apt install -y python3-virtualenv >> "$LOG_FILE" 2>&1; then
            log_info "Virtualenv installation completed successfully"
        else
            log_error "Virtualenv installation failed"
            return 1
        fi
    else
        log_error "User declined virtualenv installation"
        echo -e "\n[!] Skipping virtualenv installation."
        echo -e "[-] RECOMMENDED: virtualenv recommended, but not installed.\n"
        echo -e "Exiting...\n"
        exit 1
    fi
}

display_versions(){
    if command -v python3 &> /dev/null; then
        python3 --version 2>&1
    fi

    if command -v pip3 &> /dev/null; then
        python3 -m pip --version 2>&1 | head -1
    fi

    if command -v virtualenv &> /dev/null; then
        virtualenv --version 2>&1
    fi
}

main

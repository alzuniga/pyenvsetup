#!/bin/bash
set -euo pipefail

: '
   File:           environment_setup
   Author:         Al Zuniga
   Purpose:        Setup a Python programming environment
   Usage:          Checks user system for required Python software and
                   modules, and installs any missing Python software and/or
                   modules.
   Requirements:   Requires root/sudo privileges
   Date:           2023-08-23
   Copyright:      Copyright 2023 Al Zuniga
   License:        MIT
   License Summary:
                   Permission is hereby granted, free of charge, to any
                   person obtaining a copy of this software and associated
                   documentation files (the “Software”), to deal in the
                   Software without restriction, including without limitation
                   the rights to use, copy, modify, merge, publish, distribute,
                   sublicense, and/or sell copies of the Software,
                   and to permit persons to whom the Software is furnished to
                   do so, subject to the following conditions:

                   The above copyright notice and this permission notice shall
                   be included in all copies or substantial portions of
                   the Software.

                   THE SOFTWARE IS PROVIDED “AS IS”, WITHOUT WARRANTY OF ANY
                   KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE
                   WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR
                   PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS
                   OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR
                   OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR
                   OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE
                   SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
'

# Constant Declarations
declare -r SCRIPT_NAME="PYENVSETUP"
declare -r SCRIPT_VERSION="0.06 Alpha"

# Track temporary EXTERNALLY-MANAGED rename for reliable restore on exit.
declare -i RENAMED_EXTERNALLY_MANAGED=0
EXTERNALLY_MANAGED_PATH=""
DISABLED_EXTERNALLY_MANAGED_PATH=""

cleanup() {
    if [[ "$RENAMED_EXTERNALLY_MANAGED" -eq 1 ]] && [[ -n "$DISABLED_EXTERNALLY_MANAGED_PATH" ]] && [[ -n "$EXTERNALLY_MANAGED_PATH" ]] && [[ -f "$DISABLED_EXTERNALLY_MANAGED_PATH" ]]; then
        echo "[+] Restoring EXTERNALLY-MANAGED"
        sudo mv "$DISABLED_EXTERNALLY_MANAGED_PATH" "$EXTERNALLY_MANAGED_PATH"
    fi
}

trap cleanup EXIT

ask_yes_no() {
    local prompt="$1"
    local input

    while true; do
        read -r -p "$prompt" input
        input="${input,,}"

        case "$input" in
            ""|y|yes)
                return 0
                ;;
            n|no)
                return 1
                ;;
            *)
                echo "[!] Please answer y or n."
                ;;
        esac
    done
}

require_apt() {
    if ! command -v apt >/dev/null 2>&1; then
        echo "[!] This script currently supports Debian/Ubuntu systems with apt."
        exit 1
    fi
}

: '
MAIN: Script entry point

PARAMETERS: none

RETURNS: none
'

function main() {
    clear
    echo -e "$SCRIPT_NAME version: $SCRIPT_VERSION"
    echo -e "-------------------------------\n"

    # Verify runtime prerequisites and user privilege level.
    require_apt
    check_user_privilege

    # Run apt update and apt upgrade
    upd_upgrd_all_pkgs

    # Check if Python3 and Pip are installed
    is_python_installed

    # Install virtualenv
    install_virtualenv

    echo -e "\n##### INSTALLATION COMPLETE #####\n"
    echo -e "[+] Your Python environment is now setup.\n"
    python3 --version
    python3 -m pip --version
    python3 -m virtualenv --version
    echo -e "\n"
}

: '
CHECK_USER_PRIVILEGE: Verify super user privileges

PARAMETERS: none

RETURNS: none
'

function check_user_privilege() {
    echo -e "\n##### USER PRIVILEGE CHECK #####\n"

    if [[ "$EUID" -eq 0 ]]; then
        echo "[-] INCORRECT USER LEVEL: Running with root/sudo."
        echo "[!] Do not run ${SCRIPT_NAME} as root/sudo."
        echo -e "    ${SCRIPT_NAME} will ask for sudo privileges as needed.\n"
        echo -e "Exiting...\n"
        exit 1
    else
        echo -e "[+] CORRECT USER LEVEL: Running as a normal user.\n"
        sudo -k
    fi
}

: '
INSTALL_VIRTUALENV: Installs virtualenv for creating virtual environments.

PARAMETERS: none

RETURNS: none
'

function install_virtualenv() {
    echo -e "\n##### INSTALLING VIRTUALENV #####\n"

    if ask_yes_no "Install virtualenv (Y/n)?: "; then
        local python_version
        local file_path

        python_version="$(python3 -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")')"
        file_path="/usr/lib/python${python_version}"

        EXTERNALLY_MANAGED_PATH="$file_path/EXTERNALLY-MANAGED"
        DISABLED_EXTERNALLY_MANAGED_PATH="$file_path/DISABLED_EXTERNALLY-MANAGED"

        # For systems with EXTERNALLY-MANAGED enabled
        if [[ -f "$EXTERNALLY_MANAGED_PATH" ]]; then
            echo -e "[+] Disabling EXTERNALLY-MANAGED\n"
            sudo mv "$EXTERNALLY_MANAGED_PATH" "$DISABLED_EXTERNALLY_MANAGED_PATH"
            RENAMED_EXTERNALLY_MANAGED=1
        fi

        echo -e "\n[+] Installing virtualenv. This may take a few minutes..."
        sudo -u "$USER" python3 -m pip install --user virtualenv

        # Re-enable EXTERNALLY-MANAGED
        if [[ "$RENAMED_EXTERNALLY_MANAGED" -eq 1 ]] && [[ -f "$DISABLED_EXTERNALLY_MANAGED_PATH" ]]; then
            echo -e "[+] Enabling EXTERNALLY-MANAGED\n"
            sudo mv "$DISABLED_EXTERNALLY_MANAGED_PATH" "$EXTERNALLY_MANAGED_PATH"
            RENAMED_EXTERNALLY_MANAGED=0
        fi
    else
        echo -e "\n[!] Skipping virtualenv installation."
        echo -e "[-] RECOMMENDED: virtualenv recommended, but not installed.\n"
        echo -e "Exiting...\n"
        exit 1
    fi
}

: '
IS_PYTHON_INSTALLED: Check if Python3 is installed on system.

PARAMETERS: none

RETURNS: none
'

function is_python_installed() {
    echo -e "\n##### PYTHON INSTALLATION CHECK #####\n"
    local -a packages=()

    # Check for Python3 installation
    if command -v python3 >/dev/null 2>&1; then
        echo "[+] INSTALLED: $(command -v python3)"
    else
        packages+=("python3")
    fi

    # Check for Pip installation
    if command -v pip3 >/dev/null 2>&1; then
        echo "[+] INSTALLED: $(command -v pip3)"
    else
        packages+=("python3-pip")
    fi

    # Install missing packages/dependencies
    if (( ${#packages[@]} )); then
        echo -e "[-] NOT FOUND: ${packages[*]}"

        if ask_yes_no "Install ${packages[*]} (Y/n)?: "; then
            echo -e "\n[+] Installing ${packages[*]}. This may take a few minutes..."
            sudo apt -y install "${packages[@]}"
            sudo -K
        else
            echo -e "\n[!] Skipping ${packages[*]} installation."
            echo -e "[-] MISSING: ${packages[*]} required, but not installed.\n"
            echo -e "Exiting...\n"
            exit 1
        fi
    fi

    return 0
}

: '
UPD__UPGRD_ALL_PKGS: Gets a list of upgradeable packages and upgrades them.

PARAMETERS: none

RETURNS: none
'

function upd_upgrd_all_pkgs() {
    # Update package manager
    echo -e "\n##### PACKAGE MANAGER UPDATE #####\n"
    echo -e "[+] Updating the package manager...\n"
    sudo apt update

    # List packages to be upgraded
    echo -e "\n##### PACKAGE MANAGER UPGRADE #####\n"
    local upgradeable_packages
    upgradeable_packages="$(apt list --upgradable 2>/dev/null | awk -F'/' 'NR>1 {print $1}')"

    if [[ -n "$upgradeable_packages" ]]; then
        echo -e "[+] Upgradeable Packages:\n"
        echo -e "$upgradeable_packages\n"

        # Prompt user whether or not to continue with upgrade
        if ask_yes_no "Continue with upgrade (Y/n)?: "; then
            echo "[+] Updating packages. This may take a few minutes..."
            sudo apt -y upgrade
            echo -e "[+] Packages updated.\n"
        else
            echo -e "[!] Skipping package upgrades.\n"
        fi
    else
        echo -e "[+] No packages to upgrade.\n"
    fi

    return 0
}

# Start script
main

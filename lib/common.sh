#!/usr/bin/env bash

# Shared functions for Arsenal VM Builder

# Colours
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
RESET='\033[0m'

# Logging
log() {
    local level="$1"
    shift
    local message="$*"
    local timestamp
    timestamp="$(date '+%Y-%m-%d %H:%M:%S')"

    mkdir -p "$LOG_DIR"
    printf '[%s] [%s] %s\n' "$timestamp" "$level" "$message" \
        >> "$LOG_DIR/builder.log"
}

info() {
    printf '%b[INFO]%b %s\n' "$CYAN" "$RESET" "$*"
}

success() {
    printf '%b[OK]%b %s\n' "$GREEN" "$RESET" "$*"
}

warning() {
    printf '%b[WARNING]%b %s\n' "$YELLOW" "$RESET" "$*"
}

error() {
    printf '%b[ERROR]%b %s\n' "$RED" "$RESET" "$*" >&2
}

pause() {
    printf '\nPress Enter to continue...'
    read -r _ || true
}

check_dependencies() {
    if ! command -v VBoxManage >/dev/null 2>&1; then
        error "VBoxManage was not found. Is VirtualBox installed?"
        return 1
    fi

    if ! command -v awk >/dev/null 2>&1; then
        error "Required command not found: awk"
        return 1
    fi

    return 0
}

check_vm_directory() {
    if [[ ! -d "$VM_BASE_DIR" ]]; then
        mkdir -p "$VM_BASE_DIR" || {
            error "Cannot create VM directory: $VM_BASE_DIR"
            return 1
        }
    fi
}

vm_exists() {
    local vm_name="$1"
    VBoxManage list vms |
        grep -Fq "\"$vm_name\" {"
}

get_vm_state() {
    local vm_name="$1"
    VBoxManage showvminfo "$vm_name" --machinereadable 2>/dev/null |
        awk -F= '/^VMState=/{gsub(/"/, "", $2); print $2; exit}'
}

list_vms() {
    VBoxManage list vms
}

confirm_action() {
    local prompt="$1"
    local answer

    while true; do
        if ! read -r -p "$prompt [y/N]: " answer; then
            printf '\n'
            return 1
        fi

        case "$answer" in
            [Yy]|[Yy][Ee][Ss])
                return 0
                ;;
            [Nn]|[Nn][Oo]|"")
                return 1
                ;;
            *)
                warning "Enter y or n."
                ;;
        esac
    done
}

read_number() {
    local prompt="$1"
    local minimum="$2"
    local maximum="$3"
    local default="${4:-}"
    local value

    REPLY=""

    if [[ -n "$default" ]] &&
       { [[ ! "$default" =~ ^[0-9]+$ ]] ||
         (( default < minimum || default > maximum )); }; then
        error "Invalid default value for numeric prompt."
        return 1
    fi

    while true; do
        if ! read -r -p "$prompt" value; then
            printf '\n'
            REPLY=""
            return 0
        fi

        if [[ -z "$value" && -n "$default" ]]; then
            value="$default"
        fi

        if [[ "$value" =~ ^[0-9]+$ ]] &&
           (( value >= minimum && value <= maximum )); then
            REPLY="$value"
            return 0
        fi

        warning "Enter a whole number between $minimum and $maximum."
    done
}

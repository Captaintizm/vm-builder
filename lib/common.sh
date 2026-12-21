#!/usr/bin/env bash

# Shared functions for VirtualBox VM Builder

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
    local required_command
    local -a required_commands=(
        VBoxManage
        awk
        grep
        sed
        stat
        file
        find
        sort
        df
        realpath
        tr
        date
        mkdir
        dirname
        cat
        clear
        tee
    )
    local -a missing_commands=()

    for required_command in "${required_commands[@]}"; do
        if ! command -v "$required_command" >/dev/null 2>&1; then
            missing_commands+=("$required_command")
        fi
    done

    if (( ${#missing_commands[@]} > 0 )); then
        error "Required commands are missing: ${missing_commands[*]}"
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

    return 0
}

vm_exists() {
    local vm_name="$1"
    local vm_list

    if ! vm_list="$(VBoxManage list vms 2>/dev/null)"; then
        error "Could not retrieve the registered virtual machines from VirtualBox."
        return 2
    fi

    if grep -Fq -- "\"$vm_name\" {" <<< "$vm_list"; then
        return 0
    fi

    return 1
}

get_vm_state() {
    local vm_name="$1"
    local vm_info
    local state

    # Do not treat a failed VirtualBox query as a valid VM state.
    if ! vm_info="$(VBoxManage showvminfo "$vm_name" --machinereadable 2>/dev/null)"; then
        return 1
    fi

    state="$(printf '%s\n' "$vm_info" |
        awk -F= '/^VMState=/{gsub(/"/, "", $2); print $2; exit}')"

    [[ -n "$state" ]] || return 1

    printf '%s\n' "$state"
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

decimal_in_range() {
    local number="$1"
    local minimum="$2"
    local maximum="$3"

    [[ "$number" =~ ^[0-9]+$ ]] || return 1

    while [[ ${#number} -gt 1 && "$number" == 0* ]]; do
        number="${number#0}"
    done

    if (( ${#number} < ${#minimum} )); then
        return 1
    fi

    if (( ${#number} > ${#maximum} )); then
        return 1
    fi

    if (( ${#number} == ${#minimum} )) &&
       [[ "$number" < "$minimum" ]]; then
        return 1
    fi

    if (( ${#number} == ${#maximum} )) &&
       [[ "$number" > "$maximum" ]]; then
        return 1
    fi

    return 0
}

read_number() {
    local prompt="$1"
    local minimum="$2"
    local maximum="$3"
    local default="${4:-}"
    local value

    REPLY=""

    if [[ ! "$minimum" =~ ^[0-9]+$ ||
          ! "$maximum" =~ ^[0-9]+$ ]]; then
        error "Invalid numeric range."
        return 1
    fi

    while [[ ${#minimum} -gt 1 && "$minimum" == 0* ]]; do
        minimum="${minimum#0}"
    done

    while [[ ${#maximum} -gt 1 && "$maximum" == 0* ]]; do
        maximum="${maximum#0}"
    done

    if ! decimal_in_range "$minimum" "$minimum" "$maximum" ||
       ! decimal_in_range "$maximum" "$minimum" "$maximum"; then
        error "Invalid numeric range."
        return 1
    fi

    if [[ -n "$default" ]]; then
        if [[ ! "$default" =~ ^[0-9]+$ ]]; then
            error "Invalid default value for numeric prompt."
            return 1
        fi

        while [[ ${#default} -gt 1 && "$default" == 0* ]]; do
            default="${default#0}"
        done

        if ! decimal_in_range "$default" "$minimum" "$maximum"; then
            error "Invalid default value for numeric prompt."
            return 1
        fi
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

        if decimal_in_range "$value" "$minimum" "$maximum"; then
            while [[ ${#value} -gt 1 && "$value" == 0* ]]; do
                value="${value#0}"
            done
            REPLY="$value"
            return 0
        fi

        warning "Enter a whole number between $minimum and $maximum."
    done
}

#!/usr/bin/env bash

# Virtual machine management

select_vm() {
    local vm_name
    local vm_output
    local i
    local -a vm_list=()

    # Clear any previous selection before prompting.
    SELECTED_VM=""

    # Retrieve the registered VM list safely.
    if ! vm_output="$(VBoxManage list vms)"; then
        error "Could not retrieve the registered virtual machines."
        return 1
    fi

    while IFS= read -r vm_name; do
        [[ -n "$vm_name" ]] && vm_list+=("$vm_name")
    done < <(printf '%s\n' "$vm_output" | sed -E 's/^"([^"]+)".*/\1/')

    if (( ${#vm_list[@]} == 0 )); then
        warning "No virtual machines are registered."
        return 0
    fi

    printf '\nRegistered virtual machines:\n\n'

    for i in "${!vm_list[@]}"; do
        printf '  %d. %s\n' "$((i + 1))" "${vm_list[$i]}"
    done

    printf '\n'

    read_number "Select VM (1-${#vm_list[@]}): " \
        1 "${#vm_list[@]}" || return 1

    # An empty REPLY means Ctrl+D was pressed.
    [[ -z "$REPLY" ]] && return 0

    SELECTED_VM="${vm_list[$((REPLY - 1))]}"
}

show_vm_inventory() {
    local vm_output
    local vm_info
    local vm_name
    local vm_state
    local vm_ram
    local vm_cpus
    local vm_os

    printf '\n%b========== VIRTUAL MACHINES ==========%b\n\n' \
        "$CYAN" "$RESET"

    if ! vm_output="$(VBoxManage list vms)"; then
        error "Could not retrieve the registered virtual machines."
        return 1
    fi

    if [[ -z "$vm_output" ]]; then
        warning "No virtual machines registered."
        return 0
    fi

    while IFS= read -r vm_name; do
        [[ -z "$vm_name" ]] && continue

        if ! vm_info="$(VBoxManage showvminfo "$vm_name" --machinereadable 2>/dev/null)"; then
            warning "Could not retrieve information for $vm_name."
            continue
        fi

        vm_state="$(printf '%s\n' "$vm_info" |
            awk -F= '/^VMState=/{gsub(/"/,"",$2); print $2; exit}')"
        vm_ram="$(printf '%s\n' "$vm_info" |
            awk -F= '/^memory=/{gsub(/"/,"",$2); print $2; exit}')"
        vm_cpus="$(printf '%s\n' "$vm_info" |
            awk -F= '/^cpus=/{gsub(/"/,"",$2); print $2; exit}')"
        vm_os="$(printf '%s\n' "$vm_info" |
            awk -F= '/^ostype=/{gsub(/"/,"",$2); print $2; exit}')"

        printf '%b%s%b\n' "$GREEN" "$vm_name" "$RESET"
        printf '  State:  %s\n' "${vm_state:-Unknown}"
        printf '  OS:     %s\n' "${vm_os:-Unknown}"
        printf '  RAM:    %s MB\n' "${vm_ram:-Unknown}"
        printf '  CPUs:   %s\n\n' "${vm_cpus:-Unknown}"
    done < <(printf '%s\n' "$vm_output" | sed -E 's/^"([^"]+)".*/\1/')
}

start_vm() {
    select_vm || return
    [[ -z "$SELECTED_VM" ]] && return 0

    local state
    if ! state="$(get_vm_state "$SELECTED_VM")"; then
        error "Could not determine the state of $SELECTED_VM. No action taken."
        return 1
    fi

    case "$state" in
        running)
            warning "$SELECTED_VM is already running."
            return 0
            ;;
        paused)
            warning "$SELECTED_VM is paused. Resume it instead of starting it."
            return 0
            ;;
        poweroff|saved|aborted)
            ;;
        *)
            error "Unsupported VM state '$state'. No action taken."
            return 1
            ;;
    esac

    if ! check_vm_start_memory "$SELECTED_VM"; then
        return 0
    fi

    info "Starting $SELECTED_VM..."

    if VBoxManage startvm "$SELECTED_VM" --type gui; then
        success "$SELECTED_VM start command completed."
        log INFO "Started VM: $SELECTED_VM"
    else
        error "Failed to start $SELECTED_VM."
        log ERROR "Failed to start VM: $SELECTED_VM"
        return 1
    fi
}

stop_vm() {
    select_vm || return
    [[ -z "$SELECTED_VM" ]] && return 0

    local state
    if ! state="$(get_vm_state "$SELECTED_VM")"; then
        error "Could not determine the state of $SELECTED_VM. No action taken."
        return 1
    fi

    if [[ "$state" != "running" ]]; then
        warning "$SELECTED_VM is not running."
        return
    fi

    if ! confirm_action "Request a graceful shutdown of $SELECTED_VM?"; then
        return
    fi

    info "Requesting guest operating system shutdown..."

    if VBoxManage controlvm "$SELECTED_VM" acpipowerbutton; then
        success "Shutdown signal sent to $SELECTED_VM."
        log INFO "Sent shutdown signal to VM: $SELECTED_VM"
    else
        error "Could not send shutdown signal."
        log ERROR "Shutdown request failed: $SELECTED_VM"
        return 1
    fi
}

restart_vm() {
    select_vm || return
    [[ -z "$SELECTED_VM" ]] && return 0

    local state
    if ! state="$(get_vm_state "$SELECTED_VM")"; then
        error "Could not determine the state of $SELECTED_VM. No action taken."
        return 1
    fi

    if [[ "$state" != "running" ]]; then
        warning "$SELECTED_VM is not running."
        return
    fi

    warning "This forcibly resets the VM without a graceful shutdown."
    warning "Unsaved guest data may be lost."

    if ! confirm_action "Force-reset $SELECTED_VM?"; then
        return
    fi

    if VBoxManage controlvm "$SELECTED_VM" reset; then
        success "$SELECTED_VM restart signal sent."
        log INFO "Reset VM: $SELECTED_VM"
    else
        error "Failed to restart $SELECTED_VM."
        log ERROR "Reset failed: $SELECTED_VM"
        return 1
    fi
}

manage_vms() {
    while true; do
        clear
        printf '%b========== VM MANAGEMENT ==========%b\n\n' \
            "$CYAN" "$RESET"

        printf '  1. List virtual machines\n'
        printf '  2. Start virtual machine\n'
        printf '  3. Graceful shutdown\n'
        printf '  4. Restart virtual machine\n'
        printf '  0. Return to main menu\n\n'

        if ! read -r -p "Select an option: " choice; then
            printf '\n'
            return 0
        fi

        case "$choice" in
            1) show_vm_inventory; pause ;;
            2) start_vm; pause ;;
            3) stop_vm; pause ;;
            4) restart_vm; pause ;;
            0) return ;;
            *) warning "Invalid selection."; pause ;;
        esac
    done
}

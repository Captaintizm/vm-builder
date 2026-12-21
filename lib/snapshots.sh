#!/usr/bin/env bash

# Snapshot management for VirtualBox VM Builder

list_snapshots() {
    select_vm || return
    [[ -z "$SELECTED_VM" ]] && return 0

    printf '\nSnapshots for %s:\n\n' "$SELECTED_VM"

    if ! VBoxManage snapshot "$SELECTED_VM" list --details; then
        error "Could not retrieve snapshots."
        return 0
    fi
}

create_snapshot() {
    select_vm || return
    [[ -z "$SELECTED_VM" ]] && return 0

    local snapshot_name description

    if ! read -r -p "Snapshot name: " snapshot_name; then
        printf '\n'
        info "Snapshot creation cancelled."
        return 0
    fi

    if [[ -z "$snapshot_name" ]]; then
        warning "Snapshot name cannot be empty."
        return 0
    fi

    if [[ "$snapshot_name" == *"/"* ]]; then
        warning "Snapshot names cannot contain '/'."
        return 0
    fi

    if ! read -r -p "Description (optional): " description; then
        printf '\n'
        info "Snapshot creation cancelled."
        return 0
    fi

    info "Creating snapshot for $SELECTED_VM..."

    if VBoxManage snapshot "$SELECTED_VM" take "$snapshot_name" \
        --description "$description"; then
        success "Snapshot created: $snapshot_name"
        log INFO "Created snapshot '$snapshot_name' for $SELECTED_VM"
    else
        error "Snapshot creation failed."
        log ERROR "Snapshot creation failed for $SELECTED_VM"
    fi
}

restore_snapshot() {
    select_vm || return
    [[ -z "$SELECTED_VM" ]] && return 0

    printf '\nAvailable snapshots:\n\n'

    if ! VBoxManage snapshot "$SELECTED_VM" list --details; then
        error "Could not retrieve snapshots."
        return 0
    fi

    local snapshot_name
    if ! read -r -p "Enter the exact snapshot name to restore: " snapshot_name; then
        printf '\n'
        info "Snapshot restoration cancelled."
        return 0
    fi

    if [[ -z "$snapshot_name" ]]; then
        warning "Snapshot name cannot be empty."
        return 0
    fi

    warning "Restoring a snapshot changes the VM to its saved state."
    warning "Changes made after that snapshot may be lost."

    if ! confirm_action "Restore snapshot '$snapshot_name' on $SELECTED_VM?"; then
        info "Restore cancelled."
        return
    fi

    if VBoxManage snapshot "$SELECTED_VM" restore "$snapshot_name"; then
        success "Snapshot restored."
        log INFO "Restored snapshot '$snapshot_name' on $SELECTED_VM"
    else
        error "Snapshot restoration failed. Check the snapshot name and VM state."
        log ERROR "Snapshot restore failed on $SELECTED_VM"
    fi
}

snapshot_manager() {
    while true; do
        clear
        printf '%b========== SNAPSHOT MANAGER ==========%b\n\n' \
            "$CYAN" "$RESET"

        printf '  1. List snapshots\n'
        printf '  2. Create snapshot\n'
        printf '  3. Restore snapshot\n'
        printf '  0. Return to main menu\n\n'

        if ! read -r -p "Select an option: " choice; then
            printf '\n'
            return 0
        fi

        case "$choice" in
            1) list_snapshots; pause ;;
            2) create_snapshot; pause ;;
            3) restore_snapshot; pause ;;
            0) return ;;
            *) warning "Invalid selection."; pause ;;
        esac
    done
}

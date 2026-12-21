#!/usr/bin/env bash

# ==========================================
#        VIRTUALBOX VM BUILDER
#        VirtualBox Management Tool
# ==========================================

set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

# Load configuration and modules
source "$SCRIPT_DIR/config/settings.conf"
source "$SCRIPT_DIR/lib/common.sh"
source "$SCRIPT_DIR/lib/resources.sh"
source "$SCRIPT_DIR/lib/vm_manage.sh"
source "$SCRIPT_DIR/lib/snapshots.sh"
source "$SCRIPT_DIR/lib/iso_manager.sh"
source "$SCRIPT_DIR/lib/vm_create.sh"

main_menu() {
    while true; do
        clear

        printf '%b' "$GREEN"
        cat <<'BANNER'
╔══════════════════════════════════════════╗
║                                          ║
║             VIRTUALBOX VM BUILDER          ║
║           VIRTUALBOX MANAGEMENT          ║
║                                          ║
╠══════════════════════════════════════════╣
║  1. Create virtual machine               ║
║  2. Manage virtual machines              ║
║  3. Snapshot manager                     ║
║  4. ISO manager                          ║
║  5. System resources                     ║
║  0. Exit                                 ║
╚══════════════════════════════════════════╝
BANNER
        printf '%b\n' "$RESET"

        if ! read -r -p "Select an option: " choice; then
            printf '\n'
            info "Exiting VirtualBox VM Builder."
            return 0
        fi

        case "$choice" in
            1)
                if ! create_vm; then
                    warning "VM creation did not complete. Returning to main menu."
                fi
                pause
                ;;
            2)
                manage_vms
                ;;
            3)
                snapshot_manager
                ;;
            4)
                iso_manager
                ;;
            5)
                show_resources
                pause
                ;;
            0)
                printf '\nExiting VirtualBox VM Builder.\n'
                exit 0
                ;;
            *)
                warning "Invalid selection."
                pause
                ;;
        esac
    done
}

main() {
    if ! check_dependencies; then
        exit 1
    fi

    if ! check_vm_directory; then
        exit 1
    fi

    log INFO "VirtualBox VM Builder started"
    main_menu
}

main "$@"

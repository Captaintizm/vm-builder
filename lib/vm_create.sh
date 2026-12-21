#!/usr/bin/env bash

# VM creation module for VirtualBox VM Builder

choose_os_type() {
    VM_OSTYPE=""
    printf '\nGuest operating system:\n\n'
    printf '  1. Ubuntu / Linux\n'
    printf '  2. Debian\n'
    printf '  3. Arch Linux\n'
    printf '  4. Windows 11\n'
    printf '  5. Windows 10\n'
    printf '  6. Other 64-bit OS\n\n'

    read_number "Select OS: " 1 6 || return 1
    [[ -z "$REPLY" ]] && return 0

    case "$REPLY" in
        1) VM_OSTYPE="Ubuntu_64" ;;
        2) VM_OSTYPE="Debian_64" ;;
        3) VM_OSTYPE="ArchLinux_64" ;;
        4) VM_OSTYPE="Windows11_64" ;;
        5) VM_OSTYPE="Windows10_64" ;;
        6) VM_OSTYPE="Other_64" ;;
    esac
}

choose_network() {
    VM_NETWORK=""
    VM_BRIDGE=""
    VM_HOSTONLY=""
    printf '\nNetwork configuration:\n\n'
    printf '  1. NAT (recommended)\n'
    printf '  2. Bridged adapter\n'
    printf '  3. Host-only adapter\n\n'

    read_number "Select network: " 1 3 || return 1
    [[ -z "$REPLY" ]] && return 0

    case "$REPLY" in
        1) VM_NETWORK="nat" ;;

        2)
            VM_NETWORK="bridged"

            # Only offer active physical adapters recognised by VirtualBox.
            local bridged_output
            local interface
            local bridge_found=false
            local -a available_bridges=()

            if ! bridged_output="$(VBoxManage list bridgedifs)"; then
                error "Could not retrieve VirtualBox bridged interfaces."
                return 1
            fi

            while IFS= read -r interface; do
                if [[ -e "/sys/class/net/$interface/device" ]]; then
                    available_bridges+=("$interface")
                fi
            done < <(
                printf '%s\n' "$bridged_output" |
                    awk -F': *' '
                        /^Name:/ { name=$2 }
                        /^Status:/ && $2 == "Up" { print name }
                    '
            )

            if (( ${#available_bridges[@]} == 0 )); then
                error "No active physical bridged adapters were found."
                return 1
            fi

            printf '\nAvailable physical bridged adapters:\n'
            printf '  %s\n' "${available_bridges[@]}"
            printf '\n'

            if ! read -r -p "Enter the interface name: " VM_BRIDGE; then
                printf '\n'
                return 0
            fi

            for interface in "${available_bridges[@]}"; do
                if [[ "$VM_BRIDGE" == "$interface" ]]; then
                    bridge_found=true
                    break
                fi
            done

            if [[ "$bridge_found" != true ]]; then
                error "Select an active physical adapter from the displayed list."
                return 1
            fi

            ;;

        3)
            VM_NETWORK="hostonly"

            if ! VBoxManage list hostonlyifs >/dev/null 2>&1; then
                error "Could not retrieve VirtualBox host-only interfaces."
                return 1
            fi

            if ! VBoxManage list hostonlyifs | grep -q '^Name:'; then
                error "No VirtualBox host-only interface exists."
                return 1
            fi

            printf '\nAvailable host-only interfaces:\n'
            VBoxManage list hostonlyifs

            if ! read -r -p "Enter the host-only interface name: " VM_HOSTONLY; then
                printf '\n'
                return 0
            fi

            if [[ -z "$VM_HOSTONLY" ]] ||
                ! VBoxManage list hostonlyifs |
                    awk -F': *' -v name="$VM_HOSTONLY" \
                        '$1 == "Name" && $2 == name {found=1} END {exit !found}'; then
                error "Host-only interface not found."
                return 1
            fi
            ;;
    esac

    return 0
}

# Return the registered VM's configuration file.
get_vm_config_file() {
    local vm_name="$1"

    VBoxManage showvminfo "$vm_name" --machinereadable 2>/dev/null |
        awk -F= '$1 == "CfgFile" {
            gsub(/"/, "", $2)
            print $2
            exit
        }'
}

# Only roll back a registered VM after verifying its exact configuration file.
rollback_vm_creation() {
    local vm_name="$1"
    local vm_dir="$2"
    local registered="$3"
    local base_dir
    local canonical_vm_dir
    local config_file
    local canonical_config_file
    local expected_config_file

    warning "Rolling back incomplete VM creation..."

    if [[ "$registered" != true ]]; then
        error "VM registration was not confirmed. Refusing rollback."
        return 1
    fi

    base_dir="$(realpath -m -- "$VM_BASE_DIR")" || return 1
    canonical_vm_dir="$(realpath -m -- "$vm_dir")" || return 1

    if [[ "$canonical_vm_dir" == "$base_dir" ||
          "$canonical_vm_dir" != "$base_dir/"* ]]; then
        error "Unsafe rollback path. Refusing to remove: $vm_dir"
        log ERROR "Unsafe rollback path for VM: $vm_name"
        return 1
    fi

    config_file="$(get_vm_config_file "$vm_name")"

    if [[ -z "$config_file" ]]; then
        error "Could not verify the registered VM configuration path."
        log ERROR "Could not verify rollback configuration for VM: $vm_name"
        return 1
    fi

    # Require the actual registered configuration file to exist.
    canonical_config_file="$(realpath -e -- "$config_file")" || {
        error "Registered VM configuration file does not exist. Refusing rollback."
        log ERROR "Missing rollback configuration for VM: $vm_name"
        return 1
    }

    expected_config_file="$canonical_vm_dir/$vm_name.vbox"

    if [[ ! -f "$canonical_config_file" ||
          "$canonical_config_file" != "$expected_config_file" ]]; then
        error "Registered VM configuration does not match the exact expected file."
        log ERROR "Rollback configuration mismatch for VM: $vm_name"
        return 1
    fi

    # Do not use --delete-all: preserve externally stored DVD ISO media.
    if ! VBoxManage unregistervm "$vm_name" --delete; then
        error "VirtualBox could not remove the incomplete VM."
        warning "Manual cleanup may be required: $canonical_vm_dir"
        log ERROR "Rollback failed for VM: $vm_name"
        return 1
    fi

    success "Incomplete VM creation rolled back."
    log WARNING "Rolled back incomplete VM creation: $vm_name"
    return 0
}

create_vm() {
    local vm_name
    local disk_size
    local ram_size
    local cpu_count
    local available_ram
    local available_disk_bytes
    local available_disk_gb
    local vm_dir
    local disk_path
    local firmware
    local iso_choice
    local safe_ram
    local disk_reserve_gb
    local disk_warning_gb
    local video_accel
    local registered=false
    local config_file
    local config_dir
    local expected_dir
    local required_command
    local vm_exists_status

    printf '\n%b========== CREATE VIRTUAL MACHINE ==========%b\n\n' \
        "$CYAN" "$RESET"

    # Check required tools before prompting.
    for required_command in VBoxManage awk df realpath grep tr; do
        if ! command -v "$required_command" >/dev/null 2>&1; then
            error "Required command is unavailable: $required_command"
            return 1
        fi
    done

    if ! read -r -p "Virtual machine name: " vm_name; then
        printf '\n'
        info "VM creation cancelled."
        return 0
    fi

    if [[ ! "$vm_name" =~ ^[a-zA-Z0-9][a-zA-Z0-9._\ -]*$ ]]; then
        error "Invalid VM name. Use letters, numbers, spaces, dots, underscores or hyphens."
        return 1
    fi

    if vm_exists "$vm_name"; then
        error "A VM named '$vm_name' is already registered."
        return 1
    else
        vm_exists_status=$?
        if (( vm_exists_status == 2 )); then
            error "Cannot safely check whether the VM name is already registered."
            return 1
        fi
    fi

    if [[ -z "$VM_BASE_DIR" || ! -d "$VM_BASE_DIR" ]]; then
        error "VM base directory does not exist: $VM_BASE_DIR"
        return 1
    fi

    if [[ ! -w "$VM_BASE_DIR" ]]; then
        error "VM base directory is not writable: $VM_BASE_DIR"
        return 1
    fi

    choose_os_type || return 1
    if [[ -z "$VM_OSTYPE" ]]; then
        info "VM creation cancelled."
        return 0
    fi

    # Confirm the selected OS identifier exists in this VirtualBox installation.
    if ! VBoxManage list ostypes 2>/dev/null |
        grep -Fq "ID / Description: $VM_OSTYPE --"; then
        error "VirtualBox does not recognise the selected OS type: $VM_OSTYPE"
        return 1
    fi

    read_number "RAM in MB (512-8192) [default $DEFAULT_RAM]: " \
        512 8192 "$DEFAULT_RAM" || return 1
    if [[ -z "$REPLY" ]]; then
        info "VM creation cancelled."
        return 0
    fi
    ram_size="$REPLY"

    read_number "CPU cores (1-10) [default $DEFAULT_CPUS]: " \
        1 10 "$DEFAULT_CPUS" || return 1
    if [[ -z "$REPLY" ]]; then
        info "VM creation cancelled."
        return 0
    fi
    cpu_count="$REPLY"

    read_number "Virtual disk size in GB (10-200) [default $DEFAULT_DISK]: " \
        10 200 "$DEFAULT_DISK" || return 1
    if [[ -z "$REPLY" ]]; then
        info "VM creation cancelled."
        return 0
    fi
    disk_size="$REPLY"

    printf '\nFirmware:\n'
    printf '  1. BIOS\n'
    printf '  2. EFI\n'

    read_number "Select firmware: " 1 2 || return 1
    if [[ -z "$REPLY" ]]; then
        info "VM creation cancelled."
        return 0
    fi

    firmware="BIOS"
    [[ "$REPLY" == "2" ]] && firmware="EFI"

    choose_network || return 1
    if [[ -z "$VM_NETWORK" ]]; then
        info "VM creation cancelled."
        return 0
    fi

    printf '\nInstallation media:\n'
    printf '  1. Attach an ISO\n'
    printf '  2. Create without an ISO\n'

    read_number "Select option: " 1 2 || return 1
    if [[ -z "$REPLY" ]]; then
        info "VM creation cancelled."
        return 0
    fi
    iso_choice="$REPLY"

    SELECTED_ISO=""

    if [[ "$iso_choice" == "1" ]]; then
        select_iso || return 1

        if [[ -z "$SELECTED_ISO" || ! -f "$SELECTED_ISO" || ! -r "$SELECTED_ISO" ]]; then
            warning "No readable ISO selected. Creation cancelled."
            return 0
        fi
    fi

    # Host resource checks.
    # A dynamic VDI's maximum capacity is not its initial disk usage.
    available_ram="$(
        awk '/MemAvailable:/ {print int($2/1024)}' /proc/meminfo
    )"

    available_disk_bytes="$(
        df -B1 --output=avail "$VM_BASE_DIR" |
        awk 'NR==2 {print $1}'
    )"

    if [[ ! "$available_ram" =~ ^[0-9]+$ ||
          ! "$available_disk_bytes" =~ ^[0-9]+$ ]]; then
        error "Could not determine available host resources."
        return 1
    fi

    available_disk_gb=$((available_disk_bytes / 1073741824))
    safe_ram=$((available_ram - 1024))
    (( safe_ram < 0 )) && safe_ram=0

    disk_reserve_gb="${DISK_WARNING_GB:-20}"

    if [[ ! "$disk_reserve_gb" =~ ^[0-9]+$ ]]; then
        disk_reserve_gb=20
    fi

    disk_warning_gb=$((disk_reserve_gb * 2))

    printf '\n%bResource check%b\n' "$CYAN" "$RESET"
    printf '  Requested RAM:             %s MB\n' "$ram_size"
    printf '  Available RAM:             %s MB\n' "$available_ram"
    printf '  Host safety reserve:       1024 MB\n'
    printf '  Safe RAM budget:           %s MB\n' "$safe_ram"
    printf '  Maximum virtual disk:      %s GB (dynamic VDI)\n' "$disk_size"
    printf '  Current free disk:         %s GB\n' "$available_disk_gb"
    printf '  Minimum free-space reserve: %s GB\n' "$disk_reserve_gb"

    if (( ram_size > safe_ram )); then
        error "Requested RAM exceeds the safe host memory budget."
        return 1
    fi

    if (( available_disk_gb <= disk_reserve_gb )); then
        error "Insufficient free disk space. At least $((disk_reserve_gb + 1)) GB must remain available."
        return 1
    fi

    if (( ram_size > available_ram * RAM_WARNING_PERCENT / 100 )); then
        warning "This VM will use a large proportion of currently available RAM."

        if ! confirm_action "Continue anyway?"; then
            info "VM creation cancelled."
            return 0
        fi
    fi

    if (( available_disk_gb < disk_warning_gb )); then
        warning "Host free space is below the ${disk_warning_gb} GB warning threshold."

        if ! confirm_action "Continue with the current free space?"; then
            info "VM creation cancelled."
            return 0
        fi
    fi

    warning "The VDI is dynamically allocated: it starts small but can grow up to ${disk_size} GB."
    warning "If it grows beyond available host storage, the host filesystem may run out of space."

    vm_dir="$VM_BASE_DIR/$vm_name"
    disk_path="$vm_dir/$vm_name.vdi"

    if [[ -e "$vm_dir" || -L "$vm_dir" ]]; then
        error "VM directory already exists: $vm_dir"
        return 1
    fi

    printf '\n%bCreation summary%b\n' "$CYAN" "$RESET"
    printf '  Name:       %s\n' "$vm_name"
    printf '  OS type:    %s\n' "$VM_OSTYPE"
    printf '  RAM:        %s MB\n' "$ram_size"
    printf '  CPUs:       %s\n' "$cpu_count"
    printf '  Disk:       %s GB maximum, dynamic VDI\n' "$disk_size"
    printf '  Firmware:   %s\n' "$firmware"
    printf '  Network:    %s\n' "$VM_NETWORK"
    printf '  ISO:        %s\n\n' "${SELECTED_ISO:-None}"

    if ! confirm_action "Create this virtual machine?"; then
        info "Creation cancelled."
        return 0
    fi

    video_accel="${DEFAULT_VIDEO_ACCELERATION:-off}"
    video_accel="${video_accel,,}"

    if [[ "$video_accel" != on && "$video_accel" != off ]]; then
        error "DEFAULT_VIDEO_ACCELERATION must be 'on' or 'off'."
        return 1
    fi

    info "Registering virtual machine..."

    # Explicit x86 architecture is required for this Intel host.
    if ! VBoxManage createvm \
        --name "$vm_name" \
        --platform-architecture x86 \
        --ostype "$VM_OSTYPE" \
        --basefolder "$VM_BASE_DIR" \
        --register; then

        error "Virtual machine registration command failed. Checking for partial registration..."

        # Only roll back a partial registration if its path is verified.
        if vm_exists "$vm_name"; then
            config_file="$(get_vm_config_file "$vm_name")"

            config_dir=""
            [[ -n "$config_file" ]] &&
                config_dir="$(realpath -m -- "$(dirname -- "$config_file")")"

            expected_dir="$(realpath -m -- "$vm_dir")"

            if [[ -n "$config_file" && "$config_dir" == "$expected_dir" ]]; then
                warning "Partial registration verified at the expected path."

                rollback_vm_creation "$vm_name" "$vm_dir" true ||
                    warning "Automatic rollback failed; inspect the VM before retrying."
            else
                error "A VM with this name exists, but its configuration path does not match. It has been left untouched."
            fi
        else
            vm_exists_status=$?

            if (( vm_exists_status == 2 )); then
                error "Could not verify partial registration. No automatic rollback will be attempted."
                log ERROR "VM registration failed and registration status could not be queried: $vm_name"
            else
                log ERROR "VM registration failed without a registered VM: $vm_name"
            fi
        fi

        return 1
    fi

    registered=true

    if ! VBoxManage createhd \
        --filename "$disk_path" \
        --size "$((disk_size * 1024))" \
        --format "$DEFAULT_DISK_FORMAT"; then

        error "Disk creation failed."
        rollback_vm_creation "$vm_name" "$vm_dir" "$registered"
        return 1
    fi

    if ! VBoxManage modifyvm "$vm_name" \
        --memory "$ram_size" \
        --cpus "$cpu_count" \
        --vram "$DEFAULT_VRAM" \
        --firmware "$(printf '%s' "$firmware" | tr '[:upper:]' '[:lower:]')" \
        --boot1 dvd \
        --boot2 disk \
        --boot3 none \
        --boot4 none \
        --accelerate-3d "$video_accel"; then

        error "Hardware configuration failed."
        rollback_vm_creation "$vm_name" "$vm_dir" "$registered"
        return 1
    fi

    if ! VBoxManage storagectl "$vm_name" \
        --name "SATA Controller" \
        --add sata \
        --controller IntelAhci; then

        error "Could not create SATA controller."
        rollback_vm_creation "$vm_name" "$vm_dir" "$registered"
        return 1
    fi

    if ! VBoxManage storageattach "$vm_name" \
        --storagectl "SATA Controller" \
        --port 0 \
        --device 0 \
        --type hdd \
        --medium "$disk_path"; then

        error "Could not attach virtual disk."
        rollback_vm_creation "$vm_name" "$vm_dir" "$registered"
        return 1
    fi

    if [[ -n "$SELECTED_ISO" ]]; then
        # Revalidate the ISO immediately before attaching it.
        if ! is_valid_iso "$SELECTED_ISO"; then
            error "Installation ISO is no longer valid or readable."
            rollback_vm_creation "$vm_name" "$vm_dir" "$registered"
            return 1
        fi

        if ! VBoxManage storageattach "$vm_name" \
            --storagectl "SATA Controller" \
            --port 1 \
            --device 0 \
            --type dvddrive \
            --medium "$SELECTED_ISO"; then

            error "Could not attach installation ISO."
            rollback_vm_creation "$vm_name" "$vm_dir" "$registered"
            return 1
        fi
    fi

    case "$VM_NETWORK" in
        nat)
            if ! VBoxManage modifyvm "$vm_name" --nic1 nat; then
                error "NAT configuration failed."
                rollback_vm_creation "$vm_name" "$vm_dir" "$registered"
                return 1
            fi
            ;;

        bridged)
            if ! VBoxManage modifyvm "$vm_name" \
                --nic1 bridged \
                --bridgeadapter1 "$VM_BRIDGE"; then

                error "Bridged network configuration failed."
                rollback_vm_creation "$vm_name" "$vm_dir" "$registered"
                return 1
            fi
            ;;

        hostonly)
            if ! VBoxManage modifyvm "$vm_name" \
                --nic1 hostonly \
                --hostonlyadapter1 "$VM_HOSTONLY"; then

                error "Host-only network configuration failed."
                rollback_vm_creation "$vm_name" "$vm_dir" "$registered"
                return 1
            fi
            ;;

        *)
            error "Unknown network configuration."
            rollback_vm_creation "$vm_name" "$vm_dir" "$registered"
            return 1
            ;;
    esac

    success "Virtual machine '$vm_name' created successfully."
    log INFO "Created VM: $vm_name ($VM_OSTYPE)"

    printf '\nVM directory: %s\n' "$vm_dir"
    printf 'Virtual disk: %s\n' "$disk_path"

    return 0
}

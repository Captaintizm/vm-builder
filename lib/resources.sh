
#!/usr/bin/env bash

# Resource monitoring for VirtualBox VM Builder

# Check whether the host has enough memory to start a VM.
check_vm_start_memory() {
    local target_vm="$1"
    local target_ram available_ram
    local reserve=1024
    local safe_budget

    # Get the VM's configured RAM.
    target_ram="$(
        VBoxManage showvminfo "$target_vm" --machinereadable 2>/dev/null |
        awk -F= '$1=="memory" {gsub(/"/,"",$2); print $2; exit}'
    )"

    if [[ ! "$target_ram" =~ ^[0-9]+$ ]]; then
        error "Could not determine the configured RAM for $target_vm."
        return 1
    fi

    # Get actual host memory availability.
    available_ram="$(
        awk '/MemAvailable:/ {print int($2/1024)}' /proc/meminfo
    )"

    if [[ ! "$available_ram" =~ ^[0-9]+$ ]]; then
        error "Could not read host available memory."
        return 1
    fi

    # Preserve 1 GB for the host.
    safe_budget=$((available_ram - reserve))

    if (( safe_budget < 0 )); then
        safe_budget=0
    fi

    printf '\nMemory check for %s:\n' "$target_vm"
    printf '  VM RAM requested:       %s MB\n' "$target_ram"
    printf '  Host memory available: %s MB\n' "$available_ram"
    printf '  Host safety reserve:    %s MB\n' "$reserve"
    printf '  Safe RAM budget:        %s MB\n\n' "$safe_budget"

    if (( target_ram > safe_budget )); then
        error "Insufficient safe memory to start $target_vm."
        warning "Close other applications before trying again."
        return 1
    fi

    success "Memory check passed."
    return 0
}

# Display host and VirtualBox resource information.
show_resources() {
    local total_ram available_ram used_ram
    local total_cpus online_cpus
    local disk_total disk_used disk_available
    local configured_ram=0
    local vm_name vm_ram

    printf '\n%b========== SYSTEM RESOURCES ==========%b\n\n' \
        "$CYAN" "$RESET"

    # Memory (MiB)
    total_ram="$(awk '/MemTotal:/ {print int($2/1024)}' /proc/meminfo)"
    available_ram="$(awk '/MemAvailable:/ {print int($2/1024)}' /proc/meminfo)"
    used_ram=$((total_ram - available_ram))

    printf '%bMemory%b\n' "$GREEN" "$RESET"
    printf '  Total:       %s MB\n' "$total_ram"
    printf '  Used:        %s MB\n' "$used_ram"
    printf '  Available:   %s MB\n\n' "$available_ram"

    # CPU
    total_cpus="$(nproc --all)"
    online_cpus="$(nproc)"

    printf '%bCPU%b\n' "$GREEN" "$RESET"
    printf '  Logical CPUs: %s\n' "$total_cpus"
    printf '  Available:    %s\n\n' "$online_cpus"

    # Disk space
    read -r disk_total disk_used disk_available < <(
        df -BG --output=size,used,avail "$VM_BASE_DIR" |
        awk 'NR==2 {gsub(/G/,""); print $1, $2, $3}'
    )

    printf '%bVM Storage%b\n' "$GREEN" "$RESET"
    printf '  Location:     %s\n' "$VM_BASE_DIR"
    printf '  Total:        %s GB\n' "$disk_total"
    printf '  Used:         %s GB\n' "$disk_used"
    printf '  Available:    %s GB\n\n' "$disk_available"

    # Combined configured RAM across registered VMs.
    # This is allocation information, not actual RAM usage.
    while IFS= read -r vm_name; do
        [[ -z "$vm_name" ]] && continue

        vm_ram="$(
            VBoxManage showvminfo "$vm_name" --machinereadable 2>/dev/null |
            awk -F= '$1=="memory" {gsub(/"/,"",$2); print $2; exit}'
        )"

        if [[ "$vm_ram" =~ ^[0-9]+$ ]]; then
            configured_ram=$((configured_ram + vm_ram))
        fi
    done < <(
        VBoxManage list vms |
        sed -E 's/^"([^"]+)".*/\1/'
    )

    printf '%bVirtualBox allocations%b\n' "$GREEN" "$RESET"
    printf '  Registered VM RAM: %s MB\n' "$configured_ram"
    printf '  Host RAM:          %s MB\n' "$total_ram"

    if (( configured_ram > total_ram )); then
        warning "Combined VM allocations exceed physical RAM."
    fi

    printf '\n'
}


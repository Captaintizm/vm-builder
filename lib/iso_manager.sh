#!/usr/bin/env bash

# ISO management for VirtualBox VM Builder

# Minimum accepted ISO size: 20 MB.
MIN_ISO_SIZE=$((20 * 1024 * 1024))

# Validate that an ISO exists, is readable, meets the minimum size,
# and contains an ISO 9660 filesystem.
is_valid_iso() {
    local iso="$1"
    local size

    [[ -f "$iso" && -r "$iso" ]] || return 1

    size="$(stat -c %s "$iso" 2>/dev/null)" || return 1
    (( size >= MIN_ISO_SIZE )) || return 1

    file -b "$iso" 2>/dev/null | grep -qi 'ISO 9660' || return 1

    return 0
}

find_isos() {
    local directory iso

    for directory in "${ISO_DIRS[@]}"; do
        [[ -d "$directory" ]] || continue

        while IFS= read -r -d '' iso; do
            is_valid_iso "$iso" || continue
            printf '%s\n' "$iso"
        done < <(
            find "$directory" -type f -iname '*.iso' -print0 2>/dev/null
        )
    done | sort -u
}

list_isos() {
    local -a iso_list=()
    local iso

    while IFS= read -r iso; do
        [[ -n "$iso" ]] && iso_list+=("$iso")
    done < <(find_isos)

    printf '\n%b========== AVAILABLE ISO FILES ==========%b\n\n' \
        "$CYAN" "$RESET"

    if (( ${#iso_list[@]} == 0 )); then
        warning "No valid ISO files found."
        return 0
    fi

    for iso in "${iso_list[@]}"; do
        printf '  %s\n' "$iso"
    done

    printf '\nFound %d valid ISO file(s).\n' "${#iso_list[@]}"
    printf 'Minimum accepted size: %d MB\n' "$((MIN_ISO_SIZE / 1024 / 1024))"
}

select_iso() {
    local -a iso_list=()
    local iso i

    SELECTED_ISO=""

    while IFS= read -r iso; do
        [[ -n "$iso" ]] && iso_list+=("$iso")
    done < <(find_isos)

    if (( ${#iso_list[@]} == 0 )); then
        warning "No valid ISO files found."
        return 0
    fi

    printf '\nAvailable installation images:\n\n'

    for i in "${!iso_list[@]}"; do
        printf '  %d. %s\n' "$((i + 1))" "${iso_list[$i]}"
    done

    printf '  0. No ISO selected\n\n'

    read_number "Select ISO (0-${#iso_list[@]}): " 0 "${#iso_list[@]}" || return 1

    # Empty REPLY means the user pressed Ctrl+D.
    [[ -z "$REPLY" ]] && return 0

    if (( REPLY == 0 )); then
        SELECTED_ISO=""
        return 0
    fi

    SELECTED_ISO="${iso_list[$((REPLY - 1))]}"
    success "Selected: $SELECTED_ISO"
}

iso_manager() {
    while true; do
        clear
        printf '%b========== ISO MANAGER ==========%b\n\n' \
            "$CYAN" "$RESET"

        printf '  1. List available ISO files\n'
        printf '  2. Select an ISO file\n'
        printf '  0. Return to main menu\n\n'

        if ! read -r -p "Select an option: " choice; then
            printf '\n'
            return 0
        fi

        case "$choice" in
            1) list_isos; pause ;;
            2) select_iso; pause ;;
            0) return ;;
            *) warning "Invalid selection."; pause ;;
        esac
    done
}

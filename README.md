# VirtualBox VM Builder

A modular Bash command-line application for creating and managing VirtualBox virtual machines on Linux.

VirtualBox VM Builder provides a menu-driven interface for VM creation, lifecycle management, snapshots, ISO discovery and host resource monitoring.

## Features

- **VM creation** – Configure and create virtual machines using VirtualBox.
- **VM management** – List registered VMs, start machines, request graceful shutdowns and restart machines.
- **Snapshot management** – List, create and restore VM snapshots.
- **ISO manager** – Discover, validate, list and select ISO files.
- **Resource monitoring** – Display host memory, CPU and VM storage information.
- **Input validation** – Validate user input and handle interrupted or incomplete menu interactions.
- **Logging** – Record application activity in the local `logs/` directory.

## Requirements

- Linux operating system.
- Bash.
- Oracle VirtualBox.
- `VBoxManage` available in your `PATH`.
- Standard command-line utilities:
  - `awk`
  - `grep`
  - `sed`
  - `stat`
  - `file`
  - `find`
  - `sort`
  - `df`
  - `realpath`
  - `tr`
  - `date`
  - `mkdir`
  - `dirname`
  - `cat`
  - `clear`
  - `tee`
- `nproc` for CPU resource reporting.

The application uses Linux system information, including `/proc/meminfo`.

## Installation

### 1. Obtain the project

Clone the repository:

```bash
git clone <repository-url>
```

Alternatively, download and extract the project source.

### 2. Enter the project directory

```bash
cd vm-builder
```

### 3. Make the application executable

```bash
chmod +x vm-builder.sh
```

### 4. Launch the application

```bash
./vm-builder.sh
```

The application checks its required dependencies and prepares its VM storage directory before displaying the main menu.

## Main menu

```text
1. Create virtual machine
2. Manage virtual machines
3. Snapshot manager
4. ISO manager
5. System resources
0. Exit
```

### VM management

- List registered virtual machines.
- Start a virtual machine.
- Request a graceful shutdown.
- Restart a running virtual machine.

A restart performs a forced reset rather than a graceful guest shutdown. Unsaved guest data may be lost.

### Snapshot manager

- List available snapshots.
- Create a snapshot with an optional description.
- Restore an existing snapshot.

Restoring a snapshot can discard changes made after that snapshot. The application asks for confirmation before restoration.

### ISO manager

- Search configured directories recursively.
- Validate ISO files.
- List available ISO images.
- Select an ISO file.

ISO validation checks file readability, minimum size and ISO 9660 format. This does not guarantee that an ISO is bootable.

### System resources

Displays information about:

- Total and available memory.
- CPU count.
- VM storage capacity and available space.

## Configuration

Configuration is stored in:

```text
config/settings.conf
```

Default settings:

| Setting | Default |
|---|---|
| VM storage | `$HOME/VirtualBox_VMs` |
| ISO search directories | `Downloads/ISOs`, `Downloads`, `VirtualBox_VMs` |
| Default RAM | 2048 MB |
| Default CPUs | 2 |
| Default disk | 30 GB |
| Default video memory | 128 MB |
| Disk format | VDI |
| Network mode | NAT |
| Firmware | BIOS |
| Video acceleration | Disabled |
| RAM warning threshold | 80% |
| Disk warning threshold | 20 GB |
| Log directory | Application `logs/` directory |

You can edit these values to suit your system.

For example, to change the default VM storage directory:

```bash
VM_BASE_DIR="$HOME/VirtualBox_VMs"
```

Ensure the selected storage directory has sufficient free space and appropriate permissions.

## Project structure

```text
vm-builder/
├── vm-builder.sh
├── config/
│   └── settings.conf
├── lib/
│   ├── common.sh
│   ├── resources.sh
│   ├── vm_manage.sh
│   ├── snapshots.sh
│   ├── iso_manager.sh
│   └── vm_create.sh
└── logs/
```

### Modules

| File | Responsibility |
|---|---|
| `vm-builder.sh` | Application entry point and main menu |
| `settings.conf` | Application configuration |
| `common.sh` | Shared functions, logging, validation and dependencies |
| `resources.sh` | Host resource monitoring |
| `vm_manage.sh` | VM selection and lifecycle management |
| `snapshots.sh` | Snapshot operations |
| `iso_manager.sh` | ISO discovery and validation |
| `vm_create.sh` | Virtual machine creation and rollback handling |

## Logging

Application logs are stored in:

```text
logs/
```

The directory is resolved relative to the application location, allowing the project to be installed in different directories without hardcoding a particular user's home path.

## Safety considerations

- Existing virtual machines should not be deleted or modified outside the actions explicitly selected by the user.
- Shutdown and restart operations require confirmation.
- Restart uses a forced reset and may result in data loss.
- Snapshot restoration requires confirmation because later changes may be lost.
- Incomplete VM creation includes rollback checks to help prevent removal of an incorrectly identified VM.
- Always maintain backups of important virtual machines and guest data.

## Development and validation

Check shell syntax:

```bash
for file in vm-builder.sh lib/*.sh; do
    bash -n "$file" || exit 1
done
```

Check for whitespace errors in Git changes:

```bash
git diff --check
```

## License

Add your chosen open-source licence here before publishing or distributing the project.

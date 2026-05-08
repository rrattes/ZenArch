# ZenArch Linux

Arch Linux based distribution with KDE Plasma, BTRFS and Limine bootloader.

## Features

- **Base**: Arch Linux
- **Desktop**: KDE Plasma
- **Display Manager**: Plasma Login Manager
- **Bootloader**: Limine (UEFI only)
- **Filesystem**: BTRFS with subvolumes
- **Installer**: Script-based (bash)

## Build Requirements

Build must be performed on an Arch Linux machine.

```bash
sudo pacman -S archiso limine xorriso
```

## Building the ISO

```bash
git clone https://github.com/rrattes/ZenArch.git
cd ZenArch
sudo bash build.sh
```

The ISO will be output to `./out/`.

## Installation

Boot the ISO on a UEFI machine, then run:

```bash
sudo zenarch-install
```

## BTRFS Subvolume Layout

| Subvolume    | Mount Point              |
|-------------|--------------------------|
| @           | /                        |
| @home       | /home                    |
| @snapshots  | /.snapshots              |
| @var_log    | /var/log                 |
| @var_cache  | /var/cache/pacman/pkg    |

## Partition Layout

| Partition | Size    | Type  | Filesystem |
|-----------|---------|-------|------------|
| EFI       | 512 MB  | ef00  | FAT32      |
| ROOT      | Remaining | 8300 | BTRFS     |

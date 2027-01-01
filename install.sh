#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

yesno() {
    local prompt="$1"

    while true; do
        read -rp "$prompt [y/n] " yn < /dev/tty
        case $yn in
            [Yy]* ) echo "y"; return;;
            [Nn]* ) echo "n"; return;;
            * ) echo "Please answer yes or no.";;
        esac
    done
}

# select_from_list "Prompt text" item1 item2 item3 ...
# Prints the selected item to stdout. Menu and prompts go to stderr.
select_from_list() {
    local prompt="$1"
    shift
    local items=("$@")
    local selection

    if [ "${#items[@]}" -eq 0 ]; then
        echo "No items provided for selection" >&2
        return 1
    fi

    echo -e "\n$prompt\n" >&2
    for i in "${!items[@]}"; do
        printf "%d) %s\n" $((i + 1)) "${items[i]}" >&2
    done

    while true; do
        echo "" >&2
        read -rp "Enter a number (1-${#items[@]}): " selection < /dev/tty
        if [[ "$selection" =~ ^[0-9]+$ ]] && ((selection >= 1 && selection <= ${#items[@]})); then
            printf '%s\n' "${items[selection - 1]}"
            return 0
        fi
        echo "Invalid selection. Please enter a number between 1 and ${#items[@]}." >&2
    done
}

cat << Introduction
The *ENTIRE* disk will be formatted with a 1GB boot partition
(labelled NIXBOOT), 16GB of swap, and the rest allocated to ZFS.

The following ZFS datasets will be created:
    - zroot/root (mounted at / with blank snapshot)
    - zroot/nix (mounted at /nix)
    - zroot/persist (mounted at /persist)
    - zroot/cache (mounted at /cache)

** IMPORTANT **
This script assumes that the relevant "fileSystems" are declared within the
NixOS config to be installed. It does not create any hardware configuration
or modify the NixOS config to be installed in any way. If you have not done
so, you will need to add the necessary zfs options and filesystems before
proceeding or your install WILL NOT BOOT.

Introduction

# ZFS "fileSystems" declarations can be referenced from modules/zfs.nix
# ZFS also requires the following options to be set within host config:
#   networking.hostId (can be generated using: head -c 8 /etc/machine-id)
#   boot.zfs.devNodes
#       "/dev/disk/by-id" for Intel CPUs
#       "/dev/disk/by-partuuid" for AMD CPUs / within VMs
# impermanence setup can be referenced from modules/impermanence.nix

# It is highly recommended to setup an initialPassword for root and your user(s)
# as a fallback so you will always be able to login / sudo using that initialPassword, e.g.
#
# users = {
#     mutableUsers = false;   # set to true if *NOT* using impermanence
#     users.root.initialPassword = "password";
#     users.YOUR_USERNAME.initialPassword = "password";
# }
#
# After initial login, you can then set new passwords for root and your user(s)
# using `users.YOUR_USERNAME.hashedPasswordFile = /persist/PATH_TO_HASHED_PASSWORD_FILE`
# read -s -p "" PASSWORD && mkpasswd -m sha-512 "$PASSWORD" | sudo tee /persist/PATH_TO_HASHED_PASSWORD_FILE

# NOTE: during rebuild, there will be warnings about setting multiple password options, this is expected :(
# (https://github.com/NixOS/nixpkgs/pull/287506#issuecomment-1950958990)
# see modules/users.nix for a fix to silence the warnings

# in a vm, special case
if [[ -b "/dev/vda" ]]; then
    DISK="/dev/vda"
else
    # listing with the standard lsblk to help with viewing partitions
    lsblk

    # Get the list of disks and prompt user
    mapfile -t disks < <(lsblk -ndo NAME,SIZE,MODEL)
    sel=$(select_from_list "Available disks:" "${disks[@]}") || exit 1
    DISK="/dev/${sel%% *}"
fi

# if disk contains "nvme", append "p" to partitions
if [[ "$DISK" =~ "nvme" ]]; then
    BOOT_DISK="${DISK}p3"
    SWAP_DISK="${DISK}p2"
    ZFS_DISK="${DISK}p1"
else
    BOOT_DISK="${DISK}3"
    SWAP_DISK="${DISK}2"
    ZFS_DISK="${DISK}1"
fi

echo "Boot Partition: $BOOT_DISK"
echo "SWAP Partition: $SWAP_DISK"
echo "ZFS Partition: $ZFS_DISK"

echo ""
do_format=$(yesno "This irreversibly formats the *ENTIRE* disk. Are you sure?")
if [[ $do_format == "n" ]]; then
    exit
fi

# TODO: handle persist, possibly from snapshot

# restore_snapshot=$(yesno "Do you want to restore from a persist snapshot?")
# if [[ $restore_snapshot == "y" ]]; then
#     echo "Enter full path to snapshot: "
#     read -r snapshot_file_path < /dev/tty
#     echo
#
#     echo "Creating /persist"
#     # disable shellcheck (sudo doesn't affect redirects)
#     # shellcheck disable=SC2024
#     sudo zfs receive -o mountpoint=legacy zroot/persist < "$snapshot_file_path"
#
# else
#     echo "Creating /persist"
#     sudo zfs create -o mountpoint=legacy zroot/persist
# fi
# sudo mount --mkdir -t zfs zroot/persist /mnt/persist

repo="github:iynaix/nixos-zfs-luks"
host="nixos"
git_rev="disko"

read -rp "Enter git rev for flake (default: disko): " git_rev < /dev/tty

# wipes and formats the disk
sudo DISKO_DEVICE="$DISK" \
  NIX_CONFIG=$'extra-experimental-features = nix-command flakes pipe-operators\ntarball-ttl = 0' \
  nix run github:nix-community/disko/latest -- \
  --impure \
  --mode destroy,format,mount \
  --yes-wipe-all-disks \
  --flake "$repo/${git_rev:-disko}#$host"

# performs the actual nixos install
sudo nixos-install --no-root-password \
  --option extra-experimental-features "pipe-operators" \
  --option tarball-ttl 0 \
  --flake "$repo/${git_rev:-disko}#$host"

# echo "Exporting pool"
# sudo umount -R /mnt
# sudo swapoff "$SWAP_DISK"
# sudo zpool export zroot

echo "Installation complete. It is now safe to reboot."

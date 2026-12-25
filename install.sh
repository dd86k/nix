#!/usr/bin/env bash
# Interactive installer for the NixOS live ISO, see "installer" in flake.nix
set -euo pipefail

repo=${REPO:-https://github.com/dd86k/nix.git}
export NIX_CONFIG="experimental-features = nix-command flakes"

# Print an error and exit
die() { echo "error: $*" >&2; exit 1; }

# Print writable disks, except the one holding the live ISO
list_disks() {
    local dev
    lsblk -dnpo NAME,TYPE,RO | awk '$2 == "disk" && $3 == 0 { print $1 }' |
    while read -r dev; do
        case $dev in /dev/zram*|/dev/fd*) continue ;; esac
        if lsblk -nro MOUNTPOINTS "$dev" | grep -qE '^/iso'; then continue; fi
        echo "$dev"
    done
}

# Print the by-id path of a disk, or the disk itself if it has none
stable_path() {
    local link best=$1
    for link in /dev/disk/by-id/*; do
        [ "$(realpath "$link")" = "$1" ] || continue
        best=$link
        # Prefer names with the model and serial
        case ${link##*/} in wwn-*|nvme-eui.*|nvme-nvme.*) ;; *) break ;; esac
    done
    echo "$best"
}

[ "$(id -u)" = 0 ] || die "run as root"

work=$(mktemp -d)
git clone --quiet "$repo" "$work/nix"
cd "$work/nix"

mapfile -t hosts < <(cd configs && printf '%s\n' *)
host=
echo "Which configuration is this?"
PS3="Configuration number: "
select host in "${hosts[@]}"; do [ -n "$host" ] && break; done
[ -n "$host" ] || die "no configuration selected"

mapfile -t disks < <(list_disks)
[ ${#disks[@]} -gt 0 ] || die "no disk found"
labels=()
for dev in "${disks[@]}"; do
    labels+=("$(lsblk -dnpo NAME,SIZE,MODEL,SERIAL "$dev")")
done

echo
lsblk -o NAME,SIZE,FSTYPE,LABEL,PARTLABEL,MOUNTPOINTS "${disks[@]}"
echo
label=
echo "Which disk should be WIPED?"
PS3="Disk number: "
select label in "${labels[@]}"; do [ -n "$label" ] && break; done
[ -n "$label" ] || die "no disk selected"
disk=${disks[REPLY - 1]}

# disko destroys the whole pool or volume group, other disks included
if lsblk -nro FSTYPE "$disk" | grep -E '^(zfs_member|LVM2_member|linux_raid_member)$'; then
    die "$disk is part of the array type above, dismantle it first"
fi
# disko formats by partition label, duplicates could hit the wrong disk
for dev in "${disks[@]}"; do
    [ "$dev" != "$disk" ] || continue
    if lsblk -nro PARTLABEL "$dev" | grep -q '^disk-main-'; then
        die "$dev already has an install from this repo, unplug it first"
    fi
done

target=$(stable_path "$disk")
sed -i "s|my\.disk\.device = \".*\";|my.disk.device = \"$target\";|" "configs/$host/default.nix"
actual=$(nix eval --raw ".#nixosConfigurations.$host.config.my.disk.device")
[ "$actual" = "$target" ] || die "could not set the disk, config says $actual"

echo
echo "Installing '$host' to $disk ($target)"
disko --mode destroy,format,mount --flake "$PWD#$host"
mountpoint -q /mnt || die "nothing mounted on /mnt, not installing"

nixos-install --flake "$PWD#$host"

echo "Password for dd:"
until nixos-enter --root /mnt -c 'passwd dd'; do echo "Try again"; done

if [ ! -e /mnt/home/dd/nix ]; then
    mkdir -p /mnt/home/dd
    cp -a "$PWD" /mnt/home/dd/nix
    nixos-enter --root /mnt -c 'chown -R dd:users /home/dd/nix'
fi

echo
echo "Done. After rebooting, commit the disk ID from ~/nix:"
git --no-pager diff

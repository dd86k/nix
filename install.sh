#!/usr/bin/env bash
# Interactive installer for the NixOS live ISO, see "installer" in flake.nix
set -euo pipefail

usage() {
    cat <<'EOF'
Usage: install.sh [--offline [DIR]]

  --offline [DIR]  Install from a folder made by build-offline.sh.
                   Without DIR, use the folder of this script or browse for one.
EOF
}

repo=${REPO:-https://github.com/dd86k/nix.git}
export NIX_CONFIG="experimental-features = nix-command flakes"

# Print an error and exit
die() { echo "error: $*" >&2; exit 1; }

# Succeed if a folder was made by build-offline.sh
is_offline_dir() { [ -f "$1/repo.bundle" ] && [ -d "$1/cache" ] && [ -d "$1/configs" ]; }

# Browse from a folder and print the offline folder picked
browse() {
    local dir=$1 entry entries sub
    while true; do
        entries=()
        if is_offline_dir "$dir"; then entries+=("[use this folder]"); fi
        entries+=("..")
        for sub in "$dir"/*/; do
            [ -d "$sub" ] || continue
            sub=${sub%/}
            entries+=("${sub##*/}")
        done
        echo >&2
        echo "In ${dir:-/}" >&2
        entry=
        PS3="Folder number: "
        select entry in "${entries[@]}"; do [ -n "$entry" ] && break; done
        case $entry in
        "") return 1 ;;
        "[use this folder]") echo "$dir"; return ;;
        "..") dir=${dir%/*} ;;
        *) dir=$dir/$entry ;;
        esac
    done
}

# Ask for a password twice without showing it, and print it
ask_password() {
    local first second
    while true; do
        read -rsp "$1: " first || return 1
        echo >&2
        read -rsp "Again: " second || return 1
        echo >&2
        if [ -z "$first" ]; then echo "It cannot be empty" >&2
        elif [ "$first" != "$second" ]; then echo "They do not match" >&2
        else break; fi
    done
    printf '%s' "$first"
}

# Print writable disks, except those in use (live ISO, offline folder)
list_disks() {
    local dev
    lsblk -dnpo NAME,TYPE,RO | awk '$2 == "disk" && $3 == 0 { print $1 }' |
    while read -r dev; do
        case $dev in /dev/zram*|/dev/fd*) continue ;; esac
        # /mnt can be left over from a failed install
        if lsblk -nro MOUNTPOINTS "$dev" | grep -vE '^(/mnt(/.*)?)?$' >/dev/null; then
            echo "Skipping $dev, it is mounted" >&2
            continue
        fi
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

offline=
offline_dir=
case ${1-} in
"") ;;
--offline) offline=1; offline_dir=${2-} ;;
-h|--help) usage; exit ;;
*) usage >&2; exit 1 ;;
esac

[ "$(id -u)" = 0 ] || die "run as root"

work=$(mktemp -d)

if [ -n "$offline" ]; then
    here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
    if [ -z "$offline_dir" ] && is_offline_dir "$here"; then offline_dir=$here; fi
    if [ -z "$offline_dir" ]; then
        offline_dir=$(browse "$PWD") || die "no folder selected"
    fi
    is_offline_dir "$offline_dir" || die "$offline_dir was not made by build-offline.sh"
    offline_dir=$(realpath "$offline_dir")
    # disko unmounts and reuses /mnt
    case $offline_dir/ in /mnt/*) die "mount the offline folder outside of /mnt" ;; esac
    echo "Installing from $offline_dir"
    # Nix wants a URL, the link avoids escaping spaces
    ln -s "$offline_dir/cache" "$work/cache"
    from=(--no-check-sigs --from "file://$work/cache")
    repo=$offline_dir/repo.bundle
fi

git clone --quiet "$repo" "$work/nix"
cd "$work/nix"
if [ -n "$offline" ]; then
    git remote set-url origin "$(cat "$offline_dir/origin")"
    mapfile -t hosts < <(cd "$offline_dir/configs" && printf '%s\n' *)
else
    mapfile -t hosts < <(cd configs && printf '%s\n' *)
fi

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
config=configs/$host/default.nix
sed -i "s|my\.disk\.device = \".*\";|my.disk.device = \"$target\";|" "$config"
grep -qF "my.disk.device = \"$target\";" "$config" || die "could not set the disk in $config"

# Same path as passwordFile in modules/disk.nix
luks_file=/run/luks-password
if [ -n "$offline" ]; then
    { read -r system; read -r disko; read -r baked; } < "$offline_dir/configs/$host"
    # The prebuilt system has its disk path baked in, make it lead to the chosen disk
    if [ ! -e "$baked" ]; then
        mkdir -p "$(dirname "$baked")"
        ln -sfn "$disk" "$baked"
    fi
    [ "$(realpath "$baked")" = "$disk" ] || die "'$host' was built for $baked, which is another disk"
    nix copy "${from[@]}" "$disko"
    if grep -qF "$luks_file" "$disko/bin/disko-destroy-format-mount"; then encrypt=true; else encrypt=false; fi
else
    echo "Reading the configuration"
    encrypt=$(nix eval ".#nixosConfigurations.$host.config.my.disk.encrypt")
fi

echo
echo "NOTE: Passwords use the current keyboard layout, the installed system uses Canadian French"
luks_password=
if [ "$encrypt" = true ]; then
    luks_password=$(ask_password "Disk passphrase") || die "no passphrase given"
fi
dd_password=$(ask_password "Password for dd") || die "no password given"
root_password=$dd_password
answer=
read -rp "Use the same password for root? [Y/n] " answer || die "no answer given"
case $answer in
[nN]*) root_password=$(ask_password "Password for root") || die "no password given" ;;
esac

echo
echo "Installing '$host' to $disk ($target)"
lsblk -dno SIZE,MODEL,SERIAL "$disk"
answer=
read -rp "Everything on it will be LOST. Type 'yes' to continue: " answer || true
[ "$answer" = yes ] || die "aborted, nothing was changed"
echo "No more questions, this will take a while"

if [ "$encrypt" = true ]; then
    trap 'rm -f "$luks_file"' EXIT
    (umask 077; printf '%s' "$luks_password" > "$luks_file")
fi
if [ -n "$offline" ]; then
    "$disko/bin/disko-destroy-format-mount" --yes-wipe-all-disks
else
    disko --mode destroy,format,mount --yes-wipe-all-disks --flake "$PWD#$host"
fi
rm -f "$luks_file"
mountpoint -q /mnt || die "nothing mounted on /mnt, not installing"

if [ -n "$offline" ]; then
    # The live store is in RAM, copy directly to the disk
    nix copy "${from[@]}" --to /mnt "$system"
    nixos-install --system "$system" --no-channel-copy --no-root-passwd
else
    nixos-install --flake "$PWD#$host" --no-root-passwd
fi

printf '%s\n' "root:$root_password" "dd:$dd_password" | nixos-enter --root /mnt -c chpasswd

if [ ! -e /mnt/home/dd/nix ]; then
    mkdir -p /mnt/home/dd
    cp -a "$PWD" /mnt/home/dd/nix
    nixos-enter --root /mnt -c 'chown -R dd:users /home/dd/nix'
fi

echo
echo "Done, you can reboot."
if ! git diff --quiet; then
    echo "The disk ID is only saved in ~/nix, so rebuild from there:"
    echo "  sudo nixos-rebuild switch --flake ~/nix#$host"
fi

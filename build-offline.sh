#!/usr/bin/env bash
# Build configurations in Podman, into a folder for "install.sh --offline"
set -euo pipefail

usage() {
    cat <<'EOF'
Usage: build-offline.sh [-o DIR] [CONFIG...]
       build-offline.sh --clean

  CONFIG   Configurations to build, all of them by default.
  -o DIR   Output folder, offline-cache/ by default.
  --clean  Delete the container image and the Nix store kept for rebuilds.
EOF
}

image=docker.io/nixos/nix:latest
volume=nix-offline-store

# Print an error and exit
die() { echo "error: $*" >&2; exit 1; }

command -v podman >/dev/null || die "podman is not installed"
cd "$(dirname "${BASH_SOURCE[0]}")"

out=offline-cache
configs=()
while [ $# -gt 0 ]; do
    case $1 in
    -o) out=${2:?-o needs a folder}; shift ;;
    --clean)
        podman volume rm --force "$volume"
        podman image rm --force --ignore "$image"
        exit
        ;;
    -h|--help) usage; exit ;;
    -*) usage >&2; exit 1 ;;
    *) configs+=("$1") ;;
    esac
    shift
done

if [ ${#configs[@]} -eq 0 ]; then
    mapfile -t configs < <(git ls-tree --name-only HEAD:configs)
fi
for config in "${configs[@]}"; do
    git cat-file -e "HEAD:configs/$config/default.nix" 2>/dev/null || die "no committed configuration named '$config'"
done
branch=$(git symbolic-ref --short HEAD) || die "checkout a branch first"
[ -z "$(git status --porcelain)" ] || echo "warning: uncommitted changes are not included" >&2

# Only replace folders made by this script
if [ -d "$out" ] && [ -n "$(ls -A "$out")" ] && [ ! -f "$out/repo.bundle" ]; then
    die "$out is not empty and was not made by this script"
fi
mkdir -p "$out"
out=$(realpath "$out")
rm -rf "$out/cache" "$out/configs"

git bundle create --quiet "$out/repo.bundle" HEAD "$branch"
git show HEAD:install.sh > "$out/install.sh"
remote=$(git remote | head -n 1)
git remote get-url "${remote:-origin}" > "$out/origin" 2>/dev/null ||
    echo "https://github.com/dd86k/nix.git" > "$out/origin"

# The volume keeps /nix, so rebuilds only fetch what changed
podman run --rm -i -v "$volume:/nix" -v "$out:/out" "$image" \
    bash -s -- "${configs[@]}" <<'EOF'
set -euo pipefail
export NIX_CONFIG="experimental-features = nix-command flakes"
git clone --quiet /out/repo.bundle /tmp/nix
cd /tmp/nix
mkdir /out/configs
for config in "$@"; do
    echo "Building $config"
    attr=".#nixosConfigurations.$config.config"
    system=$(nix build --no-link --print-out-paths "$attr.system.build.toplevel" </dev/null)
    disko=$(nix build --no-link --print-out-paths "$attr.system.build.destroyFormatMount" </dev/null)
    device=$(nix eval --raw "$attr.my.disk.device" </dev/null)
    echo "Copying $config"
    nix copy --to "file:///out/cache?compression=zstd" "$system" "$disko" </dev/null
    printf '%s\n' "$system" "$disko" "$device" > "/out/configs/$config"
done
EOF

du -sh "$out"
echo "Copy this folder to a USB drive, then from the live ISO:"
echo "  sudo bash /path/to/$(basename "$out")/install.sh --offline"

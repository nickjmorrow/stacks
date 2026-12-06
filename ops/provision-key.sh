#!/bin/zsh
# Hands a device its key for the server lock, with no typing on the device. Run on the Mac that holds .keys/
# (made by `pnpm device-keys add <name>`). The app moves the file into its Keychain on next launch and deletes it.
#   ops/provision-key.sh <name> ios <device-id>   # iPhone or iPad, over devicectl, into the app's Documents folder
#   ops/provision-key.sh <name> mac               # this Mac: ~/Library/Application Support/Stacks/device-key
# Never prints the key.
set -euo pipefail
cd "$(dirname "$0")/.."
name=${1:?device name}; kind=${2:?ios or mac}
key=".keys/$name.key"
[[ -f $key ]] || { echo "no key for $name: run pnpm device-keys add $name" >&2; exit 1; }
case $kind in
  ios)
    device=${3:?device id}
    tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT; chmod 700 "$tmp"
    cp "$key" "$tmp/device-key"; chmod 600 "$tmp/device-key"
    # --destination is the full path of the new file. (devicectl can't write at the app group's top level.)
    xcrun devicectl device copy to --device "$device" --source "$tmp/device-key" --destination Documents/device-key \
      --domain-type appDataContainer --domain-identifier com.nicholai.stacks >/dev/null
    ;;
  mac)
    dir="$HOME/Library/Application Support/Stacks"
    mkdir -p "$dir"; chmod 700 "$dir"
    (umask 077; cp "$key" "$dir/device-key")
    ;;
  *) echo "kind must be ios or mac" >&2; exit 1 ;;
esac
echo "key for $name left for the app; it moves into the Keychain at next launch"

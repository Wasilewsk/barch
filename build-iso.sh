#!/usr/bin/env bash
# Build the barch live ISO. Run it as root on Arch Linux, or use the ISO
# workflow on GitHub, which does this for you:
#
#   sudo pacman -S archiso
#   sudo ./build-iso.sh
#
# The ISO is written to out/.
set -Eeuo pipefail

cd "$(dirname "$0")"
root=$(pwd)
profile=$root/iso
share=$profile/airootfs/usr/share/barch
store=$root/store

[ "$(id -u)" -eq 0 ] || { printf 'Run it as root: sudo ./build-iso.sh\n' >&2; exit 1; }
command -v mkarchiso >/dev/null || { printf 'mkarchiso is missing. Install archiso.\n' >&2; exit 1; }

# The store is a repository of its own. Fetch it when it is not checked out.
if [ ! -f "$store/barch-store.py" ]; then
    store_repo=${BARCH_STORE_REPO:-https://github.com/Wasilewsk/barch-store}
    printf '\n[barch] fetching the store from %s\n' "$store_repo"
    rm -rf "$store"
    git clone --depth 1 "$store_repo" "$store"
fi

# Copy the installer and the store into the live system. The files in the
# source tree stay the only copy: this step only fills the profile.
install -d -m 755 "$share"
rm -rf "$share/installer" "$share/store"
cp -r "$root/installer" "$share/installer"
cp -r "$store" "$share/store"
chmod 755 "$share/installer/barch-install" \
          "$share/installer/barch-installer" \
          "$share/store/barch-store.py" \
          "$share/store/scripts"/*.sh
chmod 644 "$share/installer/packages"/*.txt "$share/installer/plan.example" \
          "$share/store/index.json"

# The live system installs Fenrir from the Stormux repository, and pacman
# checks the signature of that database. Add the key to this build keyring
# first: mkarchiso copies this keyring into the new system, so the live system
# can use the repository too.
if [ -f "$profile/stormux_repo.pub" ]; then
    pacman-key --add "$profile/stormux_repo.pub" >/dev/null 2>&1 || true
    pacman-key --lsign-key 52ADA49000F1FF0456F8AEEFB4CDE1CD56EF8E82 >/dev/null 2>&1 || true
fi

install -d -m 755 "$profile/airootfs/root"
chmod 755 "$profile/airootfs/root/customize_airootfs.sh"

printf '\n[barch] building the ISO. This takes a while.\n'
mkarchiso -v -w "$root/work" -o "$root/out" "$profile"

printf '\n[barch] done. The ISO is in %s/out\n' "$root"

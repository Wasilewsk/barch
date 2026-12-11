#!/usr/bin/env bash
#
# Archiso airootfs customization script
# This runs in the airootfs chroot during ISO build

set -e -u

install_sas() {
    local sasRepo="https://git.stormux.org/storm/sas"
    local sasPath="/usr/local/bin/sas"
    local tempDir
    local installStatus=0

    tempDir="$(mktemp -d)"

    echo "Installing latest sas..."
    if ! git clone --depth 1 "$sasRepo" "$tempDir"; then
        rm -rf "$tempDir"
        return 1
    fi

    rm -f "$sasPath"
    if ! install -m 755 "$tempDir/sas.py" "$sasPath"; then
        installStatus=1
    fi

    rm -rf "$tempDir"
    return "$installStatus"
}

install_rhvoice_english_fixes() {
    local rhvoiceRepo="https://git.stormux.org/storm/rhvoice-english"
    local targetDir="/etc/RHVoice/dicts/English"
    local tempDir
    local installStatus=0

    tempDir="$(mktemp -d)"

    echo "Installing latest RHVoice English dictionary fixes..."
    if ! git clone --depth 1 "$rhvoiceRepo" "$tempDir"; then
        rm -rf "$tempDir"
        return 1
    fi

    mkdir -p "$targetDir"
    rm -f "$targetDir/namefix.txt" "$targetDir/wordfix.txt"
    if ! cp -a "$tempDir/English/." "$targetDir/"; then
        installStatus=1
    fi

    rm -rf "$tempDir"
    return "$installStatus"
}

install_xlibre_key() {
    local keyUrl="https://xlibre-arch.github.io/xlibre-archlinux.asc"
    local keyId="B97F7C613F359424"
    local keyFile

    keyFile="$(mktemp)"

    echo "Adding XLibre repository key..."
    if ! curl -fsSL "$keyUrl" -o "$keyFile"; then
        rm -f "$keyFile"
        return 1
    fi

    pacman-key --add "$keyFile"
    pacman-key --lsign-key "$keyId"
    rm -f "$keyFile"
}

# Initialize pacman keyring
echo "Initializing pacman keyring..."
pacman-key --init
pacman-key --populate archlinux
install_xlibre_key

# Add Stormux repository key
echo "Adding Stormux repository key..."
if [ -f /root/stormux_repo.pub ]; then
    pacman-key --add /root/stormux_repo.pub
    pacman-key --lsign-key 52ADA49000F1FF0456F8AEEFB4CDE1CD56EF8E82
    echo "Stormux repository key added and locally signed"
    rm /root/stormux_repo.pub
else
    echo "Warning: Stormux repository key not found at /root/stormux_repo.pub"
fi

# Set locale
echo "en_US.UTF-8 UTF-8" > /etc/locale.gen
locale-gen

install_sas
install_rhvoice_english_fixes

if command -v spd-conf > /dev/null 2>&1; then
    spd-conf -n -C || echo "Warning: Speech Dispatcher system configuration failed."
fi
if [[ -f /etc/speech-dispatcher/speechd.conf ]]; then
    speechBackup="$(mktemp)"
    if /usr/local/lib/stormux/select-speech-module \
        --apply-module rhvoice /etc/speech-dispatcher/speechd.conf "$speechBackup"; then
        rm -f "$speechBackup"
    else
        echo "Warning: Could not set RHVoice as the default speech engine."
        rm -f "$speechBackup"
    fi
fi

# Enable system services
systemctl enable NetworkManager.service
# The first-login setup starts Fenrir after volume, voice, and layout selection.
systemctl disable fenrirscreenreader.service stormux-speech.service
systemctl enable brltty.path

# Enable user services globally for all users
systemctl --global enable pipewire.service pipewire-pulse.service

# Set permissions for stormux user home
if [ -d /home/stormux ]; then
    chown -R 1000:1000 /home/stormux
fi

# Copy Stormux custom skel files to /etc/skel
# This is done after package installation to avoid conflicts with packages like screen
echo "Copying Stormux custom skel files..."
if [ -d /etc/skel.stormux ]; then
    cp -a /etc/skel.stormux/. /etc/skel/
    echo "Stormux skel files copied to /etc/skel"
else
    echo "Warning: /etc/skel.stormux not found"
fi

echo "Airootfs customization complete"

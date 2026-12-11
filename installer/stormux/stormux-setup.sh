#!/usr/bin/env bash
#
# Customize the airootfs after package installation
# This script runs in the chroot environment after packages are installed

set -e -u

# Copy custom skel files, overwriting package defaults
if [ -d /etc/skel.custom ]; then
    echo "Installing custom skel files..."
    cp -f /etc/skel.custom/.* /etc/skel/ 2>/dev/null || true
    rm -rf /etc/skel.custom
fi

# Set the distribution name
# /etc/issue interprets these escapes when getty displays it.
# shellcheck disable=SC2028
echo 'Stormux \r (\l)' > /etc/issue
echo >> /etc/issue

# Create realtime group if it doesn't exist
if ! getent group realtime > /dev/null 2>&1; then
    echo "Creating realtime group..."
    groupadd -r realtime
fi

# Create stormux user with groups matching Pi build
echo "Creating stormux user..."
useradd -m -g users -G wheel,realtime,audio,video,network,brlapi -s /bin/bash stormux

# Set passwords
echo -e "root\nroot" | passwd "root"
echo -e "stormux\nstormux" | passwd "stormux"

# Configure git for stormux user
sudo -iu stormux bash -c 'git config --global init.defaultBranch master'

# Create user directories
sudo -iu stormux xdg-user-dirs-update

# Enable linger so that sound will start at login
mkdir -p /var/lib/systemd/linger
touch /var/lib/systemd/linger/stormux

# Enable pipewire globally
# Pipewire configuration for fenrir is pre-installed in airootfs
systemctl --global enable pipewire.service pipewire-pulse.service

# Configure sudo for wheel group
echo '%wheel ALL=(ALL) ALL' > /etc/sudoers.d/wheel

# Set hostname
echo stormux > /etc/hostname

# Disable systemd-networkd in favor of NetworkManager
systemctl disable systemd-networkd.service systemd-networkd.socket 2>/dev/null || true

# Enable services
# The first-login setup starts Fenrir after volume, voice, and layout selection.
systemctl disable fenrirscreenreader.service stormux-speech.service
services=(
    brltty.path
    NetworkManager.service
    stormux-audio-setup.service
)

for service in "${services[@]}"; do
    echo "Enabling $service..."
    if systemctl enable "$service"; then
        echo "  $service: OK"
    else
        echo "  $service: FAILED"
    fi
done

echo "Airootfs customization complete"

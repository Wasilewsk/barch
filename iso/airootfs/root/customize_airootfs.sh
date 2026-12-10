#!/usr/bin/env bash
# Runs inside the built live system, as root, before the ISO is written.
# It makes the live system start the installer by itself.
set -Eeuo pipefail

# Network, so the installer can reach the Arch mirrors.
systemctl enable NetworkManager
systemctl enable lightdm
systemctl set-default graphical.target

# The live session is the root user, with the installer on the screen.
cat > /etc/lightdm/lightdm.conf <<'CONF'
[Seat:*]
autologin-user=root
autologin-user-timeout=0
autologin-session=mate
user-session=mate
CONF

install -d -m 755 /root/.config/autostart

cat > /root/.config/autostart/barch-installer.desktop <<'ENTRY'
[Desktop Entry]
Type=Application
Name=Install barch
Comment=Install barch on this computer
Exec=/usr/local/bin/barch-installer
Terminal=false
X-GNOME-Autostart-enabled=true
ENTRY

# The screen reader speaks from the first moment, so a blind user can start.
cat > /root/.config/autostart/orca.desktop <<'ENTRY'
[Desktop Entry]
Type=Application
Name=Orca
Exec=orca --replace
Terminal=false
X-GNOME-Autostart-enabled=true
ENTRY

# Say what this screen is, so the first thing a user hears makes sense.
if command -v espeak-ng >/dev/null; then
    cat > /root/.config/autostart/barch-welcome.desktop <<'ENTRY'
[Desktop Entry]
Type=Application
Name=barch welcome
Exec=espeak-ng -s 150 "Welcome to barch. The installer is open."
Terminal=false
X-GNOME-Autostart-enabled=true
ENTRY
fi

# a11y must be on for the accessibility bus, or Orca finds nothing to read.
install -d -m 755 /etc/xdg/autostart
cat > /etc/xdg/autostart/barch-a11y.desktop <<'ENTRY'
[Desktop Entry]
Type=Application
Name=barch accessibility
Exec=sh -c 'gsettings set org.gnome.desktop.interface toolkit-accessibility true || true'
Terminal=false
ENTRY

# Keep the installer and the store where the GUI and the engine look for them.
ln -sf /usr/share/barch/installer/barch-install /usr/local/bin/barch-install
ln -sf /usr/share/barch/store/barch-store.py /usr/local/bin/barch-store

# The installer needs no password on the live system: it is root already.
install -d -m 750 /etc/sudoers.d
printf 'root ALL=(ALL:ALL) NOPASSWD: ALL\n' > /etc/sudoers.d/10-live
chmod 440 /etc/sudoers.d/10-live

# Beeps and bells are no use to a blind user who has not set up sound yet.
sed -i 's/^#\?bell-style.*/bell-style none/' /etc/inputrc 2>/dev/null || true

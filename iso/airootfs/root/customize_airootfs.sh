#!/usr/bin/env bash
# Runs inside the built live system, as root, before the ISO is written.
# It makes the live system speak, and start the installer by itself.
#
# Most of what is here follows the Stormux live ISO, which speaks on real
# hardware and in virtual machines. Where Stormux has a proven file or unit,
# barch copies it instead of inventing one.
set -Eeuo pipefail

# From Stormux: systemd-firstboot asks questions on the console before the
# desktop comes up. A blind user cannot read them, and the boot stops there.
# Masked, it never runs. systemd makes the machine id by itself.
systemctl mask systemd-firstboot.service 2>/dev/null || true

# From Stormux: the live system uses NetworkManager, not systemd-networkd.
# Disabled while the image is built, so no unit fails at boot.
systemctl disable systemd-networkd.service systemd-networkd.socket 2>/dev/null || true

printf 'barch-live\n' > /etc/hostname
printf '127.0.1.1\tbarch-live.localdomain\tbarch-live\n' >> /etc/hosts

# Create the system users while the image is built. Then a boot does not
# depend on systemd-sysusers, and every unit has its user: systemd-resolve,
# systemd-timesync, polkitd and the rest.
systemd-sysusers
echo "==> accounts in the live system: $(wc -l < /etc/passwd), groups: $(wc -l < /etc/group)"
id polkitd || true
id systemd-resolve || true
id systemd-timesync || true

# Network, so the installer can reach the Arch mirrors.
systemctl enable NetworkManager

# No display manager. LightDM shows a login screen with a password field,
# and a blind user cannot use that screen. The Stormux live system has no
# display manager either: it logs in on a console and starts the desktop
# from there. barch does the same.
systemctl set-default multi-user.target
rm -f /etc/systemd/system/display-manager.service

# Sound first, then the screen reader, the same order Stormux uses. A muted
# sound card and no screen reader sound the same, so the mixer is unmuted
# before anything tries to talk.
systemctl enable barch-audio-setup.service

# The console screen reader on tty1. It speaks from early boot, and it keeps
# speaking when the desktop does not start.
systemctl enable fenrirscreenreader

# The troubleshooting boot entry asks for this. It speaks with espeak-ng
# alone, so it works even when Fenrir and the desktop both fail.
systemctl enable barch-announce.service

# Orca in the desktop is a user program, and it talks through the user socket
# of speech-dispatcher. No package enables that socket.
systemctl --global enable speech-dispatcher.socket 2>/dev/null || true

# A known password for the consoles that do not log in by themselves, tty3
# and up. The live system has nothing to protect.
echo 'root:barch' | chpasswd

# The live desktop starts on tty2, from the console login. There is no
# password on tty2, the same way Stormux logs in.
cat > /root/.bash_profile <<'PROFILE'
# The live desktop runs on tty2, where the console logs in as root.
# tty1 stays a plain console with Fenrir, so a blind user always has a voice.
if [ "$(tty)" = "/dev/tty2" ] && [ -z "${DISPLAY:-}" ]; then
    exec startx /root/.xinitrc
fi
PROFILE

cat > /root/.xinitrc <<'ENTRY'
#!/bin/sh
# Start the MATE desktop for the live session. Orca and the installer start
# from /root/.config/autostart.
exec dbus-run-session -- mate-session
ENTRY
chmod 755 /root/.xinitrc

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

cat > /root/.config/autostart/orca.desktop <<'ENTRY'
[Desktop Entry]
Type=Application
Name=Orca
Exec=orca --replace
Terminal=false
X-GNOME-Autostart-enabled=true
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

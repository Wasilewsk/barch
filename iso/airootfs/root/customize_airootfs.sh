#!/usr/bin/env bash
# Runs inside the built live system, as root, before the ISO is written.
# It makes the live system speak, and start the installer by itself.
set -Eeuo pipefail

# A machine id stops systemd-firstboot from taking over the first boot with
# a text prompt. Without it, a blind user lands on a question with no speech.
systemd-machine-id-setup
systemctl mask systemd-firstboot.service 2>/dev/null || true
printf 'barch-live\n' > /etc/hostname
printf '127.0.1.1\tbarch-live.localdomain\tbarch-live\n' >> /etc/hosts

# Network, so the installer can reach the Arch mirrors.
systemctl enable NetworkManager

# Create the system users now, while the image is built. Then a boot does not
# depend on systemd-sysusers, and every unit has its user: systemd-network,
# systemd-resolve, systemd-timesync, and so on.
systemd-sysusers
echo "==> system users for the units:"
id systemd-network || true
id systemd-resolve || true
id systemd-timesync || true
echo "==> accounts in the live system: $(wc -l < /etc/passwd), groups: $(wc -l < /etc/group)"
id lightdm || true
id polkitd || true

# systemd-resolved is not used on the live system: NetworkManager writes
# /etc/resolv.conf. When resolved cannot start, systemd starts it again and
# again, and the console fills with the same three lines. That is the text
# that flashes on the screen. Masked, those lines go away.
# systemctl cannot mask a unit in a chroot with no systemd running, so make
# the mask by hand: a unit linked to /dev/null can never start.
for unit in systemd-resolved.service systemd-resolved-varlink.socket \
            systemd-resolved-monitor.socket; do
    systemctl disable "$unit" 2>/dev/null || true
    rm -f "/etc/systemd/system/$unit"
    ln -sfn /dev/null "/etc/systemd/system/$unit"
done
# A link that a package left in a want directory would still try a start.
rm -f /etc/systemd/system/*.wants/systemd-resolved.service \
      /etc/systemd/system/*.wants/systemd-resolved-varlink.socket \
      /etc/systemd/system/*.wants/systemd-resolved-monitor.socket
echo "==> systemd-resolved is masked:"
ls -l /etc/systemd/system/systemd-resolved.service
# /etc/resolv.conf belongs to the build machine at this point, and to
# NetworkManager on the live system. Leave it alone.
systemctl enable lightdm
systemctl set-default graphical.target

# A server for speech, so Orca and Fenrir both have a voice, even as root.
# speech-dispatcherd is the system-wide server that Fenrir uses as root.
# The user socket is what Orca uses, and no package enables it by default.
systemctl enable speech-dispatcherd 2>/dev/null || true
systemctl --global enable speech-dispatcher.socket 2>/dev/null || true
systemctl --global enable speech-dispatcher.service 2>/dev/null || true

# The console screen reader. It speaks from early boot, and it keeps speaking
# when the desktop does not start.
systemctl enable fenrirscreenreader

# The troubleshooting boot entry asks for this. It speaks with espeak-ng
# alone, so it works even when Fenrir and the desktop both fail.
systemctl enable barch-announce.service

# The live session is the root user, with no password. A blind user cannot
# read a login prompt, and cannot check a password they type unseen.
passwd -d root 2>/dev/null || true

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

cat > /root/.config/autostart/orca.desktop <<'ENTRY'
[Desktop Entry]
Type=Application
Name=Orca
Exec=orca --replace
Terminal=false
X-GNOME-Autostart-enabled=true
ENTRY

# a11y must be on for the accessibility bus, or Orca finds nothing to read.
install -d -m 755 /etc/xdg/autostart
cat > /etc/xdg/autostart/barch-a11y.desktop <<'ENTRY'
[Desktop Entry]
Type=Application
Name=barch accessibility
Exec=sh -c 'gsettings set org.gnome.desktop.interface toolkit-accessibility true || true'
Terminal=false
ENTRY

# Set the mixer to a level you can hear, before anything tries to talk.
cat > /usr/local/bin/barch-sound <<'ENTRY'
#!/bin/sh
# Set the sound card for the live system. Silence of a muted card is the
# same as no screen reader, so this runs at boot.
alsactl init >/dev/null 2>&1 || true
for card in /proc/asound/card*/; do
  [ -d "$card" ] || continue
  id=$(basename "$card" | sed 's/card//')
  amixer -c "$id" sset Master 80% unmute >/dev/null 2>&1 || true
  amixer -c "$id" sset Speaker 80% unmute >/dev/null 2>&1 || true
  amixer -c "$id" sset PCM 80% unmute >/dev/null 2>&1 || true
  amixer -c "$id" sset Headphone 80% unmute >/dev/null 2>&1 || true
done
speaker-test -t sine -f 440 -l 1 >/dev/null 2>&1 || true
ENTRY
chmod 755 /usr/local/bin/barch-sound
chmod 755 /usr/local/bin/barch-say
chmod 755 /usr/local/bin/barch-announce

cat > /etc/systemd/system/barch-sound.service <<'ENTRY'
[Unit]
Description=barch: set the sound card for speech
After=alsa-restore.service

[Service]
Type=oneshot
ExecStart=/usr/local/bin/barch-sound

[Install]
WantedBy=multi-user.target
ENTRY
systemctl enable barch-sound.service

# Keep the installer and the store where the GUI and the engine look for them.
ln -sf /usr/share/barch/installer/barch-install /usr/local/bin/barch-install
ln -sf /usr/share/barch/store/barch-store.py /usr/local/bin/barch-store

# The installer needs no password on the live system: it is root already.
install -d -m 750 /etc/sudoers.d
printf 'root ALL=(ALL:ALL) NOPASSWD: ALL\n' > /etc/sudoers.d/10-live
chmod 440 /etc/sudoers.d/10-live

# Beeps and bells are no use to a blind user who has not set up sound yet.
sed -i 's/^#\?bell-style.*/bell-style none/' /etc/inputrc 2>/dev/null || true

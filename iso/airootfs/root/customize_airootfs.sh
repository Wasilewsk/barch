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

# Speech goes straight to the sound card, through ALSA.
#
# A live system is root on a text console. It has no desktop session, so there
# is no PipeWire or PulseAudio server of its own. Speech Dispatcher speaks
# through PulseAudio unless the config says otherwise, and with no server to
# talk to it is silent. GRML and TalkingArch, the live systems that speak, talk
# to ALSA the same way. Fenrir's own sounds use ALSA too.
#
# The settings go at the end of the file. Speech Dispatcher reads the file in
# order and keeps the last value of each setting, so an added line is only
# safe at the end.
if ! grep -q 'barch: speak through ALSA' /etc/speech-dispatcher/speechd.conf; then
    {
        printf '\n'
        printf '# barch: speak through ALSA\n'
        printf '# No sound server on the live system. This is the line that makes\n'
        printf '# the console talk.\n'
        printf 'AudioOutputMethod "alsa"\n'
        printf 'AudioALSADevice "default"\n'
        # One fixed socket, in a directory systemd makes for the daemon. Left
        # to itself, the daemon looks in the runtime directory of a user
        # session, and Fenrir looks somewhere else. Then Fenrir runs, but it
        # has no voice. The Fenrir unit carries the same address.
        printf 'CommunicationMethod "unix_socket"\n'
        printf 'SocketPath "/run/speech-dispatcher/speechd.sock"\n'
        # The Arch package ships no AddModule line, so name the one module that
        # is installed with espeak-ng, the synthesizer every barch image carries.
        if ! grep -qE '^AddModule "espeak-ng"' /etc/speech-dispatcher/speechd.conf; then
            printf 'AddModule "espeak-ng" "sd_espeak-ng" "espeak-ng.conf"\n'
        fi
        printf 'DefaultModule espeak-ng\n'
    } >> /etc/speech-dispatcher/speechd.conf
fi

# Fenrir's sound icons take the same road, so they work without a sound server.
sed -i 's/^driver = "pulse"$/driver = "alsa"/' \
    /etc/fenrirscreenreader/settings/settings.toml 2>/dev/null || true

# Fenrir reads the keyboard through /dev/uinput when it starts. The device
# exists only when the kernel module is loaded, so it is loaded at every boot.
printf 'uinput\n' > /etc/modules-load.d/uinput.conf

# The console screen reader on tty1. It speaks from early boot, and it keeps
# speaking when the desktop does not start.
systemctl enable fenrirscreenreader

# Fenrir asks for speech-dispatcherd, and that is the daemon that turns text
# into sound. It is also the daemon Orca talks to in the desktop.
systemctl enable speech-dispatcherd 2>/dev/null || true

# A short sound test at every boot, spoken with espeak-ng alone. Fenrir needs
# a daemon and the desktop needs more; this needs only the sound card. It runs
# before Fenrir, so a working card is heard even when Fenrir fails.
systemctl enable barch-announce.service

# A spoken check report, 25 seconds after boot. It says whether the talking
# server, the console reader and the desktop are running, restarts a part that
# failed, and speaks the reader's error line. The user cannot read a log, so
# the system says its state out loud.
systemctl enable barch-doctor.service

# The desktop reader in the live system is a root program too, so it uses the
# same system daemon and the same socket. A second, user daemon would want the
# same path, fail, and leave Orca without a voice. Nothing to enable here.

# A known password for the consoles that do not log in by themselves, tty3
# and up. The live system has nothing to protect.
echo 'root:barch' | chpasswd

# The live desktop starts on tty2, from the console login. There is no
# password on tty2, the same way Stormux logs in. tty2 must start at boot:
# without this line the console on tty2 never runs, no login shell starts, and
# the desktop waits until someone types startx by hand.
systemctl enable getty@tty2.service
cat > /root/.bash_profile <<'PROFILE'
# The live desktop runs on tty2, where the console logs in as root.
# tty1 stays a plain console with Fenrir, so a blind user always has a voice.
# The desktop starter speaks its result, so a silent screen is never a mystery.
export PATH="/usr/local/bin:/usr/bin:/bin"
if [ "$(tty 2>/dev/null)" = "/dev/tty2" ] && [ -z "${DISPLAY:-}" ]; then
    exec /usr/local/bin/barch-desktop
fi
PROFILE

cat > /root/.xinitrc <<'ENTRY'
#!/bin/sh
# Start the MATE desktop for the live session. Orca and the installer start
# from /root/.config/autostart. Without dbus-run-session the session still
# starts, so a missing helper is not a black screen.
if command -v dbus-run-session >/dev/null 2>&1; then
    exec dbus-run-session -- mate-session
fi
exec mate-session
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

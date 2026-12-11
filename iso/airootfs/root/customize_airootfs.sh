#!/usr/bin/env bash
# Runs inside the built live system, as root, before the ISO is written.
# It makes the console speak, and it puts the installer where a user can run it.
#
# There is no desktop in the live system. The desktop never started by itself
# on the machines it was tried on, and a desktop that does not start takes the
# screen reader with it. The console and Fenrir are the interface.
set -Eeuo pipefail

# The Stormux repository holds Fenrir. pacman checks the signature of its
# database, so the key has to be in the live system's keyring as well. The
# build adds it to the keyring mkarchiso copies; this adds it again, so a live
# system built another way can still use the repository.
if [ -f /usr/share/stormux/stormux_repo.pub ]; then
    pacman-key --add /usr/share/stormux/stormux_repo.pub >/dev/null 2>&1 || true
    pacman-key --lsign-key 52ADA49000F1FF0456F8AEEFB4CDE1CD56EF8E82 >/dev/null 2>&1 || true
fi

# From Stormux: systemd-firstboot asks questions on the console before anything
# else runs. A blind user cannot read them, and the boot stops there.
systemctl mask systemd-firstboot.service 2>/dev/null || true

# From Stormux: the live system uses NetworkManager, not systemd-networkd.
systemctl disable systemd-networkd.service systemd-networkd.socket 2>/dev/null || true

printf 'barch-live\n' > /etc/hostname
printf '127.0.1.1\tbarch-live.localdomain\tbarch-live\n' >> /etc/hosts

# Create the system users while the image is built, so a boot does not depend
# on systemd-sysusers for its users.
systemd-sysusers
echo "==> accounts in the live system: $(wc -l < /etc/passwd), groups: $(wc -l < /etc/group)"

# Network, so the installer can reach the Arch mirrors.
systemctl enable NetworkManager

# The console is the system. No display manager, no login screen with a
# password field.
systemctl set-default multi-user.target
rm -f /etc/systemd/system/display-manager.service

# Sound first, then the screen reader: a muted card and a missing reader sound
# the same.
systemctl enable barch-audio-setup.service

# Speech Dispatcher speaks straight to the sound card, through ALSA.
#
# The live system is root on a text console, with no user session, so it has no
# PipeWire or PulseAudio server of its own. Left to itself Speech Dispatcher
# looks for one, finds none, and says nothing.
#
# The settings go at the end of the file: Speech Dispatcher keeps the last
# value of each setting.
if ! grep -q 'barch: speak through ALSA' /etc/speech-dispatcher/speechd.conf; then
    {
        printf '\n'
        printf '# barch: speak through ALSA\n'
        printf 'AudioOutputMethod "alsa"\n'
        printf 'AudioALSADevice "default"\n'
        # One fixed socket, in a directory systemd makes for the daemon. Left
        # to itself the daemon listens in a user runtime directory and Fenrir
        # looks somewhere else, so Fenrir runs with no voice.
        printf 'CommunicationMethod "unix_socket"\n'
        printf 'SocketPath "/run/speech-dispatcher/speechd.sock"\n'
        # The Arch package ships every AddModule line commented out, and a
        # daemon with no module says nothing.
        if ! grep -qE '^AddModule "espeak-ng"' /etc/speech-dispatcher/speechd.conf; then
            printf 'AddModule "espeak-ng" "sd_espeak-ng" "espeak-ng.conf"\n'
        fi
        printf 'DefaultModule espeak-ng\n'
    } >> /etc/speech-dispatcher/speechd.conf
fi

# Fenrir's own sounds take the same road.
sed -i 's/^driver = "pulse"$/driver = "alsa"/' \
    /etc/fenrirscreenreader/settings/settings.toml 2>/dev/null || true

# Fenrir reads the keyboard through /dev/uinput. The device exists only when
# the module is loaded, so it is loaded at every boot.
printf 'uinput\n' > /etc/modules-load.d/uinput.conf

# speakup_soft is the kernel side of the fallback reader. Loaded at boot, so
# barch-voice has only to start espeakup.
printf 'speakup_soft\n' > /etc/modules-load.d/speakup.conf
systemctl disable espeakup.service 2>/dev/null || true

systemctl enable fenrirscreenreader
systemctl enable speech-dispatcherd 2>/dev/null || true

# A short sound test at every boot, spoken with espeak-ng alone. It needs only
# the sound card, so a working card is heard even when Fenrir fails.
systemctl enable barch-announce.service

# A spoken check report 25 seconds after boot. It runs the voice test first:
# speech-dispatcher says a sentence, so the user hears a reader that really
# talks. When it stays silent, the console gets the kernel reader (speakup and
# espeak-ng) instead, and the user still has a voice. The report then says what
# runs, speaks the reader error, and says how to start the installer.
#
# The installed system has its own barch-voice.service, written by the
# installer. On the live system the report calls the same script, so the two
# voices never overlap.
systemctl enable barch-doctor.service

# A known password on the consoles that do not log in by themselves, tty3 and
# up. The live system has nothing to protect.
echo 'root:barch' | chpasswd

# The Stormux key, so the live system can install from the Stormux repository.
install -d -m 755 /usr/share/stormux
if [ -f /root/stormux_repo.pub ]; then
    install -m 644 /root/stormux_repo.pub /usr/share/stormux/stormux_repo.pub
    rm -f /root/stormux_repo.pub
fi

# The installer and the store, where the console looks for them.
ln -sf /usr/share/barch/installer/barch-install /usr/local/bin/barch-install
ln -sf /usr/share/barch/installer/barch-installer /usr/local/bin/barch-installer
ln -sf /usr/share/barch/store/barch-store.py /usr/local/bin/barch-store

# The installer is root already on the live system.
install -d -m 750 /etc/sudoers.d
printf 'root ALL=(ALL:ALL) NOPASSWD: ALL\n' > /etc/sudoers.d/10-live
chmod 440 /etc/sudoers.d/10-live

# A bell is no use to a blind user who has not set up sound yet.
sed -i 's/^#\?bell-style.*/bell-style none/' /etc/inputrc 2>/dev/null || true

# dialog, the installer's screen: the arrow keys move between the buttons, not
# only between the lines, and there are no line characters Fenrir must skip.
cat > /etc/profile.d/barch-dialog.sh <<'PROFILE'
export DIALOGOPTS='--no-lines --visit-items'
PROFILE
chmod 644 /etc/profile.d/barch-dialog.sh

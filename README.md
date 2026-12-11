# barch

[![Check](https://github.com/Wasilewsk/barch/actions/workflows/check.yml/badge.svg)](https://github.com/Wasilewsk/barch/actions/workflows/check.yml)
[![ISO](https://github.com/Wasilewsk/barch/actions/workflows/iso.yml/badge.svg)](https://github.com/Wasilewsk/barch/actions/workflows/iso.yml)

barch is an Arch-based Linux distribution for blind and low-vision people.

Download the ISO from the [latest release](https://github.com/Wasilewsk/barch/releases/latest).

barch starts from one idea: **everything is a choice**. The installer asks for
each part of the system and installs only the parts you choose. No part is
forced on you.

## The repositories

| Repository | What it holds |
| --- | --- |
| [barch](https://github.com/Wasilewsk/barch) | This repository: the live ISO, the graphical installer and the install engine. |
| [barch-store](https://github.com/Wasilewsk/barch-store) | The software store and its catalogue of package lists and scripts. |
| [barch-packages](https://github.com/Wasilewsk/barch-packages) | The PKGBUILDs of the barch packages. |
| [barch-repo](https://github.com/Wasilewsk/barch-repo) | The pacman repository. GitHub Actions builds the packages and publishes the database. |

## What you choose in the installer

| Choice | Values | What it does |
| --- | --- | --- |
| Desktop | `gnome`, `mate`, `none` | Installs the desktop, its display manager and its screen reader support. `none` installs a text console only. |
| Screen reader, desktop | `orca`, `linda`, `none` | Orca speaks at once. Linda needs Nix, which the installer adds, and builds on first start (about 20 minutes, several GB). |
| AUR | `yes`, `no` | Installs `yay`, which installs packages from the Arch User Repository (AUR). |
| TeamTalk | `yes`, `no` | Installs the TeamTalk client from the AUR. This choice also turns AUR on. |
| Store | `yes`, `no` | Installs `barch-store`, the software store that installs or runs scripts from the store repository. |
| Disk, user, password | free text | Target disk, host name, user name, password, time zone. |

Some programs are bundled with every barch system. They are not choices:
- `installer/packages/bundled.txt`: a browser, sound, a text editor, archive
tools and a terminal.
- `installer/packages/barch.txt`: Fenrir, the console screen reader. It is on
every system and on the live ISO. Ctrl+Alt+F1 is the text console, where
Fenrir speaks, and it tells you at once whether the sound card works. That
makes it the easiest test and the easiest way to find a fault.
- Orca is on every desktop, next to Fenrir.

## Layout

```
README.md                     this file
build-iso.sh                  builds the live ISO with mkarchiso
iso/                          archiso profile: the live system with the installer
  profiledef.sh
  packages.x86_64             packages of the live system
  pacman.conf                 pacman configuration of the live system
  airootfs/                   files of the live system: autostart, mkinitcpio
installer/
  barch-installer.py          graphical installer (GTK 4)
  barch-install               install engine (bash), reads a plan file
  plan.example                example plan file
  packages/*.txt              package lists, one package per line
  audio/                      sound, speech and PipeWire files for the new system
```

`store/`, `packaging/` and `repo/` are repositories of their own. They are
ignored here. `build-iso.sh` fetches the store when it is not there.

## How the installer works

The graphical installer asks the questions above and writes a plan file. It
then runs `barch-install --plan <file>` and shows the output as text, so a
screen reader reads every line.

`barch-install` needs no GUI and no answers. You can also use it directly:

```sh
sudo barch-install --plan /tmp/barch-plan.txt
```

To check a plan without touching a disk:

```sh
bash installer/barch-install --check --plan installer/plan.example
```

The plan holds these values:

```
BARCH_DISK=/dev/vda           target disk, everything on it is erased
BARCH_CONFIRM_ERASE=yes       the installer refuses to erase without this
BARCH_FIRMWARE=auto           auto, uefi or bios
BARCH_HOSTNAME=barch
BARCH_TIMEZONE=UTC
BARCH_USER=user
BARCH_USER_PASSWORD=secret    write the plan with mode 600
BARCH_DESKTOP=mate            gnome, mate or none
BARCH_SCREENREADER=orca       orca, linda or none (Fenrir is always there)
BARCH_AUR=no
BARCH_TEAMTALK=no
BARCH_STORE=no
```

## Sound and screen readers on an installed system

The live system speaks through ALSA. An installed system is different: it
keeps running, it has a desktop or a console, and a sound server is part of it.

### Who runs the sound server

`barch-install` writes the answer to `/etc/barch/audio-mode` and the server
address to `/etc/barch/audio.env`:

| Choice | `audio-mode` | Sound server | Address in `audio.env` |
| --- | --- | --- | --- |
| `BARCH_DESKTOP=none` | `console` | root, started by `barch-audio-setup.service` and kept by linger | `unix:/run/user/0/pulse/native` |
| `BARCH_DESKTOP=mate` or `gnome` | `desktop` | the user who logs in, with PipeWire | `unix:/tmp/pulse.sock` |

A console system has no user session, and Fenrir reads the text console as
root. So root gets a sound server of its own, started at boot. A desktop
system already has one, in the session of the user. It also opens a second
socket at `/tmp/pulse.sock`, because root cannot reach the user's own socket.
That second socket is the Stormux way, and so is the file that keeps the sound
card awake when you switch to a text console.

### Fenrir

Fenrir reads tty1 to tty6, as root, through `speech-dispatcherd`. That daemon
is enabled on every installed system, and it reads its server address from
`/etc/barch/audio.env`. It also needs the `espeak-ng` module: the Arch package
ships every `AddModule` line commented out, and `barch-install` adds the line.

Files in the new system:

| File | What it does |
| --- | --- |
| `/usr/local/bin/barch-audio` | Unmute the mixer. On a console system, start root's sound server and wait for its socket |
| `/etc/systemd/system/barch-audio-setup.service` | Runs that script at boot |
| `/etc/barch/audio.env` | `PULSE_SERVER` for root programs |
| `/etc/barch/audio-mode` | `console` or `desktop` |
| `/etc/systemd/system/speech-dispatcherd.service.d/10-barch.conf` | Speech starts after sound, and uses `audio.env` |
| `/root/.config/pulse/client.conf` | The same address, for root programs that start by hand |
| `~user/.config/pipewire/pipewire-pulse.conf.d/50-fenrir-console.conf` | The `/tmp/pulse.sock` socket, and a latency fix for speech-dispatcher |
| `~user/.config/wireplumber/main.conf.d/50-fenrir-no-suspend.conf` | Keep the card awake on a text console |

### Orca and PipeWire

Orca talks to a speech-dispatcher of its own user, which talks to the PipeWire
of that user. Every barch system installs `pipewire`, `pipewire-pulse`,
`wireplumber`, `espeak-ng`, `speech-dispatcher` and `alsa-utils`, because
`bundled.txt` lists them. `barch-install` also enables `speech-dispatcher.socket`
for every user, and turns PipeWire's user units on, so the session has a sound
server before Orca starts.

Orca starts by itself through `~user/.config/autostart/orca.desktop`. On a
desktop choice the session also starts by itself: the user goes in the group
`autologin`, and `lightdm.conf` or `gdm/custom.conf` names the user. A login
screen with a password field would leave a blind user without a reader.

To check Orca and PipeWire on an installed system:

```sh
systemctl --user status pipewire pipewire-pulse wireplumber
pactl info                 should name a server
spd-say "test"             speech-dispatcher without Orca
espeak-ng "test"           the synthesizer alone
systemctl status speech-dispatcherd
```

## Build the live ISO

On your own machine, on Arch Linux, as root:

```sh
sudo pacman -S archiso
sudo ./build-iso.sh
```

Or let GitHub build it. Run the **ISO** workflow from the Actions tab, or push
a tag. A tag also makes a release with the ISO in it:

```sh
git tag v0.1.0
git push origin v0.1.0
```

The workflow uses a privileged `archlinux` container, because mkarchiso mounts
the new system and needs the loop devices. Each run takes about 20 minutes.

The live system speaks from boot. The first voice is a short sound test from
`barch-announce`, spoken with `espeak-ng` alone. Then Fenrir, the console
screen reader, speaks on tty1. If the desktop starts, Orca takes over and the
installer opens full screen.

Fenrir talks through speech-dispatcher, and speech-dispatcher talks straight
to the sound card through ALSA. See [How the live system speaks](#how-the-live-system-speaks).

### The four boot menu entries

| Key | Entry | What it starts |
| --- | --- | --- |
| 1 | barch live system | Desktop, Orca, Fenrir, the installer |
| 2 | barch live system with speech | The same, with `accessibility=on` |
| 3 | text console, troubleshooting | No desktop and no Fenrir. Only the `espeak-ng` sound test speaks |
| 4 | desktop without Fenrir | The desktop, but no Fenrir |

Entry 3 is the one to use when the boot repeats the same text, or when you
want to know whether the sound card works. It adds `systemd.unit=multi-user.target`
and `barch.nofenrir`, so no Fenrir and no desktop start. It logs in as root on
tty1 with no password.

The sound test speaks on every boot now, about 20 seconds after power on:
"barch live system. Sound test." If no voice is heard on entry 1 but the test
is heard on entry 3, sound works and the fault is above sound.

A spoken check report follows, 25 seconds after boot: "Check report. Talking
server: running. Console reader: running. Desktop: running." It speaks the
state of the three parts, so a blind user does not have to read a log.

- If the talking server runs, a second, faster voice says "The talking server
  works." That voice comes out of speech-dispatcher, so it proves the server
  and not only its unit.
- If the console reader failed, the report restarts it and then speaks its
  error line, such as a missing socket.
- If the desktop did not start from the tty2 console, the report starts it on
  tty2. The desktop says "The desktop is running. Press control alt f 2."

The desktop starts from `/usr/local/bin/barch-desktop`. That script speaks
when the start begins and when it works or fails, and it writes all X output to
`/var/log/barch-desktop.log`.

### When the live system says nothing

1. Sound. In a virtual machine, turn the sound on: Settings, Audio, Enable
   Audio, and a controller such as Intel HD Audio. A machine with no sound
   card has no speech, with no screen reader.
2. Listen at boot for the sound test: "barch live system. Sound test." It
   needs only the sound card and `espeak-ng`. If you hear it, sound works and
   the fault is above sound: Fenrir, speech-dispatcher or the desktop.
3. If the test is not heard on entry 1, boot entry 3. It leaves out Fenrir and
   the desktop, so only the test can speak.
4. Fenrir speaks in the text console at any time: press Ctrl+Alt+F1.

Fenrir key commands: Insert (or Caps Lock) with F1 reads the screen, Insert+
Up and Insert+Down move by line, Insert+Q quits Fenrir, Insert+F2 passes the
next key to the program.

### Check Fenrir and sound by hand

Do this on boot entry 3, or on any boot after Ctrl+Alt+F2.

1. Type `speaker-test -t sine -f 440 -l 1` and press Enter. You hear one
   tone. No tone means the fault is in sound, not in a screen reader.
2. Type `systemctl --no-pager status speech-dispatcherd`. Read the line that
   starts with `Active:`. `active (running)` is good.
3. Type `systemctl --no-pager status fenrirscreenreader`. Read the same line.
4. Type `systemctl --no-pager --failed`. It lists the units that failed.
5. Type `journalctl -b -p err --no-pager | tail -40` to see the errors of
   this boot.
6. Type `espeak-ng "test"`. This is `espeak-ng` alone, without
   speech-dispatcher. If you hear it, the sound card and `espeak-ng` work.
7. Type `barch-say "test"`. This is speech-dispatcher with the exact socket
   Fenrir uses. If `espeak-ng` is heard and `barch-say` is not, the fault is in
   speech-dispatcher, not in sound.

To send the log back, type:

```sh
journalctl -b --no-pager > /root/barch-boot.log
systemctl --no-pager --failed >> /root/barch-boot.log
```

Then read that file with a phone camera and OCR, or with help. The file is
long, so `tail -60 /root/barch-boot.log` shows the end of the boot, where the
fault usually is.

Fenrir has `StartLimitBurst=3`. After three tries systemd stops it and leaves
a console you can read. A boot that repeats the same text stops by itself.

The live system has no display manager, so there is no login screen and no
password field. tty2 starts at boot and logs in as root with no password, the
same way the Stormux console starts; its login shell runs `startx`, so the
desktop comes up by itself, with no typed command. tty1 stays a text console
with Fenrir: press Ctrl+Alt+F1. If the desktop fails, tty2 stays a text console
and Fenrir reads it, because there is no graphical screen to take it over.

The root password is `barch`. It works on tty3 and up, for a console that
does not log in by itself.

### How the live system speaks

The chain is short, and every link is a file in this repository:

1. `fenrirscreenreader.service` starts Fenrir on tty1. The package unit wants
   `speech-dispatcherd.service`, and the barch drop-in keeps that line. An
   earlier drop-in cleared it, and Fenrir had no voice at all.
2. `speech-dispatcherd` turns text into sound with the `espeak-ng` module. The
   Arch package ships every `AddModule` line commented out, and a daemon with
   no module says nothing. `customize_airootfs.sh` adds
   `AddModule "espeak-ng" "sd_espeak-ng" "espeak-ng.conf"` and
   `DefaultModule espeak-ng`.
3. Sound goes to ALSA, not to a sound server: `AudioOutputMethod "alsa"`. A
   live system is root on a text console, with no user session, so it has no
   PipeWire or PulseAudio server of its own. GRML and TalkingArch, the live
   systems that speak, also send `espeak` straight to ALSA.
4. Server and client meet at one socket:
   `SocketPath "/run/speech-dispatcher/speechd.sock"` in `speechd.conf`, a
   `RuntimeDirectory=speech-dispatcher` in the daemon unit, and
   `SPEECHD_ADDRESS=unix_socket:/run/speech-dispatcher/speechd.sock` in the
   Fenrir unit. Without the address Fenrir looks in the runtime directory of a
   user session, finds nothing, and runs with no voice while the daemon runs
   fine. `barch-say` uses the same address, so a test by hand tests the same
   road.

Fenrir's own sound icons use ALSA too (`driver = "alsa"`). Orca uses the same
speech-dispatcher and the same module, so the desktop has the same three files
behind it.

### What comes from Stormux

Stormux is an Arch-based distro for blind users. It is an installed console
system, not a live system, so barch copies its proven files and speaks the way
live systems do:

| File | What it does |
| --- | --- |
| `etc/environment` | Turns on the accessibility bus for every program, so Orca has something to read |
| `etc/sysctl.d/20-quiet-printk.conf` | Keeps the kernel quiet, instead of a `quiet` word on each boot entry |
| `etc/vconsole.conf` | `us_alt` keymap |
| `getty@tty1.service.d/autologin.conf` | The same agetty line Stormux uses: root on tty1, no password |
| No display manager | The desktop starts from the tty2 console, so there is no password screen. Stormux has no display manager either |
| `barch-audio-setup.service` | Unmute the mixer at 70% before any reader tries to talk. The live system has no sound server, so this is the only sound setup |
| `fenrirscreenreader.service.d/10-barch.conf` | Fenrir waits for sound, and keeps the package's `Wants=speech-dispatcherd.service` |
| `speech-dispatcherd.service.d/10-barch.conf` | Speech starts after the sound card is ready and unmuted |
| Masked `systemd-firstboot.service` | No text questions before the desktop |
| Disabled `systemd-networkd` | NetworkManager is the network on the live system |
| No account files in the profile | The packages provide complete `passwd`, `group`, `shadow` and `gshadow` |

Not copied from Stormux:

- Braille (`brltty`). barch does not ship it yet.
- The VM guest tools (`virtualbox-guest-utils-nox`, `open-vm-tools`).
- Their live user `stormux`, who logs in on tty2. barch runs the live session
  as root, because the installer is root already.
- The Stormux repository key and their own speech-engine choice.

I have not built this ISO here. It was written on Windows, where archiso does
not run. `bash -n`, `shellcheck` and `py_compile` pass. Build it and read the
output.

## Install barch packages

`barch-packages` holds three packages: `barch-installer`, `barch-store` and
`fenrir`, the console screen reader.
GitHub Actions builds them into the `barch-repo` repository. Add it to a barch
system, or to any Arch system:

```
[barch]
SigLevel = Optional TrustAll
Server = https://wasilewsk.github.io/barch-repo/x86_64
```

Then:

```sh
sudo pacman -Sy barch-installer barch-store
```

The `barch-repo` workflow runs on every push, and every week, so a package
change reaches the repository within a week, or at once with a manual run.

## Linda

Linda is a screen reader for Linux. It needs Nix and PipeWire, and it builds
on first start. On a Wayland session it also needs the `linda-keyd` helper,
which the installer gets from Linda's releases. The installer writes an
autostart entry for Linda in the new user's session.

Project: <https://github.com/Mudb0y/linda>

## The store

The store lives in its own repository: <https://github.com/Wasilewsk/barch-store>.
Set another repository URL with `BARCH_STORE_REPO`. With no network, the store
uses the copy in `/usr/share/barch-store`.

```
barch-store list             show every item
barch-store info ID          show one item
barch-store install ID       install packages, or run a script
barch-store run ID           print the script, ask, then run it
barch-store update           fetch the catalogue from the repository
```

An item is a package list or a script. A script is shown before it runs.
Nothing runs without a yes.

## Licences

barch is free software, under the GNU General Public License, version 3 or
later. Linda is GPL-2.0-or-later. Arch packages keep their own licences.

# barch

[![Check](https://github.com/Wasilewsk/barch/actions/workflows/check.yml/badge.svg)](https://github.com/Wasilewsk/barch/actions/workflows/check.yml)
[![ISO](https://github.com/Wasilewsk/barch/actions/workflows/iso.yml/badge.svg)](https://github.com/Wasilewsk/barch/actions/workflows/iso.yml)

barch is an Arch-based Linux distribution for blind and low-vision people.

Download the ISO from the [latest release](https://github.com/Wasilewsk/barch/releases/latest).

barch starts from one idea: **everything is a choice**. The installer asks for
each part of the system and installs only the parts you choose.

barch has a talking text console and no desktop. The desktop was removed on
purpose: it did not start by itself on the machines it was tried on, and when
it does not start there is no screen reader at all. The console and Fenrir
always work, and they say what they are doing.

## The repositories

| Repository | What it holds |
| --- | --- |
| [barch](https://github.com/Wasilewsk/barch) | This repository: the live ISO, the installer and its interface. |
| [barch-store](https://github.com/Wasilewsk/barch-store) | The software store and its catalogue. |
| [barch-packages](https://github.com/Wasilewsk/barch-packages) | The PKGBUILDs of the barch packages. |
| [barch-repo](https://github.com/Wasilewsk/barch-repo) | The pacman repository. GitHub Actions builds and publishes it. |

Fenrir, the console screen reader, is **not** built here. barch installs the
`fenrir` package from the [Stormux repository](https://packages.stormux.org),
which Stormux builds and tests.

## The live system

The live system is a text console:

1. `barch-announce` says "barch live system. Sound test." with `espeak-ng`
   alone, about 20 seconds after power on.
2. Fenrir starts on tty1, logs in as root with no password, and reads the
   console.
3. `barch-doctor` runs the voice test and then speaks a check report about 25
   seconds after boot.

Type `barch-installer` and press Enter to install.

### The voice test, and the second reader

Fenrir talks through speech-dispatcher, and that chain has four parts: the
sound card, the daemon, the socket and Fenrir. If one part is missing, the
console is silent.

So 20 seconds after boot, `barch-voice` asks speech-dispatcher to say "Fenrir
is talking." If the user hears that sentence, the chain works.

If nobody hears it, the script restarts the daemon and the reader once, and
tests again. If it is still silent, it stops Fenrir and starts the kernel
reader instead: **speakup** with `espeakup`. That reader needs no daemon and
no socket, so it talks when the rest does not. It says out loud: "Fenrir is
silent. The built-in console reader is on now."

speakup keys: Insert+Enter reads the screen, the arrow keys move by line, and
the number pad does the same.

### The boot menu

| Key | Entry | What it starts |
| --- | --- | --- |
| 1 | barch live system | Fenrir and the console; the installer is one command away |
| 2 | no screen reader, troubleshooting | No Fenrir; only the `espeak-ng` sound test speaks |

Entry 2 is the one to use when the boot repeats the same text, or when you want
to know whether the sound card works. It logs in as root on tty1 as well.

The root password is `barch`. It works on tty2 and up.

### When the live system says nothing

1. Sound. In a virtual machine, turn the sound on: Settings, Audio, Enable
   Audio, and a controller such as Intel HD Audio. A machine with no sound card
   has no speech, with no screen reader.
2. Listen for the sound test. It needs only the card and `espeak-ng`. If you
   hear it, sound works and the fault is above sound.
3. If the test is not heard on entry 1, boot entry 2: only the test can speak
   there.
4. Check by hand:
   `speaker-test -t sine -f 440 -l 1`, then `espeak-ng "test"`, then
   `barch-say "test"`, then `systemctl --no-pager status fenrirscreenreader`.

Fenrir key commands: Insert (or Caps Lock) with F1 reads the screen, Insert+Up
and Insert+Down move by line, Insert+Q quits Fenrir.

### How the console speaks

1. `fenrirscreenreader.service` starts Fenrir on tty1. The Stormux package
   wants `speech-dispatcherd.service`.
2. `speech-dispatcherd` turns text into sound with the `espeak-ng` module. The
   Arch package ships every `AddModule` line commented out, and a daemon with
   no module says nothing. `customize_airootfs.sh` adds
   `AddModule "espeak-ng" "sd_espeak-ng" "espeak-ng.conf"` and
   `DefaultModule espeak-ng`.
3. Sound goes to ALSA, not to a sound server: `AudioOutputMethod "alsa"`. A
   live system is root on a text console with no user session, so it has no
   PipeWire or PulseAudio server of its own.
4. Server and client meet at one socket:
   `SocketPath "/run/speech-dispatcher/speechd.sock"` in `speechd.conf`, a
   `RuntimeDirectory=speech-dispatcher` in the daemon unit, and
   `SPEECHD_ADDRESS=unix_socket:/run/speech-dispatcher/speechd.sock` in the
   Fenrir unit. `barch-say` uses the same address, so a test by hand tests the
   same road.

## The installer

The installer is Stormux's install code, with barch's questions in front of it.
A copy of the Stormux installer is in `installer/stormux/install-stormux`, so
the two can be compared. barch's version asks nothing: it reads a plan file.

The interface is `dialog`: full-screen text windows with menus, check lists,
text fields and a progress box. There is no GTK window, because there is no
desktop to draw one.

**The installer speaks every screen itself.** It does not trust the reader to
do it. At the start it asks speech-dispatcher to say one sentence. If that
works, every screen is also spoken through speech-dispatcher, in the same
voice as Fenrir. If it does not work, the installer speaks with `espeak-ng`
and starts the kernel reader, so the console can be read with the keyboard
too. A user who is about to erase a disk always hears the question.

| File | What it does |
| --- | --- |
| `installer/barch-installer` | The full-screen interface. Asks the questions, speaks them, writes the plan. |
| `installer/barch-install` | The engine. Reads the plan, changes the disk, installs. |
| `installer/plan.example` | An example plan. |
| `installer/packages/*.txt` | The package lists. |
| `installer/stormux/` | The Stormux installer and its ISO files, unchanged, for reference. |

### What the installer asks

| Question | Values |
| --- | --- |
| Disk | every disk the machine has |
| Partition layout | `single` (system and files together) or `separate_home` (system, then files) |
| Host name, time zone | free text |
| User name, user password, root password | free text |
| AUR | `yes`, `no` installs `yay` |
| TeamTalk | `yes`, `no`; this also turns AUR on |
| Store | `yes`, `no` installs `barch-store` |
| SSH server | `yes`, `no` |

Fenrir is not a question. It is on every barch system, because a blind user
must hear the system from the first boot.

### What the engine does

It is the Stormux order of work: preflight checks, `parted` layout, `mkfs`,
mount at `/mnt`, one `pacstrap`, one `arch-chroot`, then systemd-boot on UEFI
or GRUB on BIOS, then unmount.

Sound and speech in the new system are the Stormux way: PipeWire for the user,
a second socket at `/tmp/pulse.sock` for root, root's sound server kept alive
by linger, and Speech Dispatcher on one fixed socket. A console system has no
user session, and Fenrir reads the console as root.

You can run the engine without the interface:

```sh
sudo barch-install --plan /tmp/barch-plan.txt
bash installer/barch-install --check --plan installer/plan.example
```

The plan holds these values:

```
BARCH_DISK=/dev/vda            target disk, everything on it is erased
BARCH_LAYOUT=single            single or separate_home
BARCH_CONFIRM_ERASE=yes        the engine refuses to erase without this
BARCH_HOSTNAME=barch
BARCH_TIMEZONE=UTC
BARCH_USER=user
BARCH_USER_PASSWORD=secret     write the plan with mode 600
BARCH_ROOT_PASSWORD=secret
BARCH_AUR=no
BARCH_TEAMTALK=no
BARCH_STORE=no
BARCH_SSH=no
```

The install log is `/var/log/barch-install.log`.

## What comes from Stormux

| File or step | What it does |
| --- | --- |
| `fenrir` package | The console screen reader, from the Stormux repository |
| The install steps | Layouts, `pacstrap` list, chroot configuration, boot loader |
| `etc/environment` | Turns on the accessibility bus for every program |
| PipeWire files in `/etc/skel` | The `/tmp/pulse.sock` socket and a latency fix |
| The root `client.conf` | Root programs use the same sound server as the user |
| No display manager | The console logs in by itself, so there is no password screen |

Not copied from Stormux: braille (`brltty`), their live user `stormux`, their
speech engine choice (barch uses `espeak-ng`), and their desktop (I38).

## Build the live ISO

On Arch Linux, as root:

```sh
sudo pacman -S archiso
sudo ./build-iso.sh
```

Or let GitHub build it. Run the **ISO** workflow, or push a tag:

```sh
git tag v0.2.0
git push origin v0.2.0
```

A build takes about 11 minutes. The ISO needs the network: Fenrir comes from
the Stormux repository.

## Install barch packages

`barch-packages` holds `barch-installer` and `barch-store`. GitHub Actions
builds them into the `barch-repo` repository. Add it to a barch system, or to
any Arch system:

```
[barch]
SigLevel = Optional TrustAll
Server = https://wasilewsk.github.io/barch-repo/x86_64
```

## The store

The store lives in its own repository:
<https://github.com/Wasilewsk/barch-store>.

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
later. Arch packages keep their own licences. The Stormux installer and its
files keep the Stormux licence, GPL-3.0-or-later.

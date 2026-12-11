#!/usr/bin/env bash
# shellcheck disable=SC2034

iso_name="stormux"
iso_label="STORMUX_X64"
iso_publisher="Stormux <https://stormux.org>"
iso_application="Stormux Accessible Linux Live/Install DVD"
iso_version="$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y.%m.%d)"
install_dir="stormux"
buildmodes=('iso')
bootmodes=('bios.syslinux'
           'uefi.systemd-boot')
arch="x86_64"
pacman_conf="pacman.conf"
airootfs_image_type="squashfs"
airootfs_image_tool_options=('-comp' 'xz' '-Xbcj' 'x86' '-b' '1M' '-Xdict-size' '1M')
bootstrap_tarball_compression=('zstd' '-c' '-T0' '--auto-threads=logical' '--long' '-19')
file_permissions=(
  ["/etc/shadow"]="0:0:400"
  ["/root"]="0:0:750"
  ["/root/customize_airootfs.sh"]="0:0:755"
  ["/root/.gnupg"]="0:0:700"
  ["/root/.config"]="0:0:700"
  ["/usr/local/bin/livecd-sound"]="0:0:755"
  ["/usr/local/bin/configure-stormux"]="0:0:755"
  ["/usr/local/bin/install-stormux"]="0:0:755"
  ["/usr/local/lib/stormux/select-speech-module"]="0:0:755"
  ["/usr/local/bin/stormux-setup.sh"]="0:0:755"
  ["/usr/local/bin/init-pipewire-sound.sh"]="0:0:755"
  ["/usr/share/fenrirscreenreader/scripts/ssh-login-monitor.sh"]="0:0:755"
  ["/etc/stormux-assist"]="0:0:755"
  ["/etc/stormux-assist/client.conf"]="0:0:644"
  ["/etc/udev/rules.d/99-brltty.rules"]="0:0:644"
  ["/home/stormux"]="1000:1000:755"
)

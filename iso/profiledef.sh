#!/usr/bin/env bash
# Profile of the barch live system. archiso reads this file.
# The live system carries the installer; it is not the installed system.

iso_name="barch"
iso_label="BARCH_$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y%m)"
iso_publisher="barch <https://github.com/Wasilewsk/barch>"
iso_application="barch live system and installer"
iso_version="$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y.%m.%d)"
install_dir="arch"
buildmodes=('iso')
bootmodes=('bios.syslinux' 'uefi.systemd-boot')
arch="x86_64"
pacman_conf="pacman.conf"
airootfs_image_type="squashfs"
airootfs_image_tool_options=('-comp' 'xz' '-Xbcj' 'x86' '-b' '1M' '-Xdict-size' '1M')
file_permissions=(
  # The account files come from the packages, complete with every system user.
  # The profile does not ship its own: a short one would remove the users that
  # the system needs, and systemd-sysusers would fail at boot.
  ["/root"]="0:0:750"
  # The key of the Stormux repository, which holds Fenrir. customize_airootfs
  # moves it to /usr/share/stormux and imports it.
  ["/root/stormux_repo.pub"]="0:0:644"
  ["/root/customize_airootfs.sh"]="0:0:755"
  ["/root/.automated_script.sh"]="0:0:755"
  ["/usr/local/bin/barch-audio"]="0:0:755"
  ["/usr/local/bin/barch-announce"]="0:0:755"
  ["/usr/local/bin/barch-say"]="0:0:755"
  ["/usr/local/bin/barch-doctor"]="0:0:755"
  ["/usr/local/bin/barch-voice"]="0:0:755"
  ["/usr/share/barch/installer/barch-install"]="0:0:755"
  ["/usr/share/barch/installer/barch-installer"]="0:0:755"
  ["/usr/share/barch/store/barch-store.py"]="0:0:755"
  ["/usr/share/barch/store/scripts"]="0:0:755"
)

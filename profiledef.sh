#!/usr/bin/env bash

iso_name="zenarch"
iso_label="ZENARCH_$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y%m)"
iso_publisher="ZenArch <https://github.com/rrattes/ZenArch>"
iso_application="ZenArch Linux - Arch-based distribution"
iso_version="$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y.%m.%d)"
install_dir="arch"
buildmodes=('iso')
bootmodes=('uefi-x64.systemd-boot.esp')
arch="x86_64"
pacman_conf="pacman.conf"
airootfs_image_type="squashfs"
airootfs_image_tool_options=('-comp' 'xz' '-Xbcj' 'x86' '-b' '1M' '-Xdict-size' '1M')
bootstrap_tarball_compression=('zstd' '-c' '-T0' '--auto-threads=logical' '--long' '-19')
file_permissions=(
  ["/etc/shadow"]="0:0:400"
  ["/root"]="0:0:750"
  ["/root/zenarch-install.sh"]="0:0:755"
  ["/root/.config/autostart/zenarch-installer.desktop"]="0:0:644"
  ["/usr/local/bin/zenarch-install"]="0:0:755"
)

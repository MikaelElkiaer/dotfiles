cmd() {
  # set ssh private key chmod
  chmod 700 "$(arg:file)"

  # reset user faillock status
  faillock --user "$(arg:user)" --reset

  # grub update, upgrade, kernel
  sudo grub-install /dev/sda && sudo grub-mkconfig -o /boot/grub/grub.cfg

  # list terminal colors
  for i in {0..16}; do printf "\x1b[38;5;%smcolour%s\n" "${i}" "${i}"; done

  # generate random characters - useful for passwords
  openssl rand -base64 15 | xargs echo -n

  # generate random UUID (GUID)
  cat /proc/sys/kernel/random/uuid

  # storage usage - inodes
  df -hi

  # find high counts of inodes
  sudo find . -xdev -type f | cut -d "/" -f 2 | sort | uniq -c | sort -n

  # Get current time as ISO-8601 UTC
  date -u +%Y-%m-%dT%H:%M:%S.%NZ

  # Trim trailing blank lines from all files
  find . -type f -exec sed -i -e :a -e '/^\n*$/{$d;N;ba' -e '}' {} +
}

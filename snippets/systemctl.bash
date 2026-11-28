cmd() {
  # Import environment for systemd user services
  systemctl --user import-environment DBUS_SESSION_BUS_ADDRESS PATH
}

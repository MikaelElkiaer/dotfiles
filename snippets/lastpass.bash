cmd() {
  # Log in to lastpass
  lpass login --trust "$(arg:username)"
}

arg:username() {
  cat ~/.lpass/username
}

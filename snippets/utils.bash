cmd:utilities() {
  # Internet speed test via fast.com
  docker run --rm myoung34/fast-cli ./node_modules/.bin/fast -u

  # Internet speed test via speedtest.net
  docker run --rm moutten/speedtest-cli --accept-gdpr

  # Base64 encode without padding
  echo -n "$(arg:clipboard)" | base64 --wrap=0

  # Strip ANSI escape sequences
  sed 's/\x1b\[[0-9;]*[a-zA-Z]//g'

  # Log into Bitwarden CLI
  export BW_SESSION=$(bw unlock --raw)
}

# Paste from clipboard
arg:clipboard() {
  xsel -o -b
}

# Find file in current dir
arg:file() {
  fzf
}

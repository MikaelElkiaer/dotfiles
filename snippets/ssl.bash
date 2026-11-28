cmd() {
  # Inspect certificate
  openssl x509 -in "$(arg:file)" -text -noout

  # Hash with sha256 and base64 encode
  echo -n "$(arg:clipboard)" | openssl dgst -binary -sha256 | openssl base64

  # Convert p7b
  openssl pkcs7 -outform PEM -in "$(arg:file)" -print_certs

  # Convert p7b - DER format
  openssl pkcs7 -inform DER -outform PEM -in "$(arg:file)" -print_certs
}

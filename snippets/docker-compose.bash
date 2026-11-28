cmd() {
  # Clean hard
  docker compose down --remove-orphans --timeout 0 --volumes
}

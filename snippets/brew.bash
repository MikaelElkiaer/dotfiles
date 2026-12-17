cmd() {
  # Upgrade Homebrew installations - with GitHub token for private repositories
  {
    HOMEBREW_GITHUB_API_TOKEN=$(gh auth token)
    export HOMEBREW_GITHUB_API_TOKEN
    brew update && brew upgrade
  }
}

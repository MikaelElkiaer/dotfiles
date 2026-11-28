cmd() {
  # Interactive rebase
  git rebase -i "$(arg:commit-fzf)"

  # Interactive fixup
  git commit --fixup="$(arg:commit-fzf)"

  # Interactive revert
  git revert "$(arg:commit-fzf)"

  # Switch branch
  git switch "$(arg:branch-fzf)"

  # See logs - including deleted
  git log --all --full-history -- "$(arg:read)"

  # Populate gitignore file from from GitHub template
  gibo dump "$(arg:gibo-list-fzf)" > .gitignore
}

# Select commit from log
arg:commit-fzf() {
  git flog --all \
		| fzf --ansi --bind 'ctrl-p:toggle-preview' --preview-window=':hidden' \
      --preview "echo {} | grep -oEi '[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]?' | xargs -r git show" \
		| grep -oEi '[0-9a-f]{7,8}' \
		| head -1
}

arg:branch-fzf() {
  git branch | fzf
}

arg:gibo-list-fzf() {
  gibo list | fzf
}

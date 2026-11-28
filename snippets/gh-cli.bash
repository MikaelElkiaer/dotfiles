cmd:github-cli() {
  # View issue
  gh issue view --comments "$(arg:issue)"

  # Rebase all dependabot PRs
  gh pr list --json number,author --jq '. | map(select(.author.login=="app/dependabot")) | .[].number' | while read -r PR; do gh pr comment $PR --body '@dependabot rebase'; done

  # See commit status
  gh api /repos/{owner}/{repo}/commits/"$(arg:ref)"/status
}

arg:issue() {
  gh issue list | yank -g '^[a-f0-9]+'
}

arg:ref() {
  git show-ref | fzf | awk '{print $1}'
}

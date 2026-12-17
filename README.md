# dotfiles-bootstrap

Public bootstrap for my private dotfiles in Foreman devcontainers. Holds no
secrets.

Foreman clones a dotfiles repo with the environment's own GitHub token, which
can't read a private repo on a personal account. So Foreman clones this repo
instead and runs `install.sh`, which:

1. writes a git credential helper that answers with `PERSONAL_GITHUB_TOKEN`
   (a Foreman user secret: a fine-grained token with Contents access to the
   private `dotfiles` and `vault` repos only),
2. clones the private dotfiles to `~/.dotfiles` with it (or pulls if they're
   already there), setting that helper in the repo's own git config,
3. runs `~/.dotfiles/script/setup`.

## Foreman Settings

- Dotfiles repository: `https://github.com/pokepoke81/dotfiles-bootstrap`
- Clone to: `~/.dotfiles-bootstrap` (not `~/.dotfiles`, where the real
  dotfiles go)
- Install command: leave empty (`install.sh` is found automatically)
- User secret: `PERSONAL_GITHUB_TOKEN`

Foreman runs dotfiles once per container. In an existing environment, run
`~/.dotfiles-bootstrap/install.sh` by hand.

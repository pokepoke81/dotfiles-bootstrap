#!/usr/bin/env bash
#
# Bootstrap for Foreman (and any other headless devcontainer): clones the
# private dotfiles repo and runs its script/setup.
#
# Why this exists: Foreman clones the dotfiles repo set in its Settings with
# git's normal credentials, and in an environment those come from Foreman's
# credential helper, whose token reaches only the environment's own repo. A
# private repo on a personal account can't be cloned that way. This repo is
# public and holds no secrets; Foreman clones it, runs this script, and the
# script clones the private dotfiles with PERSONAL_GITHUB_TOKEN, a Foreman
# user secret.
#
# Settings (environment, all optional except the token):
#
#   PERSONAL_GITHUB_TOKEN  fine-grained token with Contents access to the
#                          dotfiles and vault repos only. Foreman user secret.
#   DOTFILES_REPO          GitHub owner/name       (pokepoke81/dotfiles)
#   DOTFILES_DIR           where to clone it       (~/.dotfiles)
#   DOTFILES_REMOTE_URL    overrides the clone URL (tests)

set -eu

DOTFILES_REPO="${DOTFILES_REPO:-pokepoke81/dotfiles}"
DOTFILES_DIR="${DOTFILES_DIR:-$HOME/.dotfiles}"
DOTFILES_REMOTE_URL="${DOTFILES_REMOTE_URL:-https://github.com/$DOTFILES_REPO.git}"
HELPER="$HOME/.local/bin/git-credential-personal"

say() { printf '  [ .. ] %s\n' "$*"; }
fail() { printf '  [FAIL] %s\n' "$*" >&2; exit 1; }

here=$(cd "$(dirname "$0")" && pwd -P)
target=$(mkdir -p "$DOTFILES_DIR" && cd "$DOTFILES_DIR" && pwd -P)
[ "$here" != "$target" ] ||
  fail "this bootstrap was cloned into $DOTFILES_DIR, where the real dotfiles go. In Foreman Settings, set the dotfiles \"Clone to\" path to ~/.dotfiles-bootstrap."

# Foreman delivers secrets in /run/foreman/secrets.env, which login shells
# source; load it in case this runs without one.
if [ -z "${PERSONAL_GITHUB_TOKEN:-}" ] && [ -r /run/foreman/secrets.env ]; then
  # shellcheck source=/dev/null
  . /run/foreman/secrets.env
fi
[ -n "${PERSONAL_GITHUB_TOKEN:-}" ] ||
  fail "PERSONAL_GITHUB_TOKEN isn't set. Add it as a Foreman user secret, then run $here/install.sh"

# A credential helper that answers for github.com with the personal token,
# reading it at use time so a rotated secret works without re-running this.
mkdir -p "$HOME/.local/bin"
cat > "$HELPER" <<'EOF'
#!/bin/sh
# git credential helper for personal repos (written by dotfiles-bootstrap).
[ "${1:-}" = "get" ] || { cat >/dev/null; exit 0; }
host=
while IFS='=' read -r key value; do
  [ -z "$key" ] && break
  [ "$key" = host ] && host=$value
done
[ "$host" = github.com ] || exit 0
if [ -z "${PERSONAL_GITHUB_TOKEN:-}" ] && [ -r /run/foreman/secrets.env ]; then
  . /run/foreman/secrets.env
fi
[ -n "${PERSONAL_GITHUB_TOKEN:-}" ] || exit 0
printf 'username=x-access-token\npassword=%s\n' "$PERSONAL_GITHUB_TOKEN"
EOF
chmod 0755 "$HELPER"

# Foreman's /etc/gitconfig gives github.com its own helper. An empty value
# resets that list, so these repos use only the personal one.
use_personal_helper() {
  git -C "$1" config --unset-all credential.https://github.com.helper 2>/dev/null || true
  git -C "$1" config --add credential.https://github.com.helper ''
  git -C "$1" config --add credential.https://github.com.helper "$HELPER"
}

if [ -d "$DOTFILES_DIR/.git" ]; then
  say "Updating $DOTFILES_DIR"
  use_personal_helper "$DOTFILES_DIR"
  git -C "$DOTFILES_DIR" pull -q --ff-only ||
    say "Couldn't fast-forward $DOTFILES_DIR; running setup with what's there"
else
  [ -z "$(ls -A "$DOTFILES_DIR" 2>/dev/null)" ] ||
    fail "$DOTFILES_DIR exists, isn't empty and isn't a git repo; move it and run again"
  say "Cloning $DOTFILES_REPO into $DOTFILES_DIR"
  git -c credential.https://github.com.helper= \
      -c "credential.https://github.com.helper=$HELPER" \
      clone -q "$DOTFILES_REMOTE_URL" "$DOTFILES_DIR" ||
    fail "Clone failed: check that PERSONAL_GITHUB_TOKEN can read $DOTFILES_REPO"
  use_personal_helper "$DOTFILES_DIR"
fi

say "Running $DOTFILES_DIR/script/setup"
exec "$DOTFILES_DIR/script/setup"

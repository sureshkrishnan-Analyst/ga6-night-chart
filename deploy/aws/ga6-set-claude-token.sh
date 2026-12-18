#!/usr/bin/env bash
# Install a fresh Claude login token (output of `claude setup-token`) for the watcher.
# Run on YOUR LAPTOP:
#   GA6_HOST=ubuntu@<server-ip> GA6_KEY=~/.ssh/<key>.pem REPO=<owner>/<name> bash deploy/aws/ga6-set-claude-token.sh
# Leave GA6_HOST empty for "Actions only" (then only the GitHub secret is updated).
# The token is read hidden, tested BEFORE anything changes, then written to:
#   - the server's ~/ga6-night-chart.env (and the service is restarted), if GA6_HOST is set
#   - the GitHub secret CLAUDE_CODE_OAUTH_TOKEN of $REPO (Actions backup)
# It never appears on screen, in a command line, or in a file outside those two places.
set -euo pipefail
HOST="${GA6_HOST:-}"; KEY="${GA6_KEY:-$HOME/.ssh/id_rsa}"; REPO="${REPO:?set REPO=owner/name}"
read -rsp "Paste the token from 'claude setup-token' (input hidden), then Enter: " T || true; echo
T="$(printf '%s' "$T" | tr -d ' \r\n"'"'"'')"
[[ "$T" == sk-ant-oat* ]] || { echo "That is not a Claude login token (sk-ant-oat...). Nothing changed."; exit 1; }

if [ -n "$HOST" ]; then
  printf '%s' "$T" | ssh -i "$KEY" "$HOST" 'umask 077; T=$(cat); E=~/ga6-night-chart.env
    BIN=$(grep "^CLAUDE_BIN=" $E | cut -d= -f2-); BIN=${BIN:-$HOME/.local/bin/claude}
    D=$(mktemp -d); out=$(cd $D && CLAUDE_CODE_OAUTH_TOKEN=$T HOME=$D timeout 120 $BIN -p "Reply with exactly the word CLAUDE-OK" --output-format text 2>&1 || true); rm -rf $D
    case "$out" in *CLAUDE-OK*) echo "token works";; *) echo "Claude rejected this token: ${out:0:120}"; echo "Nothing changed."; exit 1;; esac
    grep -v "^CLAUDE_CODE_OAUTH_TOKEN=" $E > $E.new; printf "CLAUDE_CODE_OAUTH_TOKEN=%s\n" "$T" >> $E.new; mv $E.new $E; chmod 600 $E
    grep -q "^CLAUDE_BIN=" $E || printf "CLAUDE_BIN=%s\n" "$BIN" >> $E
    sudo systemctl restart ga6-watch; sleep 15; echo "ga6-watch: $(systemctl is-active ga6-watch)"'
else
  command -v claude >/dev/null || { echo "Install the Claude Code CLI to test the token: npm i -g @anthropic-ai/claude-code"; exit 1; }
  D=$(mktemp -d); out=$(cd "$D" && CLAUDE_CODE_OAUTH_TOKEN="$T" HOME="$D" timeout 120 claude -p "Reply with exactly the word CLAUDE-OK" --output-format text 2>&1 || true); rm -rf "$D"
  case "$out" in *CLAUDE-OK*) echo "token works";; *) echo "Claude rejected this token: ${out:0:120}. Nothing changed."; exit 1;; esac
fi

printf '%s' "$T" | gh secret set CLAUDE_CODE_OAUTH_TOKEN --repo "$REPO" && echo "updated GitHub secret CLAUDE_CODE_OAUTH_TOKEN"
unset T
echo "Done. The running Actions backup keeps the old value until its next run (restart it: AGENTS.md section 6)."

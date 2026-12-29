#!/usr/bin/env bash
# Remove claude-gpt. Sign-ins and the separate Claude Code config are kept.
set -euo pipefail

base="${HOME:?}/.local/share/claude-gpt"
launcher="$HOME/.local/bin/claude-gpt"
for dir in "$base/accounts"/*/; do
    if [[ -d $dir && -x $launcher ]]; then "$launcher" --stop --account "$(basename "$dir")"; fi
done
rm -f -- "$launcher" "$HOME/.config/systemd/user/claude-gpt@.service" "$base/bin/"cli-proxy-api* "$base/bin/LICENSE"
rm -rf -- "$base/bin/gpt-speed"
systemctl --user daemon-reload 2>/dev/null || true
for rc in "$HOME/.bashrc" "$HOME/.zshrc"; do
    if grep -qs '^# >>> claude-gpt >>>$' "$rc"; then
        sed -i --follow-symlinks '/^# >>> claude-gpt >>>$/,/^# <<< claude-gpt <<<$/d' "$rc"
    fi
done

cat <<DONE
Removed claude-gpt. These were kept; delete them yourself if you no longer want them:
  $base        sign-ins
  $HOME/.claude-openai        Claude Code history and settings for GPT sessions
DONE

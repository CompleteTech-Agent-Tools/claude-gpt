#!/usr/bin/env bash
# Install claude-gpt for the current user. Safe to run again: accounts and settings are kept.
set -euo pipefail

proxy_version=8.1.40
declare -A proxy_sha256=(
    [amd64]=12f37b25f34401284bb98c6848a96abd817fe54c2df86f698b80ba0e4e485d62
    [aarch64]=024383924a96de212417c578734c7b293a310a34a586b6360958e31139d3d088
)

usage() {
    cat <<'USAGE'
Usage: ./install.sh [--shell-function]

  --shell-function   also add a small function to ~/.bashrc (or ~/.zshrc), so
                     `claude --openai` works. Plain `claude` is passed through.
USAGE
}
die() { printf 'install: %s\n' "$*" >&2; exit 1; }

shell_function=''
while (($#)); do
    case $1 in
        --shell-function) shell_function=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
    esac
done

[[ $(uname -s) == Linux ]] || die "only Linux is supported"
case $(uname -m) in
    x86_64) arch=amd64 ;;
    aarch64|arm64) arch=aarch64 ;;
    *) die "unsupported processor: $(uname -m)" ;;
esac
for tool in claude curl jq openssl sha256sum tar; do
    command -v "$tool" >/dev/null || die "$tool is required"
done

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
base="${HOME:?}/.local/share/claude-gpt"
config="$HOME/.claude-openai"
source_config="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"

# 1. Gateway: CLIProxyAPI, pinned and checked against the checksum above.
install -d -m 700 "$base" "$base/bin" "$base/accounts"
binary="cli-proxy-api-$proxy_version"
if [[ ! -x $base/bin/$binary ]]; then
    tmp=$(mktemp -d)
    trap 'rm -rf -- "${tmp:?}"' EXIT
    archive="CLIProxyAPI_${proxy_version}_linux_${arch}.tar.gz"
    echo "Downloading CLIProxyAPI $proxy_version ..."
    curl -fsSL -o "$tmp/proxy.tar.gz" \
        "https://github.com/router-for-me/CLIProxyAPI/releases/download/v$proxy_version/$archive"
    echo "${proxy_sha256[$arch]}  $tmp/proxy.tar.gz" | sha256sum --check --quiet || die "checksum mismatch; nothing was installed"
    tar -xzf "$tmp/proxy.tar.gz" -C "$tmp" cli-proxy-api LICENSE
    install -m 755 "$tmp/cli-proxy-api" "$base/bin/$binary"
    install -m 644 "$tmp/LICENSE" "$base/bin/LICENSE"
fi
ln -sfn "$binary" "$base/bin/cli-proxy-api"

# 2. Launcher and on-demand service.
for file in .claude-plugin/plugin.json hooks/hooks.json hooks/register.mjs; do
    install -D -m 644 "$here/speed/$file" "$base/bin/gpt-speed/$file"
done
install -D -m 755 "$here/bin/claude-gpt" "$HOME/.local/bin/claude-gpt"
if systemctl --user show-environment >/dev/null 2>&1; then
    install -D -m 644 "$here/systemd/claude-gpt@.service" "$HOME/.config/systemd/user/claude-gpt@.service"
    systemctl --user daemon-reload
fi

# 3. A separate Claude Code config that shares your instructions, skills and hooks.
if [[ ! -d $config ]]; then
    install -d -m 700 "$config" "$config/skills"
    if [[ -f $source_config/CLAUDE.md ]]; then ln -s "$source_config/CLAUDE.md" "$config/CLAUDE.md"; fi
    for skill in "$source_config"/skills/*/; do
        if [[ -f ${skill}SKILL.md ]]; then ln -s "${skill%/}" "$config/skills/$(basename "$skill")"; fi
    done
    if [[ -f $source_config/settings.json ]]; then
        jq '{model: "opus", hooks, theme, tui} | with_entries(select(.value != null))' \
            "$source_config/settings.json" > "$config/settings.json"
    else
        echo '{"model": "opus"}' > "$config/settings.json"
    fi
    (umask 077; echo '{"hasCompletedOnboarding": true}' > "$config/.claude.json")
fi

# 4. Optional: `claude --openai`.
if [[ $shell_function ]]; then
    case ${SHELL:-} in */zsh) rc="$HOME/.zshrc" ;; *) rc="$HOME/.bashrc" ;; esac
    if ! grep -qs '^# >>> claude-gpt >>>$' "$rc"; then
        if [[ -f $rc ]]; then cp -p "$rc" "$rc.before-claude-gpt"; fi
        cat >> "$rc" <<'RC'

# >>> claude-gpt >>>
# `claude --openai ...` uses OpenAI models; anything else runs Claude Code as usual.
claude() { if [[ ${1:-} == --openai ]]; then claude-gpt "${@:2}"; else command claude "$@"; fi; }
# <<< claude-gpt <<<
RC
        echo "Added the claude function to $rc. Open a new terminal to use it."
    fi
fi

case :$PATH: in *":$HOME/.local/bin:"*) ;; *) echo "Add $HOME/.local/bin to your PATH." ;; esac
echo "Installed. Connect an account with: claude-gpt --login --account you@example.com"

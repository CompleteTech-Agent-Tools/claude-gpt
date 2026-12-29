#!/usr/bin/env bash
# Install into a throwaway home and run the launcher and the real gateway against a fake OpenAI server.
# No account is needed. Set REAL_CLAUDE=1 to also drive the installed Claude Code through it.
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
real_claude=$(command -v claude || true)
real_path=$PATH
cleanup() {
    [[ -x $work/home/.local/bin/claude-gpt ]] && run claude-gpt --stop --account fake@example.com >/dev/null
    [[ ${fake_pid:-} ]] && kill "$fake_pid"
    rm -rf -- "${work:?}"
}
work=$(mktemp -d)
trap cleanup EXIT
pass() { printf 'ok    %s\n' "$1"; }
fail() { printf 'FAIL  %s\n' "$1" >&2; exit 1; }
check() { if [[ $2 == *"$3"* ]]; then pass "$1"; else fail "$1: expected '$3' in: $2"; fi; }
# A clean environment, without the user's systemd session, so nothing touches the real setup.
run() { env -i HOME="$work/home" SHELL=/bin/bash TERM=dumb PATH="$work/home/.local/bin:${stub-$work/stub}:$real_path" "$@"; }

mkdir -p "$work/home/.claude/skills/demo" "$work/stub"
echo '# demo' > "$work/home/.claude/skills/demo/SKILL.md"
echo 'Be kind.' > "$work/home/.claude/CLAUDE.md"
echo '{"theme": "dark", "model": "sonnet", "fastMode": true}' > "$work/home/.claude/settings.json"
echo '# my bashrc' > "$work/home/.bashrc"
before=$(cd "$work/home/.claude" && find . -type f -exec sha256sum {} + | sort)
# A stand-in for Claude Code that prints what it was given.
cat > "$work/stub/claude" <<'STUB'
#!/usr/bin/env bash
if [[ ${1:-} == --plugin-dir ]]; then
    echo "plugin=$2"
    shift 2
fi
echo "args=$* opus=${ANTHROPIC_DEFAULT_OPUS_MODEL:-none} url=${ANTHROPIC_BASE_URL:-none} config=${CLAUDE_CONFIG_DIR:-none}"
echo "custom=${ANTHROPIC_CUSTOM_MODEL_OPTION:-none}"
STUB
chmod +x "$work/stub/claude"

run "$repo/install.sh" --shell-function >/dev/null
run "$repo/install.sh" --shell-function >/dev/null
[[ $(grep -c '>>> claude-gpt >>>' "$work/home/.bashrc") == 1 ]] && pass "installing twice adds the shell function once"
check "settings: theme is shared, fast mode is not" "$(jq -c . "$work/home/.claude-openai/settings.json")" '{"model":"opus","theme":"dark"}'
[[ -f $work/home/.claude-openai/skills/demo/SKILL.md && -f $work/home/.claude-openai/CLAUDE.md ]] && pass "skills and CLAUDE.md are shared"

check "an account that is not signed in is refused" "$(run claude-gpt --account new@example.com 2>&1 || true)" "not signed in"
check "unsafe account names are refused" "$(run claude-gpt --account ../x 2>&1 || true)" "use an email address"

python3 "$repo/tests/fake_openai.py" "$work/port" & fake_pid=$!
for _ in {1..50}; do [[ -s $work/port ]] && break; sleep 0.1; done
account="$work/home/.local/share/claude-gpt/accounts/fake@example.com"
mkdir -p "$account/auth"
port=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
echo "$port" > "$account/port"
echo test-key > "$account/key"
echo '{"type":"codex","email":"fake@example.com","disabled":true}' > "$account/auth/fake.json"
check "an account without Sign in with ChatGPT is refused" "$(run claude-gpt --account fake@example.com 2>&1 || true)" "not signed in"
echo '{"type":"codex","email":"fake@example.com","disabled":true,"use_siwc":true,"siwc":{"client_id":"fake"}}' > "$account/auth/fake.json"
cat > "$account/config.yaml" <<YAML
config-version: 8
server: {host: "127.0.0.1", port: $port}
access: {api-keys: ["test-key"]}
oauth: {auth-dir: "$account/auth"}
api-keys:
  codex:
    - name: fake
      base-url: "http://127.0.0.1:$(cat "$work/port")"
      keys: [{api-key: "fake"}]
      models:
        - {name: "gpt-6.3-astra", alias: "gpt-6.3-astra"}
        - {name: "gpt-6.2-astra", alias: "gpt-6.2-astra"}
        - {name: "gpt-6.2-sol", alias: "gpt-6.2-sol"}
YAML

run claude-gpt --set-default fake@example.com >/dev/null
check "accounts are listed" "$(run claude-gpt --accounts)" "ready (default)"
out=$(run bash -ic 'claude --openai --resume abc' 2>/dev/null)
speed="$work/home/.local/share/claude-gpt/bin/gpt-speed"
check "the launcher loads the GPT speed commands" "$out" "plugin=$speed"
for file in .claude-plugin/plugin.json hooks/hooks.json hooks/register.mjs; do
    cmp "$repo/speed/$file" "$speed/$file"
done
check "the model picker offers GPT-6.2 Astra" "$out" "custom=gpt-6.2-astra"
check "an existing custom model is preserved" "$(run env ANTHROPIC_CUSTOM_MODEL_OPTION=mine claude-gpt)" "custom=mine"
check "claude --openai passes arguments on" "$out" "args=--resume abc"
check "claude --openai selects GPT models" "$out" "opus=gpt-6.3-astra"
check "claude --openai uses the local gateway" "$out" "url=http://127.0.0.1:$port"
check "plain claude is untouched" "$(run bash -ic 'claude --version' 2>/dev/null)" "args=--version opus=none url=none config=none"

reply=$(curl -fsS "http://127.0.0.1:$port/v1/messages" -H 'Authorization: Bearer test-key' -H 'Content-Type: application/json' -d '{
  "model": "gpt-6.3-astra", "max_tokens": 100, "messages": [{"role": "user", "content": "hi"}],
  "tools": [{"name": "Bash", "input_schema": {"type": "object", "properties": {"command": {"type": "string"}}}}]}')
check "the gateway translates tool calls" "$(jq -c '.content[] | select(.type == "tool_use") | [.name, .input.command]' <<<"$reply")" '["Bash","echo hello-from-tool"]'
code=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$port/v1/models")
check "the gateway needs its key" "$code" 401

if [[ ${REAL_CLAUDE:-} && $real_claude ]]; then
    reply=$(stub=$(dirname "$real_claude") run timeout 60 claude-gpt -p "run the test" --allowedTools Bash </dev/null 2>/dev/null)
    check "Claude Code runs a tool through the gateway" "$reply" "tool said: hello-from-tool"

    # Keep all three turns in one Claude process. Only the prompts after the
    # local commands should reach the fake Responses endpoint.
    for model in gpt-6.2-astra gpt-6.2-sol; do
        tiers=$(printf '%s\n' /fast one /ultrafast two /ultrafast three |
            jq -Rc '{type:"user",message:{role:"user",content:.}}' |
            stub=$(dirname "$real_claude") run timeout 60 claude-gpt -p --model "$model" --tools "" \
                --input-format stream-json --output-format stream-json --verbose |
            jq -r 'select(.type == "result") | .result | select(startswith("received "))')
        [[ $tiers == "$(printf 'received %s %s\n' "$model" priority "$model" ultrafast "$model" standard)" ]] ||
            fail "unexpected $model requests: $tiers"
        pass "Claude Code toggles Fast, Ultrafast and Standard on $model"
    done
fi

after=$(cd "$work/home/.claude" && find . -type f -exec sha256sum {} + | sort)
[[ $before == "$after" ]] || fail "the normal Claude config changed"
pass "the normal Claude config is unchanged"
run "$repo/uninstall.sh" >/dev/null
[[ $(cat "$work/home/.bashrc") == '# my bashrc'* && ! -e $work/home/.local/bin/claude-gpt && ! -e $speed && -d $account ]] || fail "uninstall"
grep -q claude-gpt "$work/home/.bashrc" && fail "uninstall left the shell function"
pass "uninstalling removes the tool and keeps sign-ins"

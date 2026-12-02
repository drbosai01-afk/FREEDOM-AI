#!/usr/bin/env bash
set -euo pipefail

state="$HOME/.local/share/openjarvis-codespace"
mkdir -p "$state"
exec 9>"$state/launch.lock"
flock -n 9 || exit 0
exec > >(tee "$state/start.log") 2>&1

revision=9acb08edb8cf6bf20e24682e384f3fb2cfc5e065
source_dir="$state/source"
if [[ ! -d "$source_dir/.git" ]]; then
  git init "$source_dir"
  git -C "$source_dir" remote add origin https://github.com/open-jarvis/OpenJarvis.git
fi
if ! git -C "$source_dir" cat-file -e "$revision^{commit}" 2>/dev/null; then
  git -C "$source_dir" fetch --depth 1 origin "$revision"
fi
git -C "$source_dir" checkout --detach "$revision"

sudo apt-get update -qq
sudo apt-get install -y zstd build-essential pkg-config libssl-dev libsqlite3-dev protobuf-compiler clang cmake
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
export OPENJARVIS_MODEL=qwen3:0.6b
export OPENJARVIS_VITE_PROXY_TARGET=http://127.0.0.1:8000
export __VITE_ADDITIONAL_SERVER_ALLOWED_HOSTS="${CODESPACE_NAME}-5173.${GITHUB_CODESPACES_PORT_FORWARDING_DOMAIN}"
export CARGO_BUILD_JOBS=2 CARGO_PROFILE_DEV_DEBUG=0
bash "$source_dir/scripts/quickstart.sh" &
launcher=$!
trap 'kill "$launcher" 2>/dev/null || true' EXIT
while kill -0 "$launcher" 2>/dev/null; do
  if curl -fsS --max-time 3 http://127.0.0.1:5173/health >/dev/null 2>&1; then
    python3 - <<'PY' || echo 'Проверка ответа не пройдена. Подробности выше.'
import json
import os
import urllib.request

payload = {
    "model": os.environ["OPENJARVIS_MODEL"],
    "messages": [{"role": "user", "content": "Ответь одним словом: привет."}],
    "stream": False,
    "max_tokens": 128,
}
request = urllib.request.Request(
    "http://127.0.0.1:5173/v1/chat/completions",
    data=json.dumps(payload).encode(),
    headers={"Content-Type": "application/json"},
)
with urllib.request.urlopen(request, timeout=180) as response:
    reply = json.load(response)["choices"][0]["message"]["content"].strip()
if not reply:
    raise RuntimeError("Модель вернула пустой ответ")
print("OpenJarvis ответил:", reply, flush=True)
PY
    break
  fi
  sleep 3
done
wait "$launcher"

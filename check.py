# Run with: python3 check.py
import json
import os
import sys
from urllib.error import HTTPError, URLError
from urllib.request import ProxyHandler, Request, build_opener

client = build_opener(ProxyHandler({}))
model = "qwen3:0.6b"


def probe(port, path, *, payload=None, host=None, addr="127.0.0.1"):
    data = json.dumps(payload).encode() if payload is not None else None
    headers = {"Content-Type": "application/json"} if data else {}
    if host:
        headers["Host"] = host
    req = Request(f"http://{addr}:{port}{path}", data=data, headers=headers)
    with client.open(req, timeout=180 if data else 5) as response:
        return response.read(2_000_000).decode()


def check(label, test):
    try:
        detail = test()
        if not detail:
            raise ValueError("неожиданный или пустой ответ")
        print(f"OK {label}: {detail}", flush=True)
        return True
    except (HTTPError, URLError, OSError, ValueError, KeyError, TypeError, IndexError) as exc:
        print(f"СБОЙ {label}: {exc}", flush=True)
        return False


def main():
    name = os.getenv("CODESPACE_NAME")
    domain = os.getenv("GITHUB_CODESPACES_PORT_FORWARDING_DOMAIN", "app.github.dev")
    host = f"{name}-5173.{domain}" if name else None
    messages = [{"role": "user", "content": "/no_think Сколько будет 2 + 3? Ответь одним словом."}]
    payload = {"model": model, "messages": messages, "stream": False, "max_tokens": 128}
    results = [
        check("Ollama 11434", lambda: model if any(
            row.get("name") == model for row in json.loads(probe(11434, "/api/tags"))["models"]
        ) else None),
        check("API 8000", lambda: json.loads(probe(8000, "/health")).get("status")),
        check("Страница 5173 (IPv4)", lambda: "HTML" if "<html" in probe(5173, "/", host=host).lower() else None),
    ]
    if not results[2]:
        check("Страница 5173 (IPv6)", lambda: "HTML" if "<html" in probe(
            5173, "/", host=host, addr="[::1]"
        ).lower() else None)
    port = 5173 if results[2] else 8000
    results.append(check(f"Ответ модели через {port}", lambda: json.loads(
        probe(port, "/v1/chat/completions", payload=payload, host=host if port == 5173 else None)
    )["choices"][0]["message"]["content"].strip()))
    return 0 if all(results) else 1


if __name__ == "__main__":
    sys.exit(main())

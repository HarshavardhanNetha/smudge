#!/usr/bin/env python3
"""Build tech.txt: words people who write about code use, that ordinary word lists miss. One a line.

usage: build-tech.py <dir with p1.json p2.json ...> <output dir>
The files are pages of https://api.stackexchange.com/2.3/tags?site=stackoverflow&order=desc&sort=popular&pagesize=100
"""
import glob, json, os, re, sys
src, out = sys.argv[1], sys.argv[2]
known = {l.split("\t")[0] for l in open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../Sources/SmudgeCore/Resources/lexicon.tsv"))}
# Protocols, commands and everyday code words that aren't tags, or sit far down the list.
HAND = """smtp imap dns tcp udp icmp ssh scp sftp ftps ldap saml totp mfa grep awk sed chmod chown sudo tmux vim nvim emacs nano
etcd cron crontab systemd systemctl journalctl kubectl kube helm istio envoy mutex enum enums struct structs bool str idx tmp ctx
req res args argv kwargs stdin stdout stderr utf ascii uuid uuids sha hmac aes rsa cidr vpc iam rds sqs sns ecs eks ec acl acls
cors csrf xss ssrf regex regexes yaml toml ini env envs dotenv npm pnpm npx yarn vite vitest esbuild rollup eslint tsconfig tsx jsx
mjs cjs ffmpeg ffprobe curl wget psql ngrok grpc protobuf protobufs rag llm llms stt tts asr vad nlp ocr cuda onnx mlx gguf lora
pytorch numpy scipy pandas sklearn jupyter pydantic fastapi uvicorn asyncio pytest mypy ruff poetry conda venv pip pipx uv rustc
cargo clippy tokio serde golang gofmt goroutine goroutines makefile cmake gcc clang llvm lldb gdb dyld dylib xcode xcodebuild
swiftpm swiftui uikit appkit plist codesign notarytool homebrew brew launchd dmg ipa apk aab adb gradle kotlin flutter
redis mongo mongodb mongoose postgres postgresql sqlite mysql mariadb kafka rabbitmq nats celery bullmq prisma drizzle supabase
firebase firestore vercel netlify heroku cloudflare cloudfront terraform ansible pulumi jenkins argocd github gitlab bitbucket
gitignore rebase rebased rebasing monorepo monorepos submodule submodules changelog semver nextjs nuxt svelte vue vuex pinia redux
zustand tailwind shadcn radix webpack babel graphql trpc websocket websockets webhook webhooks oauth jwt jwks openid nonce
localhost hostname subdomain subdomains loopback middleware backend frontend fullstack devops cicd linter linting lint formatter
refactor refactored refactoring typecheck typechecked tokenizer tokenizers embeddings async await callback callbacks noop
stacktrace backtrace segfault malloc printf println iterable iterator memoize memoized debounce debounced throttled idempotent
deserialize serialize serializer parser parsers transpile transpiled polyfill polyfills dropdown navbar sidebar tooltip tooltips
checkbox checkboxes textarea iframe iframes favicon viewport sprite sprites shader shaders webgl codec codecs bitrate
lgtm nit wip xls xlsx pptx docx mockup mockups wireframe wireframes screenshare hotkey hotkeys keybinding keybindings subitem subitems upstash substack substep substeps sublist sublists""".split()
# Real tags, but far more often a slip for "ask", "set" and "get".
SLIPS = set("aks swt gwt".split())
tags = {}
for f in glob.glob(f"{src}/p*.json"):
    for t in json.load(open(f)).get("items", []):
        for part in re.split(r"[-.#+]", t["name"]):
            # Two letters are too easily a slip ("ot", "fo").
            if re.fullmatch("[a-z]{3,20}", part): tags[part] = max(tags.get(part, 0), t["count"])
# Commands and subcommands found on a Mac (git, docker, brew, npm and /usr/bin) that were being changed, such as "mkdir" and "reflog".
# The few that are one slip from an everyday word ("shar") are left out.
COMMANDS = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "commands.txt")).read().split()
words = sorted((set(tags) | set(HAND) | set(COMMANDS)) - known - SLIPS)
open(f"{out}/tech.txt", "w").write("\n".join(words) + "\n")
print(len(words), "words,", len(set(HAND) - known), "by hand")

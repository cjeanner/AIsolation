# AI Agent Sandbox Container

An isolated, rootless container environment built on `node:26-slim` for running
terminal-based AI coding agents safely with True Color (`tmux`) support.

## What's Included

* **AI Agent CLIs & Plugins:** [Goose](https://github.com/aaif-goose/goose), [pi.dev](https://pi.dev), [RTK](https://github.com/rtk-ai/rtk) (telemetry disabled), and the [caveman](https://github.com/JuliusBrussee/caveman) skill.
* **Core Dev & CLI Tools:** `git`, `gh`, `tmux` (pre-configured for 256/True Color and CSI-u extended keys), `vim`, `ripgrep`, `jq`, `yq`, `helm` (with `helm-unittest`), `asciinema`, `rsync`, `openssh-client`, and a Python 3 virtual environment (`/opt/venv` with `pyyaml`, `jinja2`, `lxml`).
* **Optional Heavy Tooling:** Headless `chromium` + fonts (`INSTALL_BROWSER=true`) and `ffmpeg` + `opentimelineio` (`INSTALL_MEDIA=true`).

## Quick Start

### Build

Using the included `Makefile` (defaults to your current host username, UID, and
GID):

```bash
# Full build
make

# Lean headless build (skips Chromium and FFmpeg)
make INSTALL_BROWSER=false INSTALL_MEDIA=false
```

Or directly with `podman` / `docker`:

```bash
podman build \
  --build-arg USERNAME=$(id -un) \
  --build-arg UID=$(id -u) \
  --build-arg GID=$(id -g) \
  -t localhost/agent-sandbox:public .
```

### Run

Mount your project workspace into `~/src` and pass your provider API keys via
environment variables:

```bash
podman run -it --rm \
  --userns=keep-id \
  -v "$(pwd):/home/$(id -un)/src:Z" \
  -e OPENAI_API_KEY \
  -e ANTHROPIC_API_KEY \
  localhost/agent-sandbox:public
```

## Build Arguments

| Argument | Default | Description |
| :--- | :--- | :--- |
| `USERNAME` | `agent` | Unprivileged container user |
| `UID` / `GID` | `1000` | User and group ID inside the container |
| `INSTALL_BROWSER` | `true` | Include Chromium and Liberation/DejaVu fonts |
| `INSTALL_MEDIA` | `true` | Include FFmpeg and OpenTimelineIO |
| `CACHE_BUST` | `0` | Bump to force an update of `pi` packages |

## Extending Locally

To layer custom CA certificates, private model endpoints, or MCP servers
without modifying the base image, build a local overlay image using `FROM
localhost/agent-sandbox:public`.

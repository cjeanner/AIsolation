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

## SSH Agent Forwarding & Advanced Usage

Instead of mounting private SSH keys into the container, forward your host's
`ssh-agent` socket alongside read-only SSH metadata. This allows `git` and
`ssh` inside the sandbox to authenticate without exposing key material to the
agent.

### Wrapper Script (`aisolation`)

Save a helper script (e.g., `~/.local/bin/aisolation`) to wrap `podman run`
with SSH agent forwarding, read-only Git identity, and scoped CLI tokens:

```bash
#!/usr/bin/env bash
set -euo pipefail

# Ensure at least one key is loaded in the host SSH agent
ssh-add -L >/dev/null 2>&1 || ssh-add

exec podman run --rm -it \
  --userns=keep-id \
  --security-opt label=disable \
  -h aisolation \
  -v "${HOME}/src:${HOME}/src" \
  -v "${SSH_AUTH_SOCK}:/run/ssh-auth-sock" \
  -e SSH_AUTH_SOCK=/run/ssh-auth-sock \
  -v "${HOME}/.ssh/config:${HOME}/.ssh/config:ro" \
  -v "${HOME}/.ssh/known_hosts:${HOME}/.ssh/known_hosts:ro" \
  -v "${HOME}/.gitconfig:${HOME}/.gitconfig:ro" \
  -v "${HOME}/.config/git:${HOME}/.config/git:ro" \
  -v "${HOME}/.gitignore:${HOME}/.gitignore:ro" \
  -e GH_TOKEN="$(cat "${HOME}/.config/git/gh_token_agent" 2>/dev/null || true)" \
  -e OPENAI_API_KEY \
  -e ANTHROPIC_API_KEY \
  localhost/agent-sandbox:public "$@"
```

### Why These Flags Matter

* **No Private Keys in the Sandbox:** Only `$SSH_AUTH_SOCK`, `config:ro`, and
  `known_hosts:ro` are mounted—private keys remain strictly on the host.
* **Read-Only Git Identity:** Mounting `~/.gitconfig` and `~/.config/git` as
  `:ro` preserves commit authorship and global ignore patterns without letting
  the container alter host configuration.
* **Least-Privilege GitHub CLI:** Passing a dedicated fine-grained PAT via
  `GH_TOKEN` avoids mounting your full `~/.config/gh` session directory.
* **Consistent Paths:** Mounting `${HOME}/src` to the same path inside the
  container prevents broken symlinks and keeps workspace trust paths aligned.
* **SELinux Compatibility:** `--security-opt label=disable` (or `:z` volume
  suffixes on regular files) allows rootless Podman on SELinux-enforcing hosts
  (such as Fedora) to access the forwarded host `ssh-agent` socket.

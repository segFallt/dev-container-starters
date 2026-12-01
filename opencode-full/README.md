# VS Code Dev Container: OpenCode Full

This folder is a pre-configured VS Code Dev Container for projects that use [OpenCode](https://opencode.ai) (V2). Copy it into your project and you get OpenCode, the Dev Containers CLI, Docker, Python and Node.js without installing anything on your host machine.

The folder is self-contained: it doesn't reference any other starter. It is also standalone: it installs OpenCode from its own Dockerfile and uses no feature from `dev-container-features`, so nothing is pulled from `ghcr.io/segfallt`. Use it when you cannot or do not want to depend on that registry.

---

## Prerequisites

* **Docker** (Docker Desktop on Windows/macOS or Docker Engine on Linux)
* **Visual Studio Code**
* The [Dev Containers](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-containers) extension in VS Code

---

## Getting Started in Dev Container

1. **Copy** the contents of this folder (including the dotfiles `.devcontainer/` and `.gitattributes`) into the root of your project:

   ```bash
   cp -r opencode-full/. [your project directory]/
   cd [your project directory]
   ```
2. **Open** the project folder in VS Code.
3. Press **F1** → **Dev Containers: Reopen in Container**.
4. VS Code builds the image and starts a container with OpenCode ready.
5. Open a terminal (zsh is the default) and run `opencode`.

---

## What's Inside the Container

* **OpenCode**, installed at image build time by `.devcontainer/install-opencode.sh`
* **Docker-in-Docker**, needed by the `docker run` / `docker exec` allow rules below
* **Python 3.12**, used by `scripts/aws-cli-login.sh`
* **Node.js & npm**, used to install the **Dev Containers CLI** (`devcontainer`) on first create
* **zsh** and a `vscode` user (UID/GID 1000)
* Pre-installed VS Code extensions: `ms-azuretools.vscode-docker`, `dbaeumer.vscode-eslint`, `esbenp.prettier-vscode`

| File | Purpose |
|------|---------|
| `.devcontainer/devcontainer.json` | Container definition: base image, features, mounts, VS Code settings |
| `.devcontainer/Dockerfile` | Base image (Debian, `vscode` user) plus the OpenCode install |
| `.devcontainer/install-opencode.sh` | Installs OpenCode; a copy of the `opencode` feature's `install.sh` (see below) |
| `.devcontainer/post-create.sh` | Installs the Dev Containers CLI and adds the `opencoded` alias |
| `AGENTS.md` | Project instructions that OpenCode loads from the workspace root |
| `opencode.jsonc` | OpenCode permission rules |
| `scripts/aws-cli-login.sh` | AWS SSO login for Amazon Bedrock (see below) |
| `scripts/repo-maintenance.sh` | Syncs and cleans the git repos listed in its `REPOS` array |
| `.gitattributes` | Forces LF line endings for `*.sh` so scripts run in the container |

---

## Permission Rules

`opencode.jsonc` asks before shell commands, file edits and web fetches, and lets four commands (`cat`, `find`, `docker run`, `docker exec`) run without a prompt. Rules are ordered and the last matching rule wins:

| Action | Resource | Effect |
|--------|----------|--------|
| `edit` | `*` | ask |
| `webfetch` | `*` | ask |
| `shell` | `*` | ask |
| `shell` | `cat *` | allow |
| `shell` | `find *` | allow |
| `shell` | `docker run *` | allow |
| `shell` | `docker exec *` | allow |

The allow rules match by prefix, so they also cover variants that are not read-only, such as `find . -delete` or `docker run --privileged ...`. Add `ask` or `deny` rules after them if that matters for your project.

Web search, file reads and access outside the workspace keep OpenCode's default (allow). Edit `opencode.jsonc` to fit your project. To check the rules OpenCode actually applies, run `opencode debug agents`.

---

## The `opencoded` Alias

`post-create.sh` adds this alias to `~/.bashrc` and `~/.zshrc`:

```bash
alias opencoded='opencode --auto'
```

`opencoded` starts OpenCode with `--auto`, which auto-approves permission prompts. Use it only when you trust the task and the container. Plain `opencode` keeps the rules above. The script checks for the alias before appending it, so re-running it doesn't add duplicates.

---

## Using Amazon Bedrock

1. Enable the `aws-cli` feature in `.devcontainer/devcontainer.json` (the line is commented out) and rebuild the container.
2. Optionally enable the `~/.aws` mount in the same file so your SSO session survives rebuilds.
3. Set `AWS_PROFILE` (and `AWS_REGION` if you need a different region) at the top of `scripts/aws-cli-login.sh`.
4. In the terminal, **source** the script (don't execute it, or the variables won't reach your shell):

   ```bash
   source scripts/aws-cli-login.sh
   ```
5. Start `opencode`. Amazon Bedrock models are available.

The script runs `aws sso login` when the SSO token is missing or about to expire, exports `AWS_PROFILE` and `AWS_REGION`, and then passes both to OpenCode with `opencode service set env`. That last step is needed because OpenCode's shared server is started by the first `opencode` command and never sees variables exported later in a shell. The script stops a running OpenCode server first (setting the values does that anyway), which ends any OpenCode session open in another terminal. The next `opencode` command starts the server again with the new values.

---

## Persisting OpenCode State

OpenCode keeps its credentials and settings in `~/.local/share/opencode` and `~/.config/opencode`, which are lost when the container is rebuilt. `.devcontainer/devcontainer.json` has two commented-out mounts that keep them in a sibling folder of your project (`../.opencode-home`):

```jsonc
// "source=${localWorkspaceFolder}/../.opencode-home/share,target=/home/vscode/.local/share/opencode,type=bind",
// "source=${localWorkspaceFolder}/../.opencode-home/config,target=/home/vscode/.config/opencode,type=bind"
```

To use them:

1. Create the folders on the host so Docker doesn't create them as root:

   ```bash
   mkdir -p ../.opencode-home/share ../.opencode-home/config
   ```
2. Uncomment the two lines in the `mounts` array (mind the comma between them).
3. Rebuild the container.

The mounts deliberately don't point at your host's own OpenCode directories. That would share the host's credentials and service configuration with the container.

---

## Pinning the OpenCode Version

The Dockerfile installs the latest OpenCode V2 release by default. To pin a version, edit `ARG OPENCODE_VERSION` in `.devcontainer/Dockerfile` (for example `ARG OPENCODE_VERSION=2.4.1`) and rebuild the container.

With `latest`, a normal rebuild reuses the cached image layer and keeps the release you already have. To get a newer one, use **Dev Containers: Rebuild Without Cache and Reopen in Container**, or run `opencode upgrade` inside the container.

---

## Keeping the Install Script Current

`.devcontainer/install-opencode.sh` is a copy of the `opencode` feature's `install.sh` (v1.0.0) from [`dev-container-features`](https://github.com/segfallt/dev-container-features). Fixes made to the feature do not reach this copy on their own.

To check for drift, compare the copy with the feature's script (from a checkout of `dev-container-features`):

```bash
diff <dev-container-features>/src/opencode/install.sh .devcontainer/install-opencode.sh
```

To update, copy the newer `src/opencode/install.sh` over `.devcontainer/install-opencode.sh`. Then change the `(v1.0.0)` named at the start of this section and in the `(feature v1.0.0)` comment above the `COPY` line in `.devcontainer/Dockerfile` to the feature version you copied from, so the two references don't go stale.

---

## Rebuilding the Container

Whenever you update `.devcontainer/Dockerfile` or `.devcontainer/devcontainer.json`:

1. Press **F1** → **Dev Containers: Rebuild and Reopen in Container**.
2. Wait for the build to finish, then you're ready to code.

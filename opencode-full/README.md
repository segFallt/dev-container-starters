# VS Code Dev Container: OpenCode Full

This folder is a pre-configured VS Code Dev Container for projects that use [OpenCode](https://opencode.ai) (V2). Copy it into your project and you get OpenCode, the Dev Containers CLI, Docker, Python and Node.js without installing anything on your host machine.

Docker runs rootless inside the container. The container is not privileged and the `vscode` user has no `sudo`, so Docker no longer hands an agent running in it (including `opencoded`, which auto-approves permission prompts) root on your machine with a single command. That is not the whole picture: an agent can still edit the project's `.devcontainer/` folder, and those edits take effect on your machine the next time you open or rebuild the container. The sections below explain what the setup needs, what risks remain, what to review and when to switch to the privileged alternative.

The folder is self-contained: it doesn't reference any other starter. It is also standalone: it installs OpenCode from its own Dockerfile and uses no feature from `dev-container-features`, so nothing is pulled from `ghcr.io/segfallt`. Use it when you cannot or do not want to depend on that registry.

---

## Prerequisites

* **Docker** (Docker Desktop on Windows/macOS or Docker Engine on Linux). Read [Docker, rootless, risks and the privileged opt-in](#docker-rootless-risks-and-the-privileged-opt-in) first if your Docker runs rootless, uses Docker Desktop's Enhanced Container Isolation or runs on an SELinux-enforcing host.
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
4. VS Code builds the image and starts a container with OpenCode ready. The first build takes a while because it installs Docker and the dev container features.
5. Open a terminal (zsh is the default) and run `opencode`.

---

## What's Inside the Container

* **OpenCode**, installed at image build time by `.devcontainer/install-opencode.sh`
* **Docker** (Docker Engine, CLI, Buildx and Compose), running rootless as the `vscode` user. It is needed by the `docker run` / `docker exec` allow rules below and by the Dev Containers CLI.
* **Python 3**, Debian's own (3.13 on the Debian 13 base), used by `scripts/aws-cli-login.sh`
* **Node.js & npm**, used to install the **Dev Containers CLI** (`devcontainer`) on first create
* **zsh** and a `vscode` user (UID/GID 1000 in the image; the Dev Containers CLI may change it to your host user's UID on Linux)
* Pre-installed VS Code extensions: `ms-azuretools.vscode-docker`, `dbaeumer.vscode-eslint`, `esbenp.prettier-vscode`

| File | Purpose |
|------|---------|
| `.devcontainer/devcontainer.json` | Container definition: features, security settings, mounts, VS Code settings |
| `.devcontainer/seccomp-rootless.json` | Seccomp profile: Docker's default profile plus the syscalls rootless Docker needs |
| `.devcontainer/Dockerfile` | Base image (Debian, `vscode` user) plus rootless Docker and the OpenCode install |
| `.devcontainer/start-docker.sh` | Image entrypoint: starts the rootless Docker daemon, then runs the container's command |
| `.devcontainer/strip-setuid/` | Local dev container feature that removes setuid and setgid bits from the image |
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

The allow rules match by prefix, so they also cover variants that are not read-only, such as `find . -delete` or `docker run -v /:/host ...`. A container started this way runs on the rootless daemon inside the dev container, so it cannot reach more than the dev container itself (`--privileged` only grants privileges inside the rootless user namespace). Add `ask` or `deny` rules after them if that matters for your project.

Web search, file reads and access outside the workspace keep OpenCode's default (allow). Edit `opencode.jsonc` to fit your project. To check the rules OpenCode actually applies, run `opencode debug agents`.

---

## The `opencoded` Alias

`post-create.sh` adds this alias to `~/.bashrc` and `~/.zshrc`:

```bash
alias opencoded='opencode --auto'
```

`opencoded` starts OpenCode with `--auto`, which auto-approves permission prompts. Use it only when you trust the task and the container. Plain `opencode` keeps the rules above. The script checks for the alias before appending it, so re-running it doesn't add duplicates. The rest of this README describes what the container still keeps away from an agent that runs that way.

---

## Docker, Rootless, Risks and the Privileged Opt-In

### How Docker runs here

Docker does not run in privileged mode. A privileged dev container is root-equivalent on the host, so the starter doesn't use the `docker-in-docker` dev container feature, which forces privileged mode. Instead, the Dockerfile installs Docker Engine from Docker's apt repository together with its rootless extras, and the image's entrypoint (`.devcontainer/start-docker.sh`) starts the rootless daemon as the `vscode` user every time the container starts. `DOCKER_HOST` points at its socket, `/home/vscode/.docker-run/docker.sock`, so every process in the container, including OpenCode's shell tool, uses it. `docker run`, `docker exec`, `docker build`, Docker Compose and the Dev Containers CLI work as usual.

Docker only documents rootless Docker inside a container together with `--privileged`, so this setup is outside Docker's documented configurations. It needs these settings, all in `.devcontainer/`:

| Setting | Where | Why |
|---------|-------|-----|
| `--security-opt=seccomp=${localWorkspaceFolder}/.devcontainer/seccomp-rootless.json` | `runArgs` | Docker's default seccomp profile blocks the namespace and mount calls rootless Docker makes. This profile is the default one plus the namespace, mount, hostname and `pivot_root` calls, with `keyctl` refused with `ENOSYS`. See [The seccomp profile](#the-seccomp-profile) |
| `systempaths=unconfined` | `securityOpt` | The daemon needs to mount a `/proc` for its user namespace, which Docker's masked `/proc` paths prevent |
| `apparmor=unconfined` | `securityOpt` | On Debian and Ubuntu hosts, Docker's default AppArmor profile denies `mount`. Hosts without AppArmor ignore it |
| `--device=/dev/net/tun` | `runArgs` | Networking for the inner containers (slirp4netns) |
| Named volume on `/home/vscode/.local/share/docker` | `mounts` | Keeps pulled images across rebuilds and avoids overlay-on-overlay storage, which fails |
| `DOCKER_HOST=unix:///home/vscode/.docker-run/docker.sock` | `containerEnv` | Points the Docker CLI at the rootless daemon. The path is under the home folder so Docker still starts when the Dev Containers CLI changes the `vscode` UID to yours on Linux |
| `newuidmap`/`newgidmap` with file capabilities | `strip-setuid` feature | Debian's setuid build of these fails in a container that is not privileged. File capabilities work |
| `rootlesskit` at `/usr/bin/rootlesskit` | Dockerfile | The path Docker's package installs it to. On Ubuntu 24.04 and later hosts, Ubuntu's AppArmor profile for that path is what lets it create user namespaces. Don't copy or move it |
| Subordinate IDs `vscode:100000:65536` | Dockerfile | The ID range for inner containers. It is the shadow-utils default and the range Docker's own rootless image uses |
| No added capabilities, no `no-new-privileges` | | `no-new-privileges` would also block the file capabilities above |

Because `overrideCommand` is `false`, the Dev Containers CLI keeps the Dockerfile's `ENTRYPOINT` and `CMD`. Don't set it to `true`, or the daemon is not started.

### No sudo

The `vscode` user has no `sudo`, no password and no way to become root, and the image contains no setuid or setgid programs. This is deliberate: with `systempaths=unconfined`, the kernel lets UID 0 inside the container write `/proc/sys/kernel/core_pattern`, `/proc/sys/kernel/modprobe` and `/proc/sysrq-trigger`, and that is root on the host. As UID 1000 the same writes fail with `Permission denied`. So the container is only safe as long as nothing in it can reach UID 0.

To install OS packages, add them to `.devcontainer/Dockerfile` (the `apt-get install` step, as root before `USER vscode`) and rebuild the container (**F1** → **Dev Containers: Rebuild Container**). `npm install -g` works without root, because the `nvm` group that `vscode` belongs to can write to Node.js's install folder.

### The seccomp profile

A seccomp filter is active in the container (`Seccomp: 2` in `/proc/self/status`). `.devcontainer/seccomp-rootless.json` is [Docker's default profile](https://github.com/moby/profiles/blob/main/seccomp/default.json) with two added rules. The first allows these syscalls even without `CAP_SYS_ADMIN`, which the container does not have:

* namespaces: `unshare`, `setns`, and `clone` with namespace flags
* mounts: `mount`, `umount`, `umount2`, `mount_setattr`, `move_mount`, `open_tree`, `fsopen`, `fsconfig`, `fsmount`, `fspick`
* hostnames: `sethostname`, `setdomainname`
* `pivot_root`, which `runc` uses to start the inner containers

The second rule keeps `keyctl` refused but makes it return `ENOSYS` instead of the default `EPERM`. `runc` calls `keyctl` to give each inner container its own session keyring, and it carries on when the call returns `ENOSYS` (keyrings unsupported) but fails the container start on `EPERM`. Nothing else differs from Docker's default profile. `clone3` stays as upstream has it: it returns `ENOSYS` without `CAP_SYS_ADMIN`, and glibc then falls back to `clone`.

These groups stay blocked, as in Docker's default profile:

* `bpf`, `perf_event_open`, `fanotify_init`, `syslog`, `quotactl`, `quotactl_fd`, `lookup_dcookie` and the `lsm_*` calls (allowed upstream only with a capability the container does not have)
* `io_uring_*`, `keyctl` (refused with `ENOSYS`, see above), `add_key`, `request_key` and `userfaultfd` (blocked for every container)

**Pinned upstream commit.** The profile was built from [`seccomp/default.json` at moby/profiles commit `9ee3204f0d0cfa19ca2c6a7b0fcf5a2b353954ae`](https://github.com/moby/profiles/blob/9ee3204f0d0cfa19ca2c6a7b0fcf5a2b353954ae/seccomp/default.json) (2026-11-10). JSON has no comments, so the commit is recorded here. To compare or refresh it, download the file at that commit and run `diff <(jq -S . upstream-default.json) <(jq -S . .devcontainer/seccomp-rootless.json)`: the only differences are the last two entries of `syscalls`, the ones with a `comment`. To move to a newer upstream profile, download it, append those two entries at the end of its `syscalls` array, save the result as `seccomp-rootless.json`, record the new commit here, and rebuild.

**Limits.**

* The profile is passed as a host path (`${localWorkspaceFolder}`), which the Docker client on your machine reads. **Clone Repository in Container Volume** has no `${localWorkspaceFolder}`, so it is not supported with this profile. Open a local folder instead, or use the fallback below.
* Docker Desktop with Enhanced Container Isolation (Sysbox) doesn't support custom seccomp profiles. ECI can't run this setup anyway (see [Hosts that need the privileged opt-in](#hosts-that-need-the-privileged-opt-in)), and ECI users already take the privileged opt-in.

**Fallback: switch the filter off.** If the profile does not work on your host (for example, `docker run` inside the container fails with `operation not permitted` and works again with the filter off, or your Docker rejects the profile path), make two edits in `.devcontainer/devcontainer.json`, then rebuild:

1. Remove the entry `"--security-opt=seccomp=${localWorkspaceFolder}/.devcontainer/seccomp-rootless.json"` from `runArgs`.
2. Add `"seccomp=unconfined"` back to `securityOpt`: `["seccomp=unconfined", "systempaths=unconfined", "apparmor=unconfined"]`.

This widens the kernel attack surface: with no filter, a process in the container can call every syscall the kernel offers, including the blocked groups above. You can then delete `seccomp-rootless.json`.

### The remaining risks

**A kernel bug.** The seccomp filter limits how much of the kernel a process in the container can reach, but the namespace and mount syscalls it allows are the same ones that let a process use unprivileged user namespaces, and inside one it has far more of the kernel (mounts, networking, `/proc`) in reach than a normal container process. A bug in the kernel could let it escape the running container. That route needs an unpatched kernel bug (or a bug in `newuidmap`/`newgidmap`, the only programs with file capabilities), not a single command, but it is not closed. Keep your host's kernel patched.

**Edits to files that your machine acts on.** The whole project folder is mounted read-write at `/workspace`, so an agent in the container can change any file in it, and some of those files are run or read by tools on your machine:

* `.devcontainer/devcontainer.json`: an `initializeCommand` runs on the host, and `"privileged": true`, a `sudoers` entry or a `docker-in-docker` feature takes effect when the container is next created.
* `.devcontainer/seccomp-rootless.json`: your machine's Docker client reads it and applies it when the container is next created, so a changed `defaultAction` or an added rule silently loosens the filter at the next rebuild. Compare it with the pinned upstream file as described in [The seccomp profile](#the-seccomp-profile).
* `.git/hooks/`, `.git/config` and `.git/info/`: git on your machine runs hooks and settings such as `core.fsmonitor`, `core.pager`, `diff.external` and clean filters (set in `.git/config`, applied through `.git/info/attributes`) during routine commands, including `git status` and `git diff`. A source-control diff does not show changes to `.git/`.
* `.vscode/` (tasks and settings): VS Code on your machine reads it when you reopen the folder.
* `opencode.jsonc`, `.opencode/` and `AGENTS.md`: OpenCode reads them wherever you run it in this folder, including on your machine. Beyond a loosened permission rule (for example an `allow` rule for every shell command) or a changed instruction, OpenCode loads JavaScript and TypeScript plugins from `.opencode/plugins/` ([plugins](https://opencode.ai/docs/plugins/)), and `opencode.jsonc` can list plugin packages and local MCP servers that start a command ([MCP servers](https://opencode.ai/docs/mcp-servers/)). Running `opencode` on your machine in this folder can therefore run code the agent planted, without a prompt.

None of that needs a kernel bug. After a session that ran with `opencoded`, and before you reopen or rebuild the container, first read `.git/config` and look at `.git/hooks/` and `.git/info/` directly, for example with `cat` and `ls -la`, and do not run git on your machine in this folder until you have: no set of command-line flags turns off everything in a repository's git configuration that can run a command, and a `textconv` setting there can make `git diff` show nothing for a changed file (`git diff --no-textconv` shows it). Then review `.devcontainer/`, `.vscode/`, `opencode.jsonc`, `.opencode/` and `AGENTS.md` in your source control, and do not run `opencode` on your machine in this folder until you have read `opencode.jsonc` and looked at `.opencode/` (especially `.opencode/plugins/`).

**Unmasked `/proc` and `/sys` paths.** `systempaths=unconfined` removes Docker's default masked and read-only path lists ([`defaults.go` in moby](https://github.com/moby/moby/blob/master/daemon/pkg/oci/defaults.go)):

* masked by default: `/proc/acpi`, `/proc/asound`, `/proc/interrupts`, `/proc/kcore`, `/proc/keys`, `/proc/latency_stats`, `/proc/sched_debug`, `/proc/scsi`, `/proc/timer_list`, `/proc/timer_stats`, `/sys/devices/virtual/powercap`, `/sys/firmware` and each CPU's `/sys/devices/system/cpu/cpu*/thermal_throttle`;
* read-only by default: `/proc/bus`, `/proc/fs`, `/proc/irq`, `/proc/sys` and `/proc/sysrq-trigger`.

Whether the `vscode` user can read a masked path depends on the kernel. On a 7.0 kernel, `/proc/interrupts`, `/proc/keys` and `/proc/latency_stats` are readable by every user, so the `vscode` user can read them now. Others, such as `/proc/kcore` and `/proc/timer_list`, are readable by root only, and some listed paths don't exist on newer kernels (`/proc/sched_debug` is gone since Linux 5.13). The read-only paths are different: writing to them, including `/proc/sys/kernel/core_pattern`, `/proc/sys/kernel/modprobe` and `/proc/sysrq-trigger`, needs UID 0. As long as the `vscode` user can't become root, those writes stay closed.

Restoring sudo (or any setuid program) with these settings gives root on the host, so don't. For the same reason, don't open a root shell in the container, for example with `docker exec -u root`: root in this container is root on the host, and a root shell can run any program the agent has planted in a directory that the `vscode` user can write to.

On Debian and Ubuntu hosts, `apparmor=unconfined` also removes the one barrier Docker's default AppArmor profile adds: that profile denies writes to the kernel control files even to root. With it gone, "the dev container user can never become root" is the only barrier in front of those files. That is why the image has no setuid programs and no sudo, and why the `strip-setuid` feature must stay the last feature in `overrideFeatureInstallOrder`. If you enable another feature (for example the commented-out `aws-cli`), add it to `overrideFeatureInstallOrder` before `./strip-setuid`: a feature that is not listed installs after every listed one and could bring a setuid program back. Docker Desktop (WSL 2 and macOS) applies no AppArmor, so nothing is lost there.

### What does not work

* Nested `--privileged` workloads. `docker run --privileged` inside the container only grants privileges inside the rootless user namespace, not real ones.
* Cgroup resource limits (`--memory`, `--cpus`, ...) on inner containers. The rootless daemon runs without a cgroup driver.
* Inner images with files owned by IDs above 65536. The subordinate range maps 65,536 IDs, so a build or pull that creates such files fails.
* Hosts that can't run this setup (next section).

### Hosts that need the privileged opt-in

Hosts whose Docker runs rootless, and Docker Desktop with Enhanced Container Isolation (ECI), can't map the `100000:65536` ID range, so rootless Docker does not start inside the container. ECI also doesn't support custom seccomp profiles. Use the [privileged opt-in](#the-privileged-opt-in) below on those hosts. It is contained on both. SELinux-enforcing hosts (for example Fedora and RHEL) are untested, so use the opt-in there too, or on any host where the daemon does not start.

This setup was tested only nested inside a privileged docker-in-docker dev container on an Ubuntu host (Docker Engine 29.10.1 and Dev Containers CLI 0.91.0). Docker's default AppArmor profile is not applied to nested containers there. Docker Desktop, WSL 2, macOS, real Debian and Ubuntu hosts, rootless hosts, ECI and SELinux were not tested; what is expected there comes from documentation and source code. [docs/docker-hosts.md](https://github.com/segFallt/dev-container-starters/blob/main/docs/docker-hosts.md) describes how Docker runs on each host OS and what each mode of docker-in-docker reaches.

### If `docker` cannot connect

1. The daemon's log is `/tmp/dockerd-rootless.log` inside the container. `start-docker.sh` also prints an error and the last 20 lines of the log to the container's log when the socket does not appear within 30 seconds (VS Code: **Dev Containers: Show Container Log**). It never stops the container from starting, so you can read the log in a terminal.
2. Check that the daemon runs: `pgrep -a -u vscode dockerd`, and that `echo "$DOCKER_HOST"` prints `unix:///home/vscode/.docker-run/docker.sock`.
3. Stop and start the container, or rebuild it. The entrypoint removes stale daemon files and starts the daemon again.
4. If the log shows errors like `newuidmap ... Operation not permitted`, `uid_map`, `permission denied` or `operation not permitted` on startup, your host does not allow this setup. Use the privileged opt-in.

### The privileged opt-in

The opt-in swaps the rootless setup for the `docker-in-docker` dev container feature with sudo. **This mode is root-equivalent on a Linux host: a process in the container can become root in the container and from there root on your machine. On Docker Desktop it gives root on the Docker Desktop VM, including your other WSL 2 distros and their `/mnt/c` mounts.** Anything an agent runs in the container, including with `opencoded`, can use that.

To switch:

1. In `.devcontainer/devcontainer.json`:
   * Add the feature back to `features`:

     ```jsonc
     "ghcr.io/devcontainers/features/docker-in-docker:4": {
         "moby": false
     },
     ```
   * In the `common-utils` feature, set `"sudoers": true` (the `userUid`/`userGid` options stay).
   * Remove the `./strip-setuid` feature and the whole `overrideFeatureInstallOrder` property.
   * Remove `securityOpt`, `runArgs` (the `--device=/dev/net/tun` entry and the `--security-opt=seccomp=...` entry), the Docker data volume entry in `mounts` (`source=opencode-full-docker-${devcontainerId}...`) and `containerEnv` with `DOCKER_HOST`.
2. In `.devcontainer/Dockerfile`, remove everything the rootless setup added: the `USER root` line, the steps from `rm -f /etc/sudoers.d/vscode` to the `COPY` of `start-docker.sh` (Docker install, subordinate IDs, runtime and data directories), and the `ENTRYPOINT`. Keep the base image, the OpenCode install (`ARG OPENCODE_VERSION` through the `RUN` that runs `install-opencode.sh`), `USER vscode`, `WORKDIR`, `SHELL` and `CMD`.
3. Delete `.devcontainer/start-docker.sh`, `.devcontainer/seccomp-rootless.json` and the `.devcontainer/strip-setuid/` folder.
4. Rebuild: **F1** → **Dev Containers: Rebuild Container**.

The `docker-in-docker` feature starts its own daemon as root and gives the `vscode` user passwordless `sudo` through common-utils, as the starter did before this change.

---

## Using Amazon Bedrock

1. Enable the `aws-cli` feature in `.devcontainer/devcontainer.json` (the line is commented out), add `"ghcr.io/devcontainers/features/aws-cli"` to `overrideFeatureInstallOrder` before `"./strip-setuid"`, and rebuild the container.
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

Whenever you update `.devcontainer/Dockerfile`, `.devcontainer/devcontainer.json` or a script in `.devcontainer/`:

1. Press **F1** → **Dev Containers: Rebuild and Reopen in Container**.
2. Wait for the build to finish, then you're ready to code.

Images you pulled or built with Docker inside the container are kept in a named volume, so a rebuild keeps them. To remove them, delete the volume named `opencode-full-docker-<id>` on your host (`docker volume ls`).

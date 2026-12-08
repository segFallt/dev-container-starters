# VS Code Dev Container: Claude Code

This folder is a pre-configured VS Code Dev Container for projects that use [Claude Code](https://claude.com/product/claude-code). Copy it into your project and you get Claude Code, the Dev Containers CLI, Docker, Python and Node.js without installing anything on your host machine.

Docker runs rootless inside the container. The container is not privileged and the `vscode` user has no `sudo`, so Docker no longer hands an agent running in it (including `clauded`, which skips permission prompts) root on your machine with a single command. That is not the whole picture: an agent can still edit the project's `.devcontainer/` folder, and those edits take effect on your machine the next time you open or rebuild the container. The sections below explain what the setup needs, what risks remain, what to review and when to switch to the privileged alternative.

The folder is self-contained: it doesn't reference any other starter.

---

## Prerequisites

* **Docker** (Docker Desktop on Windows/macOS or Docker Engine on Linux). Read [Docker rootless, risks and the privileged opt-in](#docker-rootless-risks-and-the-privileged-opt-in) first if your Docker runs rootless, uses Docker Desktop's Enhanced Container Isolation or runs on an SELinux-enforcing host.
* **Visual Studio Code**
* The [Dev Containers](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-containers) extension in VS Code

---

## Getting Started in Dev Container

1. **Copy** the contents of this folder (including the dotfiles `.devcontainer/`, `.claude/` and `.gitattributes`) into the root of your project:

   ```bash
   cp -r claude-code/. [your project directory]/
   cd [your project directory]
   ```
2. **Open** the project folder in VS Code.
3. Press **F1** → **Dev Containers: Reopen in Container**.
4. VS Code builds the image and starts a container. The first build takes a while because it installs Docker and the dev container features.
5. Open a terminal (zsh is the default) and run `claude`, or `clauded` to skip permission prompts (see below).

---

## What's Inside the Container

* **Claude Code**, installed by the [`claude-code` dev container feature](https://github.com/segfallt/dev-container-features) (`ghcr.io/segfallt/dev-container-features/claude-code`). The feature is pulled from ghcr.io when the container is built.
* **Docker** (Docker Engine, CLI, Buildx and Compose), running rootless as the `vscode` user. It is needed by the `docker run` / `docker exec` allow rules below and by the Dev Containers CLI.
* **Python 3**, Debian's own (3.13 on the Debian 13 base), used by `scripts/aws-cli-login.sh`
* **Node.js & npm**, used to install the **Dev Containers CLI** (`devcontainer`) on first create
* **zsh** and a `vscode` user (UID/GID 1000 in the image; the Dev Containers CLI may change it to your host user's UID on Linux)
* Pre-installed VS Code extensions: `anthropic.claude-code`, `ms-azuretools.vscode-docker`, `dbaeumer.vscode-eslint`, `esbenp.prettier-vscode`
* Optional, off by default: PlantUML and Mermaid tooling for diagrams as code. One uncommented line in `devcontainer.json` adds it. See [Documentation as Code (Optional)](#documentation-as-code-optional).

| File | Purpose |
|------|---------|
| `.devcontainer/devcontainer.json` | Container definition: features (including the commented-out [`documentation-as-code`](#documentation-as-code-optional) line), security settings, mounts, VS Code settings |
| `.devcontainer/seccomp-rootless.json` | Seccomp profile: Docker's default profile plus the syscalls rootless Docker needs |
| `.devcontainer/Dockerfile` | Base image (Debian, `vscode` user) plus rootless Docker |
| `.devcontainer/start-docker.sh` | Image entrypoint: starts the rootless Docker daemon, then runs the container's command |
| `.devcontainer/strip-setuid/` | Local dev container feature that removes setuid and setgid bits from the image. It installs after the optional [`documentation-as-code`](#documentation-as-code-optional) feature. Because of that `installsAfter` entry, every build resolves that feature from ghcr.io (`latest`), even while the line stays commented out |
| `.devcontainer/post-create.sh` | Installs the Dev Containers CLI and adds the `clauded` alias |
| `.devcontainer/setup-ruflo.sh` | Optional helper that installs Ruflo and registers its MCP server (not run automatically) |
| `.claude/settings.json` | Claude Code plugins and plugin marketplaces enabled for the project |
| `.claude/settings.local.json` | Claude Code permission rules (see below) |
| `.claude/CLAUDE.md` | Project instructions that Claude Code loads from the workspace, including a diagrams block that applies only when [the tooling](#documentation-as-code-optional) is installed |
| `scripts/aws-cli-login.sh` | AWS SSO login helper (source it; set `AWS_PROFILE` at the top first) |
| `scripts/repo-maintenance.sh` | Syncs and cleans the git repos listed in its `REPOS` array |
| `.gitattributes` | Forces LF line endings for `*.sh` so scripts run in the container |

---

## Documentation as Code (Optional)

The starter can render PlantUML and Mermaid diagrams, so you and Claude Code can write diagrams as text and check them in the container. It is off by default, so a copy of the starter stays small.

### Enable it

1. In `.devcontainer/devcontainer.json`, remove the leading `//` from this one line (the entry is already there, between the `aws-cli` and `python` entries):

   ```jsonc
   "ghcr.io/segfallt/dev-container-features/documentation-as-code:1": { "plantumlVersion": "1.2026.2", "mermaidVersion": "11.4.1" },
   ```
2. Rebuild: **F1** → **Dev Containers: Rebuild Container**.

Nothing else changes. Unlike `aws-cli`, the feature needs no entry in `overrideFeatureInstallOrder`: the `strip-setuid` feature declares `installsAfter` for it, so `strip-setuid` still installs last and the image still has no setuid or setgid file. The `:1` tag must resolve to version 1.1.6 or later of the feature, the first that installs on this starter's Debian 13 base image and renders Mermaid with the node feature's default Node.

### What it installs

* a JDK and Graphviz
* the libraries Chrome needs
* the PlantUML jar, at `/plantuml/plantuml.jar`
* `mmdc` (the Mermaid CLI), with the Chrome that Puppeteer downloads
* three VS Code extensions: `yzhang.markdown-all-in-one`, `jebbs.plantuml` and `vstirbu.vscode-mermaid-preview`

The JDK and Chrome add several hundred megabytes to the image and make the build longer. The feature installs no `plantuml` command; the jar path is the interface.

### Render a diagram

These commands work as the `vscode` user, with no `sudo`.

| Task | Command |
|------|---------|
| PlantUML syntax check | `java -jar /plantuml/plantuml.jar -syntax < file.puml` |
| PlantUML render | `java -jar /plantuml/plantuml.jar -tsvg file.puml` |
| Mermaid render | `mmdc -p /plantuml/puppeteer-config.json -i in.mermaid -o out.svg` |

* On a syntax error, `-syntax` prints `ERROR`, then the line of the error counted from 0 (an error on line 5 prints `4`), and exits 200.
* `-tsvg` exits 0 with no error output. On a syntax error PlantUML still writes an error image and exits 200, so check the exit code.
* The `-p` option points Mermaid at the feature's Puppeteer config, `/plantuml/puppeteer-config.json`. The config makes Chrome run with `--no-sandbox`, so Chrome has no sandbox of its own here and the container is the only boundary. Render only diagram sources you trust.

`.claude/CLAUDE.md` tells Claude Code to use these commands when `/plantuml/plantuml.jar` exists, and `.claude/settings.local.json` lets the two render commands run without a prompt (see [Permission Rules](#permission-rules)).

---

## Permission Rules

`.claude/settings.local.json` lets six commands run without a prompt:

* `cat`
* `find`
* `docker run`
* `docker exec`
* `java -jar /plantuml/plantuml.jar` (PlantUML)
* `mmdc -p /plantuml/puppeteer-config.json` (Mermaid)

The last two are for [the optional diagram tooling](#documentation-as-code-optional) and do nothing while it is off. Claude Code matches these rules by prefix, so each one also allows every other argument after the prefix, for example `docker run -v /:/host ...`, or `java -jar /plantuml/plantuml.jar` with any option. Claude Code still asks before it runs `find` with `-delete` or `-exec`. A container started with `docker run` runs on the rootless daemon inside the dev container, so it cannot reach more than the dev container itself. Edit the file to fit your project.

---

## The `clauded` Alias

`post-create.sh` adds this alias to `~/.bashrc`:

```bash
alias clauded='claude --dangerously-skip-permissions'
```

`clauded` starts Claude Code with permission prompts turned off. Use it only when you trust the task and the container. The rest of this README describes what the container still keeps away from an agent that runs that way.

---

## Docker, Rootless, Risks and the Privileged Opt-In

### How Docker runs here

Docker does not run in privileged mode. A privileged dev container is root-equivalent on the host, so the starter doesn't use the `docker-in-docker` dev container feature, which forces privileged mode. Instead, the Dockerfile installs Docker Engine from Docker's apt repository together with its rootless extras, and the image's entrypoint (`.devcontainer/start-docker.sh`) starts the rootless daemon as the `vscode` user every time the container starts. `DOCKER_HOST` points at its socket, `/home/vscode/.docker-run/docker.sock`, so every process in the container, including Claude Code's Bash tool, uses it. `docker run`, `docker exec`, `docker build`, Docker Compose and the Dev Containers CLI work as usual.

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

To install OS packages, add them to `.devcontainer/Dockerfile` (the `apt-get install` step, as root before `USER vscode`) and rebuild the container (**F1** → **Dev Containers: Rebuild Container**). For PlantUML and Mermaid, enable the optional feature instead: see [Documentation as Code (Optional)](#documentation-as-code-optional). `npm install -g` works without root, because the `nvm` group that `vscode` belongs to can write to Node.js's install folder.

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
* `.vscode/` (tasks and settings) and `.claude/`: VS Code and Claude Code on your machine read them when you reopen the folder.

None of that needs a kernel bug. After a session that ran with `clauded`, and before you reopen or rebuild the container, first read `.git/config` and look at `.git/hooks/` and `.git/info/` directly, for example with `cat` and `ls -la`, and do not run git on your machine in this folder until you have: no set of command-line flags turns off everything in a repository's git configuration that can run a command, and a `textconv` setting there can make `git diff` show nothing for a changed file (`git diff --no-textconv` shows it). Then review `.devcontainer/`, `.vscode/` and `.claude/` in your source control.

**Unmasked `/proc` and `/sys` paths.** `systempaths=unconfined` removes Docker's default masked and read-only path lists ([`defaults.go` in moby](https://github.com/moby/moby/blob/master/daemon/pkg/oci/defaults.go)):

* masked by default: `/proc/acpi`, `/proc/asound`, `/proc/interrupts`, `/proc/kcore`, `/proc/keys`, `/proc/latency_stats`, `/proc/sched_debug`, `/proc/scsi`, `/proc/timer_list`, `/proc/timer_stats`, `/sys/devices/virtual/powercap`, `/sys/firmware` and each CPU's `/sys/devices/system/cpu/cpu*/thermal_throttle`;
* read-only by default: `/proc/bus`, `/proc/fs`, `/proc/irq`, `/proc/sys` and `/proc/sysrq-trigger`.

Whether the `vscode` user can read a masked path depends on the kernel. On a 7.0 kernel, `/proc/interrupts`, `/proc/keys` and `/proc/latency_stats` are readable by every user, so the `vscode` user can read them now. Others, such as `/proc/kcore` and `/proc/timer_list`, are readable by root only, and some listed paths don't exist on newer kernels (`/proc/sched_debug` is gone since Linux 5.13). The read-only paths are different: writing to them, including `/proc/sys/kernel/core_pattern`, `/proc/sys/kernel/modprobe` and `/proc/sysrq-trigger`, needs UID 0. As long as the `vscode` user can't become root, those writes stay closed.

Restoring sudo (or any setuid program) with these settings gives root on the host, so don't. For the same reason, don't open a root shell in the container, for example with `docker exec -u root`: root in this container is root on the host, and a root shell can run any program the agent has planted in a directory that the `vscode` user can write to.

On Debian and Ubuntu hosts, `apparmor=unconfined` also removes the one barrier Docker's default AppArmor profile adds: that profile denies writes to the kernel control files even to root. With it gone, "the dev container user can never become root" is the only barrier in front of those files. That is why the image has no setuid programs and no sudo, and why the `strip-setuid` feature must stay the last feature in `overrideFeatureInstallOrder`. If you enable another feature (for example the commented-out `aws-cli`), add it to `overrideFeatureInstallOrder` before `./strip-setuid`: a feature that is not listed installs after every listed one and could bring a setuid program back. The one exception is the commented-out `documentation-as-code` feature: `strip-setuid` declares `installsAfter` for it, so it needs no entry (see [Documentation as Code (Optional)](#documentation-as-code-optional)). Docker Desktop (WSL 2 and macOS) applies no AppArmor, so nothing is lost there.

### What does not work

* Nested `--privileged` workloads. `docker run --privileged` inside the container only grants privileges inside the rootless user namespace, not real ones.
* Cgroup resource limits (`--memory`, `--cpus`, ...) on inner containers. The rootless daemon runs without a cgroup driver.
* Inner images with files owned by IDs above 65536. The subordinate range maps 65,536 IDs, so a build or pull that creates such files fails.
* Hosts that can't run this setup (next section).

### Hosts that need the privileged opt-in

Hosts whose Docker runs rootless, and Docker Desktop with Enhanced Container Isolation (ECI), can't map the `100000:65536` ID range, so rootless Docker does not start inside the container. ECI also doesn't support custom seccomp profiles. Use the [privileged opt-in](#the-privileged-opt-in) below on those hosts. It is contained on both. SELinux-enforcing hosts (for example Fedora and RHEL) are untested, so use the opt-in there too, or on any host where the daemon does not start.

This setup was tested only nested inside a privileged docker-in-docker dev container on an Ubuntu host. Docker's default AppArmor profile is not applied to nested containers there. Docker Desktop, WSL 2, macOS, real Debian and Ubuntu hosts, rootless hosts, ECI and SELinux were not tested; what is expected there comes from documentation and source code. [docs/docker-hosts.md](https://github.com/segFallt/dev-container-starters/blob/main/docs/docker-hosts.md) describes how Docker runs on each host OS and what each mode of docker-in-docker reaches.

### If `docker` cannot connect

1. The daemon's log is `/tmp/dockerd-rootless.log` inside the container. `start-docker.sh` also prints an error and the last 20 lines of the log to the container's log when the socket does not appear within 30 seconds (VS Code: **Dev Containers: Show Container Log**). It never stops the container from starting, so you can read the log in a terminal.
2. Check that the daemon runs: `pgrep -a -u vscode dockerd`, and that `echo "$DOCKER_HOST"` prints `unix:///home/vscode/.docker-run/docker.sock`.
3. Stop and start the container, or rebuild it. The entrypoint removes stale daemon files and starts the daemon again.
4. If the log shows errors like `newuidmap ... Operation not permitted`, `uid_map`, `permission denied` or `operation not permitted` on startup, your host does not allow this setup. Use the privileged opt-in.

### The privileged opt-in

The opt-in swaps the rootless setup for the `docker-in-docker` dev container feature with sudo. **This mode is root-equivalent on a Linux host: a process in the container can become root in the container and from there root on your machine. On Docker Desktop it gives root on the Docker Desktop VM, including your other WSL 2 distros and their `/mnt/c` mounts.** Anything an agent runs in the container, including with `clauded`, can use that.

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
   * Remove `securityOpt`, `runArgs` (the `--device=/dev/net/tun` entry and the `--security-opt=seccomp=...` entry), the Docker data volume entry in `mounts` (`source=claude-code-docker-${devcontainerId}...`) and `containerEnv` with `DOCKER_HOST`.
2. In `.devcontainer/Dockerfile`, remove everything the rootless setup added: the `USER root` line and the steps from `rm -f /etc/sudoers.d/vscode` to the `COPY` of `start-docker.sh` (Docker install, subordinate IDs, runtime and data directories), and the `ENTRYPOINT`. Keep the base image, `USER vscode`, `WORKDIR`, `SHELL` and `CMD`.
3. Delete `.devcontainer/start-docker.sh`, `.devcontainer/seccomp-rootless.json` and the `.devcontainer/strip-setuid/` folder.
4. Rebuild: **F1** → **Dev Containers: Rebuild Container**.

The `docker-in-docker` feature starts its own daemon as root and gives the `vscode` user passwordless `sudo` through common-utils, as the starter did before this change.

---

## Rebuilding the Container

Whenever you update `.devcontainer/Dockerfile`, `.devcontainer/devcontainer.json` or a script in `.devcontainer/`:

1. Press **F1** → **Dev Containers: Rebuild and Reopen in Container**.
2. Wait for the build to finish, then you're ready to code.

Images you pulled or built with Docker inside the container are kept in a named volume, so a rebuild keeps them. To remove them, delete the volume named `claude-code-docker-<id>` on your host (`docker volume ls`).

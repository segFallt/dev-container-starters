#!/bin/sh
# Removes every setuid and setgid bit from the image, then gives newuidmap and newgidmap file
# capabilities instead. Rootless Docker needs those two, and Debian's setuid build of them
# fails in a container that is not privileged.
#
# This must be the last feature: common-utils installs sudo, and its package upgrade can
# reinstall uidmap with the setuid bit again (see overrideFeatureInstallOrder).
set -e

# -xdev stays on the root filesystem, so the walk never enters /proc, /sys, /dev or another
# mount. At build time the image is that one filesystem; the workspace bind mount and the
# Docker data volume only exist at runtime, so they are not touched. Only regular files are
# changed: a setgid bit on a directory only sets the group of new files and gives no privilege.
find / -xdev -type f -perm /6000 -exec chmod ug-s {} +

setcap cap_setuid=ep /usr/bin/newuidmap
setcap cap_setgid=ep /usr/bin/newgidmap

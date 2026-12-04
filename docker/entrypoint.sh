#!/usr/bin/env bash
# Run the container's command as the user who owns the mounted repository, so
# files written to build/ belong to that user on the host.
#
#   Linux, WSL2 home dir:     the host user's UID (e.g. 1000)  -> zephyr, renumbered
#   macOS (Docker Desktop):   the Mac user's UID (e.g. 501)    -> zephyr, renumbered
#   Windows drive (C:\, D:\): UID 0, files not writable by others -> stay root
set -euo pipefail

user=zephyr
target="${APP_ROOT:-/workspace}"

if [[ "$(id -u)" != 0 || ! -d "$target" ]]; then
    exec "$@"            # already unprivileged (e.g. --user given) or nothing mounted
fi

uid="$(stat -c %u "$target")"
gid="$(stat -c %g "$target")"

if [[ "$uid" == 0 ]]; then
    exec "$@"
fi

if [[ "$uid" != "$(id -u "$user")" ]]; then
    usermod -o -u "$uid" "$user"
fi
if [[ "$gid" != "$(id -g "$user")" ]]; then
    if getent group "$gid" >/dev/null; then
        usermod -g "$gid" "$user"            # GID taken (e.g. macOS "staff" = 20)
    else
        groupmod -g "$gid" "$user"
    fi
    chown -R "$uid:$gid" "/home/$user"
fi

exec setpriv --reuid="$uid" --regid="$gid" --init-groups \
     env HOME="/home/$user" USER="$user" "$@"

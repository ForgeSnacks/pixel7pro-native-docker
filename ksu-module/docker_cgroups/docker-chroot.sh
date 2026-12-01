#!/system/bin/sh
DOCKER_BASE=/data/adb/docker
R=/mnt/dockerroot
mkdir -p $R
mountpoint -q $R || mount -t tmpfs tmpfs $R

mount --make-rprivate / 2>/dev/null
for e in /*; do
    n=${e#/}
    case "$n" in mnt|run) continue;; esac
    if [ -L "$e" ]; then
        ln -sf "$(readlink "$e")" "$R/$n"
    elif [ -d "$e" ]; then
        mkdir -p "$R/$n"
        mountpoint -q "$R/$n" || mount --rbind "$e" "$R/$n"
    fi
done
mkdir -p $R/run $R/mnt
mount -t tmpfs tmpfs $R/run

PATH="$DOCKER_BASE/bin:/sbin:/system/bin" SSL_CERT_DIR=/system/etc/security/cacerts \
    exec chroot $R "$DOCKER_BASE/bin/dockerd" --config-file="$DOCKER_BASE/etc/daemon.json"

#!/system/bin/sh
DOCKER_BASE=/data/adb/docker
R=/mnt/dockerroot
BB=/data/adb/ksu/bin/busybox

# 1. Alle Mounts im privaten Namespace auf private setzen (Toybox kann das nicht)
$BB mount --make-rprivate / || { echo "make-rprivate failed"; exit 1; }

# 2. Neuer Root als tmpfs
mkdir -p $R
mountpoint -q $R || mount -t tmpfs tmpfs $R

# 3. Host-Verzeichnisse einbinden (außer mnt und etc)
for e in /*; do
    n=${e#/}
    case "$n" in mnt|etc) continue;; esac
    if [ -L "$e" ]; then
        ln -sf "$(readlink "$e")" "$R/$n"
    elif [ -d "$e" ]; then
        mkdir -p "$R/$n"
        mountpoint -q "$R/$n" || mount --rbind "$e" "$R/$n"
    fi
done

# 4. Eigenes /etc und /run
mkdir -p $R/run $R/mnt $R/etc
mount -t tmpfs tmpfs $R/etc
printf 'nameserver 1.1.1.1\nnameserver 9.9.9.9\n' > $R/etc/resolv.conf
printf '127.0.0.1 localhost\n::1 localhost\n' > $R/etc/hosts
: > $R/etc/localtime
mount -t tmpfs tmpfs $R/run

# 5. In den neuen Root wechseln
mkdir -p $R/.old || exit 1
cd $R || exit 1
/system/bin/toybox pivot_root $R $R/.old || { echo "pivot_root failed"; exit 1; }
cd / || exit 1
umount -l /.old
rmdir /.old 2>/dev/null

# 6. dockerd starten
PATH="$DOCKER_BASE/bin:/sbin:/system/bin" SSL_CERT_DIR=/system/etc/security/cacerts \
    exec "$DOCKER_BASE/bin/dockerd" --config-file="$DOCKER_BASE/etc/daemon.json"

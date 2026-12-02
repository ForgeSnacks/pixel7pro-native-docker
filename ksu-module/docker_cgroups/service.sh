#!/system/bin/sh
MODDIR=${0%/*}
SSH_BASE="/data/adb/ssh"
DOCKER_BASE="/data/adb/docker"

# Warten, bis Android gestartet ist
while [ "$(getprop sys.boot_completed)" != "1" ]; do
    sleep 2
done

# 1. cgroup-Basis
if ! mountpoint -q /sys/fs/cgroup; then
    mount -t tmpfs -o uid=0,gid=0,mode=0755 cgroup /sys/fs/cgroup
fi

# 2. cgroup-v1-Controller (ohne memory, MEMCG im Kernel aus)
for subsys in cpu cpuacct cpuset devices freezer pids blkio; do
    mkdir -p /sys/fs/cgroup/$subsys
    if ! mountpoint -q /sys/fs/cgroup/$subsys; then
        mount -t cgroup -o $subsys cgroup /sys/fs/cgroup/$subsys 2>/dev/null
    fi
done

# 3. IP-Forwarding
sysctl -w net.ipv4.ip_forward=1
sysctl -w net.bridge.bridge-nf-call-iptables=1 2>/dev/null

# 4. Firewall: SSH hier, Docker-Ports + ip rules über ports.conf
iptables -C INPUT -p tcp --dport 8022 -j ACCEPT 2>/dev/null || iptables -I INPUT -p tcp --dport 8022 -j ACCEPT
sh "$MODDIR/apply-ports.sh"

iw wlan0 set power_save off 2>/dev/null

# 5. SSH-Schlüsselverzeichnis (tmpfs) für Dropbear
mkdir -p /dev/ssh_keys
mountpoint -q /dev/ssh_keys || mount -t tmpfs -o uid=0,gid=0,mode=0700 tmpfs /dev/ssh_keys
cp -f "$SSH_BASE/home/.ssh/authorized_keys" /dev/ssh_keys/authorized_keys
chown 0:0 /dev/ssh_keys/authorized_keys
chmod 600 /dev/ssh_keys/authorized_keys

# 6. Docker-Daemon starten
if pidof dockerd >/dev/null 2>&1; then
    kill $(pidof dockerd) 2>/dev/null
    sleep 3
fi
mkdir -p "$DOCKER_BASE/run" "$DOCKER_BASE/data"
rm -f "$DOCKER_BASE/run/docker.pid" "$DOCKER_BASE/run/exec/containerd/containerd.pid" 2>/dev/null

unshare -m sh "$MODDIR/docker-chroot.sh" \
    >"$DOCKER_BASE/dockerd.log" 2>&1 &

# 7. Auf Docker-Socket warten und Rechte setzen
for i in $(seq 1 20); do
    if [ -S "$DOCKER_BASE/run/docker.sock" ]; then
        chmod 755 "$DOCKER_BASE" "$DOCKER_BASE/run"
        chmod 666 "$DOCKER_BASE/run/docker.sock"
        break
    fi
    sleep 1
done

#!/system/bin/sh
while [ "$(getprop sys.boot_completed)" != "1" ]; do
    sleep 2
done

if ! mountpoint -q /sys/fs/cgroup; then
    mount -t tmpfs -o uid=0,gid=0,mode=0755 cgroup /sys/fs/cgroup
fi

for subsys in cpu cpuacct cpuset devices freezer pids blkio; do
    mkdir -p /sys/fs/cgroup/$subsys
    if ! mountpoint -q /sys/fs/cgroup/$subsys; then
        mount -t cgroup -o $subsys cgroup /sys/fs/cgroup/$subsys 2>/dev/null
    fi
done

sysctl -w net.ipv4.ip_forward=1
sysctl -w net.bridge.bridge-nf-call-iptables=1 2>/dev/null
ip rule add from all lookup main pref 1 2>/dev/null

# start Docker-Daemon in background and promote socket
mkdir -p /data/docker
export PATH=/data/data/com.termux/files/usr/bin:/sbin:/system/bin
dockerd --iptables=true >/data/docker/dockerd.log 2>&1 &

# Wait till socket is created and than promote it for termux
for i in $(seq 1 15); do
    if [ -S /data/data/com.termux/files/usr/var/run/docker.sock ]; then
        chmod 666 /data/data/com.termux/files/usr/var/run/docker.sock
        break
    fi
    sleep 1
done


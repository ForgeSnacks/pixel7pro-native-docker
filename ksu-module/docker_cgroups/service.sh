#!/system/bin/sh
# Wait until Android has finished booting
while [ "$(getprop sys.boot_completed)" != "1" ]; do
    sleep 2
done

# 1. Prepare cgroup base mountpoint at /sys/fs/cgroup
if ! mountpoint -q /sys/fs/cgroup; then
    mount -t tmpfs -o uid=0,gid=0,mode=0755 cgroup /sys/fs/cgroup
fi

# 2. Mount individual cgroup v1 controllers (excluding memory, as MEMCG is disabled in Sultan kernel)
for subsys in cpu cpuacct cpuset devices freezer pids blkio; do
    mkdir -p /sys/fs/cgroup/$subsys
    if ! mountpoint -q /sys/fs/cgroup/$subsys; then
        mount -t cgroup -o $subsys cgroup /sys/fs/cgroup/$subsys 2>/dev/null
    fi
done

# 3. Enable IP forwarding & policy routing for all Docker subnets (172.16.0.0/12)
sysctl -w net.ipv4.ip_forward=1
sysctl -w net.bridge.bridge-nf-call-iptables=1 2>/dev/null
ip rule add from 172.16.0.0/12 lookup main pref 1 2>/dev/null

# 4. Start Docker daemon immediately from Device-Encrypted storage (/data/adb/docker)
DOCKER_BASE="/data/adb/docker"
mkdir -p "$DOCKER_BASE/run" "$DOCKER_BASE/data"
rm -f "$DOCKER_BASE/run/docker.pid" "$DOCKER_BASE/run/exec/containerd/containerd.pid" 2>/dev/null

LD_LIBRARY_PATH="$DOCKER_BASE/lib" PATH="$DOCKER_BASE/bin:/sbin:/system/bin" \
    "$DOCKER_BASE/bin/dockerd" --config-file="$DOCKER_BASE/etc/daemon.json" >"$DOCKER_BASE/dockerd.log" 2>&1 &

# 5. Wait for Docker socket & expose it to Termux
for i in $(seq 1 20); do
    if [ -S "$DOCKER_BASE/run/docker.sock" ]; then
        chmod 755 "$DOCKER_BASE" "$DOCKER_BASE/run"
        chmod 666 "$DOCKER_BASE/run/docker.sock"
        chmod 644 "$DOCKER_BASE/dockerd.log" 2>/dev/null
        break
    fi
    sleep 1
done

# 6. Disable Wi-Fi power saving & launch Termux activity for SSH auto-start
iw wlan0 set power_save off 2>/dev/null
am start -n com.termux/.app.TermuxActivity >/dev/null 2>&1


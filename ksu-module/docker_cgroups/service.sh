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

# 4. Clean stale PID files & start Docker daemon in the background
mkdir -p /data/docker
TERMUX_DIR="/data/data/com.termux"
TERMUX_BIN="$TERMUX_DIR/files/usr/bin"
TERMUX_LIB="$TERMUX_DIR/files/usr/lib"
TERMUX_RUN="$TERMUX_DIR/files/usr/var/run"

rm -f "$TERMUX_RUN/docker.pid" "$TERMUX_RUN/docker/containerd/containerd.pid" 2>/dev/null

LD_LIBRARY_PATH="$TERMUX_LIB" PATH="$TERMUX_BIN:/sbin:/system/bin" "$TERMUX_BIN/dockerd" --iptables=true >/data/docker/dockerd.log 2>&1 &

# 5. Wait for Docker socket & expose it to Termux user
for i in $(seq 1 20); do
    if [ -S "$TERMUX_RUN/docker.sock" ]; then
        chmod 666 "$TERMUX_RUN/docker.sock"
        break
    fi
    sleep 1
done

# 6. Ensure Termux shell always has DOCKER_HOST & sshd auto-start configured
BASHRC="$TERMUX_DIR/files/home/.bashrc"
if [ -d "$TERMUX_DIR/files/home" ]; then
    TERMUX_UID=$(stat -c %u "$TERMUX_DIR")
    grep -q "DOCKER_HOST" "$BASHRC" 2>/dev/null || echo 'export DOCKER_HOST=unix:///data/data/com.termux/files/usr/var/run/docker.sock' >> "$BASHRC"
    grep -q "sshd" "$BASHRC" 2>/dev/null || echo 'pgrep -x sshd >/dev/null || sshd' >> "$BASHRC"
    chown "$TERMUX_UID:$TERMUX_UID" "$BASHRC"
fi

# 7. Disable Wi-Fi power saving & launch Termux so Android netd grants full network access
iw wlan0 set power_save off 2>/dev/null
am start -n com.termux/.app.TermuxActivity >/dev/null 2>&1


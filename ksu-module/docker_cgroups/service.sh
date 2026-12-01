#!/system/bin/sh
# Wait until Android kernel & network stack are ready (Direct Boot / before screen unlock)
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

# 4. Open Android firewall for SSH (8022) and Portainer (9000, 9443)
iptables -C INPUT -p tcp --dport 8022 -j ACCEPT 2>/dev/null || iptables -I INPUT -p tcp --dport 8022 -j ACCEPT
iptables -C INPUT -p tcp --dport 9000 -j ACCEPT 2>/dev/null || iptables -I INPUT -p tcp --dport 9000 -j ACCEPT
iptables -C INPUT -p tcp --dport 9443 -j ACCEPT 2>/dev/null || iptables -I INPUT -p tcp --dport 9443 -j ACCEPT
iw wlan0 set power_save off 2>/dev/null

# 5. Prepare root-owned tmpfs key directory (/dev/ssh_keys) for Dropbear strict permission checks
SSH_BASE="/data/adb/ssh"
DOCKER_BASE="/data/adb/docker"
mkdir -p /dev/ssh_keys
mountpoint -q /dev/ssh_keys || mount -t tmpfs -o uid=0,gid=0,mode=0700 tmpfs /dev/ssh_keys
cp -f "$SSH_BASE/home/.ssh/authorized_keys" /dev/ssh_keys/authorized_keys
chown 0:0 /dev/ssh_keys/authorized_keys
chmod 600 /dev/ssh_keys/authorized_keys

# 6. Start standalone Dropbear SSH server on port 8022 (works before screen unlock)
killall dropbear 2>/dev/null
LD_LIBRARY_PATH="$DOCKER_BASE/lib" PATH="$DOCKER_BASE/bin:$SSH_BASE/bin:/sbin:/system/bin" \
    "$SSH_BASE/bin/dropbear" -p 0.0.0.0:8022 -r "$SSH_BASE/etc/dropbear_ed25519_host_key" \
    -D /dev/ssh_keys -P "$SSH_BASE/dropbear.pid"

# 7. Start Docker daemon immediately from Device-Encrypted storage (/data/adb/docker)
mkdir -p "$DOCKER_BASE/run" "$DOCKER_BASE/data"
rm -f "$DOCKER_BASE/run/docker.pid" "$DOCKER_BASE/run/exec/containerd/containerd.pid" 2>/dev/null

LD_LIBRARY_PATH="$DOCKER_BASE/lib" PATH="$DOCKER_BASE/bin:/sbin:/system/bin" \
    "$DOCKER_BASE/bin/dockerd" --config-file="$DOCKER_BASE/etc/daemon.json" >"$DOCKER_BASE/dockerd.log" 2>&1 &

# 8. Wait for Docker socket & set permissions
for i in $(seq 1 20); do
    if [ -S "$DOCKER_BASE/run/docker.sock" ]; then
        chmod 755 "$DOCKER_BASE" "$DOCKER_BASE/run"
        chmod 666 "$DOCKER_BASE/run/docker.sock"
        break
    fi
    sleep 1
done

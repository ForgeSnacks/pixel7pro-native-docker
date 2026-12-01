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

# 3. Enable IP forwarding & policy routing for the Docker subnet (172.17.0.0/16)
sysctl -w net.ipv4.ip_forward=1
sysctl -w net.bridge.bridge-nf-call-iptables=1 2>/dev/null
ip rule add from 172.17.0.0/16 lookup main pref 1 2>/dev/null

# 4. Start Docker daemon in the background and expose socket to Termux
mkdir -p /data/docker
export PATH=/data/data/com.termux/files/usr/bin:/sbin:/system/bin
dockerd --iptables=true >/data/docker/dockerd.log 2>&1 &

for i in $(seq 1 15); do
    if [ -S /data/data/com.termux/files/usr/var/run/docker.sock ]; then
        chmod 666 /data/data/com.termux/files/usr/var/run/docker.sock
        break
    fi
    sleep 1
done

# 5. Disable Wi-Fi power saving & wake Termux service for Android netd network permissions
iw wlan0 set power_save off 2>/dev/null
am startservice -n com.termux/com.termux.app.TermuxService 2>/dev/null

# 6. Start Termux SSH server (sshd) with Android aid_inet (3003) group
TERMUX_DIR="/data/data/com.termux"
if [ -d "$TERMUX_DIR" ]; then
    TERMUX_UID=$(stat -c %u "$TERMUX_DIR")
    su -g 3003 "$TERMUX_UID" -c "export PREFIX=$TERMUX_DIR/files/usr; export HOME=$TERMUX_DIR/files/home; export LD_LIBRARY_PATH=\$PREFIX/lib; export PATH=\$PREFIX/bin:\$PATH; sshd -E \$HOME/sshd.log"
fi

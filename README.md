# Native Docker on Google Pixel 7 Pro (`cheetah` / Android 17)

Run **native ARM64 Docker containers** directly on Google Pixel 7 Pro hardware without VM overhead—complete with **Direct-Boot support** (starts automatically on the lock screen before PIN entry), standalone **Dropbear SSH**, and **Portainer**.

---

## Architecture Overview

1. **Custom Sultan 6.1 Kernel (`cheetah`):**
   * Built with native Linux container support (`NAMESPACES`, `CGROUPS`, `VETH`, `BRIDGE`, `MACVLAN`, `IPVLAN`, `OVERLAY_FS`, `NETFILTER`, `IP_VS`).
   * Integrated **KernelSU-Next** + **SUSFS**.
2. **Direct-Boot Storage (`/data/adb/`):**
   * Because Android's `/data/data` (Credential Encrypted storage) remains locked until the user enters their PIN after reboot, all server binaries, libraries, keys, and Docker data are stored inside **Device-Encrypted storage** (`/data/adb/docker` and `/data/adb/ssh`).
   * This allows both `sshd` (Dropbear) and `dockerd` to boot and accept connections immediately upon power-on—even with the screen locked.
3. **KernelSU Boot Module (`docker_cgroups`):**
   * Mounts cgroup v1 controllers at `/sys/fs/cgroup` (excluding `memory`, as `MEMCG` is disabled in the Sultan kernel).
   * Enables IPv4 forwarding and adds policy routing (`from 172.16.0.0/12 lookup main pref 1`) to bypass Android's `netd` routing isolation.
   * Opens `iptables` ports (`8022` for SSH, `9000` / `9443` for Portainer) and disables Wi-Fi power saving.

---

## Repository Structure

```text
├── kernel/
│   ├── docker.fragment          # Kernel config fragment enabling container & networking features
│   └── build_sultan_docker.sh   # Automated build script (Sultan 6.1 + KernelSU-Next + AnyKernel3)
├── ksu-module/
│   ├── docker_cgroups/          # KernelSU module source (module.prop, service.sh)
│   └── docker_cgroups-ksu.zip   # Flashable KernelSU-Next module archive
└── README.md
```

---

## Initial Device Setup (One-Time Preparation)

Before flashing the `docker_cgroups` module on a fresh device, unlock the screen once and stage the binaries from Termux into Device-Encrypted storage (`/data/adb/`):

### 1. Install Packages in Termux
Open Termux on the device and install Docker, Docker Compose, and Dropbear:
```bash
pkg update && pkg upgrade -y
pkg install -y root-repo
pkg install -y docker docker-compose dropbear
```

### 2. Stage Docker Binaries & Config to `/data/adb/docker`
Run via `adb shell` as root:
```sh
mkdir -p /data/adb/docker/bin /data/adb/docker/lib /data/adb/docker/data /data/adb/docker/run /data/adb/docker/etc
TERMUX_USR="/data/data/com.termux/files/usr"

cp -f "\$TERMUX_USR/bin/dockerd" "\(TERMUX_USR/bin/docker" "\)TERMUX_USR/bin/docker-proxy" /data/adb/docker/bin/
cp -f "\$TERMUX_USR/bin/containerd"* "\(TERMUX_USR/bin/ctr" "\)TERMUX_USR/bin/runc" /data/adb/docker/bin/
chmod 755 /data/adb/docker/bin/*
cp -rf "\$TERMUX_USR/lib/"*.so* /data/adb/docker/lib/

cat << "EOF" > /data/adb/docker/etc/daemon.json
{
  "data-root": "/data/adb/docker/data",
  "exec-root": "/data/adb/docker/run/exec",
  "pidfile": "/data/adb/docker/run/docker.pid",
  "hosts": ["unix:///data/adb/docker/run/docker.sock"],
  "storage-driver": "vfs",
  "iptables": true
}
EOF
```

### 3. Stage & Patch Dropbear SSH to `/data/adb/ssh`
Because Termux's `dropbear` binary hardcodes `/data/data/com.termux/...` paths that do not exist prior to screen unlock, patch the 4 hardcoded paths byte-for-byte (preserving exact string lengths) to point to `/data/adb/ssh` and `/system/bin/sh`:

```sh
mkdir -p /data/adb/ssh/bin /data/adb/ssh/etc /data/adb/ssh/home/.ssh
TERMUX_USR="/data/data/com.termux/files/usr"

cp -f "\(TERMUX_USR/bin/dropbear" "\)TERMUX_USR/bin/dropbearkey" /data/adb/ssh/bin/
chmod 755 /data/adb/ssh/bin/*

# Generate Ed25519 host key
LD_LIBRARY_PATH="/data/adb/docker/lib" /data/adb/ssh/bin/dropbearkey -t ed25519 -f /data/adb/ssh/etc/dropbear_ed25519_host_key
chmod 600 /data/adb/ssh/etc/dropbear_ed25519_host_key

# Byte-exact path patching for Direct-Boot operation
BIN="/data/adb/ssh/bin/dropbear"
patch_str() {
    OLD="\$1"
    NEW="\$2"
    OFF=\$(grep -abo "OLD" "BIN" | head -n1 | cut -d: -f1)
    while [ -n "\$OFF" ]; do
        printf "%s" "\$NEW" | dd of="BIN" bs=1 seek="OFF" conv=notrunc 2>/dev/null
        OFF=\$(grep -abo "OLD" "BIN" | head -n1 | cut -d: -f1)
    done
}

patch_str "/data/data/com.termux/files/home" "/data/adb/ssh////////////////home"
patch_str "/data/data/com.termux/files/usr/bin/bash" "/system/bin//////////////////////////sh"
patch_str "/data/data/com.termux/files/usr/bin/sh" "/system/bin////////////////////////sh"
patch_str "/data/data/com.termux/files/usr/var/log/lastlog" "/data/adb/ssh//////////////////////////lastlog"

touch /data/adb/ssh/lastlog && chmod 600 /data/adb/ssh/lastlog

# Add your SSH public key
echo "<YOUR_SSH_PUBLIC_KEY>" > /data/adb/ssh/home/.ssh/authorized_keys
chmod 600 /data/adb/ssh/home/.ssh/authorized_keys

# Create root shell profile
cat << "EOF" > /data/adb/ssh/home/.profile
export PATH=/data/adb/docker/bin:/data/adb/ssh/bin:/sbin:/system/bin
export LD_LIBRARY_PATH=/data/adb/docker/lib
export DOCKER_HOST=unix:///data/adb/docker/run/docker.sock
EOF
```

### 4. Install the KernelSU Module
1. Flash `ksu-module/docker_cgroups-ksu.zip` in **KernelSU-Next Manager > Modules > Install**.
2. Reboot the device. No screen unlock is required after boot.

---

## Usage

### Connect via SSH (Direct Boot / Lock Screen)
```bash
ssh -p 8022 root@<PIXEL_IP>
```

### Run Portainer CE
```bash
docker run -d \
  -p 9000:9000 \
  -p 9443:9443 \
  --name portainer \
  --restart=always \
  -v /data/adb/docker/run/docker.sock:/var/run/docker.sock \
  -v portainer_data:/data \
  portainer/portainer-ce:lts
```
Access the Portainer web UI from any device on the same Wi-Fi network at `https://<PIXEL_IP>:9443`.

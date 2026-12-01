# Native Docker on Google Pixel 7 Pro (`cheetah` / `gs201`) – Android 17

Dieses Repository bündelt alle Konfigurationsdateien, Skripte und Kernel-Anpassungen, um **Docker nativ** (ohne VM-Overhead) direkt auf dem Google Pixel 7 Pro unter **Android 17** mit **KernelSU-Next** zu betreiben.

## Repository-Inhalt
* **`kernel/`**: Git-Submodule auf den angepassten Sultan-6.1-Fork (`ForgeSnacks/SULTAN17`, Branch `17.0.0-cp2a`) mit aktivierten Namespaces, Cgroups, `overlayfs`, `bridge`, `veth`, `macvlan`, `ipvlan` und `IP_VS`.
* **`patches/docker_gs201.fragment`**: Dokumentiert alle ergänzten Kconfig-Optionen für `arch/arm64/configs/gs201_defconfig` (ohne `CONFIG_MEMCG` wegen Sultans `shrinker_rwlock`-Anpassung).
* **`ksu-module/docker_cgroups-ksu.zip`**: Fertiges KernelSU-Next-Modul. Mountet beim Booten automatisch `/sys/fs/cgroup`, aktiviert IP-Forwarding und setzt die Policy-Routing-Regel für Container-Internet.
* **`scripts/setup-termux-docker.sh`**: Installiert `root-repo` und `docker` in Termux und prüft die Kernel-Features über `check-config.sh`.

---

## Schritt-für-Schritt-Einrichtung

### 1. Custom Kernel bauen & flashen
1. Öffne im Kernel-Fork (`ForgeSnacks/SULTAN17`) den Tab **Actions > Manual Build** und starte einen Build mit:
   * **Device target:** `gs201`
   * **Kernel variant:** `ksu-next-susfs`
2. Lade das fertige Artifact herunter, entpacke das äußere ZIP und flashe das enthaltene **AnyKernel3-Zip** (z. B. über *Horizon Kernel Flasher* oder *Franco Kernel Manager*).
3. Starte das Pixel 7 Pro neu und prüfe im **KernelSU-Next Manager**, ob der Status **Arbeitet** angezeigt wird.

### 2. Cgroup- & Netzwerk-Modul installieren
1. Übertrage `ksu-module/docker_cgroups-ksu.zip` auf dein Pixel 7 Pro.
2. Öffne den **KernelSU-Next Manager > Module > Installieren**, wähle `docker_cgroups-ksu.zip` aus und starte das Gerät neu.

### 3. Docker in Termux einrichten & starten
1. Öffne **Termux** und führe das Setup-Skript aus:
   ```bash
   bash setup-termux-docker.sh
   ```
2. Starte den Docker-Daemon als Root:
   ```bash
   sudo dockerd --iptables=true --storage-driver=overlay2 &
   ```
3. Teste die Installation mit einem ersten Container:
   ```bash
   sudo docker run --rm hello-world
   ```

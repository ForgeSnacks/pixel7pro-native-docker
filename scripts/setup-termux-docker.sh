#!/data/data/com.termux/files/usr/bin/bash
set -e
pkg update && pkg upgrade -y
pkg install -y root-repo curl
pkg install -y docker
curl -fsSL https://githubusercontent.com | bash
echo "Fertig! Starte Docker mit: sudo dockerd --iptables=true --storage-driver=overlay2 &"

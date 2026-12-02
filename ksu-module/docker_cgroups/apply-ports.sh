#!/system/bin/sh
CONF=/data/adb/docker/ports.conf

add_rule() {
    ip rule show | grep -q "$1" || ip rule add $2 lookup main pref 1 2>/dev/null
}
add_rule "from 172.16.0.0/12" "from 172.16.0.0/12"
add_rule "to 172.16.0.0/12" "to 172.16.0.0/12"

[ -f "$CONF" ] || { echo "ports.conf fehlt: $CONF"; exit 0; }

grep -E '^[0-9]+' "$CONF" | while read -r port _; do
    iptables -C INPUT -p tcp --dport "$port" -j ACCEPT 2>/dev/null || \
        iptables -I INPUT -p tcp --dport "$port" -j ACCEPT
done

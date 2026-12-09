#!/bin/sh
# Bring up WiFi (wlan0) on every boot.
#
# The host owns WiFi so it keeps working after the setup wizard exits.
# The wizard (and later cortex-bridge) only changes the config on /data
# and tells this wpa_supplicant to reload it through its control socket.
#
# Config: /data/config/wpa_supplicant.conf (persists across reboots and
# A/B OS updates). Until setup has added a network it only holds the
# control-socket settings, so wpa_supplicant runs idle and can still scan.

IFACE=wlan0
CONF=/data/config/wpa_supplicant.conf
CTRL=/var/run/wpa_supplicant
# Optional MAC override, e.g. when a network registration is tied to a
# specific address. Use a locally administered address (2nd hex digit of the
# first byte is 2, 6, a or e). The factory address is saved alongside it.
MAC_FILE=/data/config/$IFACE.mac
FACTORY_MAC_FILE=/data/config/$IFACE.factory-mac

case "$1" in
    start)
        [ -e /sys/class/net/$IFACE ] || { echo "wifi: no $IFACE, skipping"; exit 0; }

        mkdir -p /data/config "$CTRL"

        # Record the factory MAC once, before anything changes it.
        [ -f "$FACTORY_MAC_FILE" ] || cat /sys/class/net/$IFACE/address > "$FACTORY_MAC_FILE"

        if [ -s "$MAC_FILE" ]; then
            MAC=$(tr -d ' \n' < "$MAC_FILE")
            echo "wifi: setting $IFACE MAC to $MAC"
            ip link set dev $IFACE down
            ip link set dev $IFACE address "$MAC" || echo "wifi: could not set MAC"
            ip link set dev $IFACE up
        fi
        if [ ! -f "$CONF" ]; then
            printf 'ctrl_interface=%s\nupdate_config=1\nap_scan=1\n' "$CTRL" > "$CONF"
            chmod 600 "$CONF"
        fi

        echo "wifi: starting wpa_supplicant on $IFACE"
        rm -f "$CTRL/$IFACE"
        wpa_supplicant -B -i $IFACE -c "$CONF" || echo "wifi: wpa_supplicant failed"

        # -b: keep retrying in the background until WiFi joins a network,
        # so boot never waits for a lease (same as eth0's udhcpc_opts -b).
        udhcpc -b -i $IFACE -p /var/run/udhcpc.$IFACE.pid >/dev/null 2>&1
        ;;
    stop)
        [ -f /var/run/udhcpc.$IFACE.pid ] && kill "$(cat /var/run/udhcpc.$IFACE.pid)" 2>/dev/null
        killall wpa_supplicant 2>/dev/null
        ;;
    *)
        echo "Usage: $0 {start|stop}"
        exit 1
        ;;
esac

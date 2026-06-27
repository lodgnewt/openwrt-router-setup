#!/bin/sh

# ====== OpenWrt Smart Repeater Setup v3.0 ======
#
# Target device : CUDY TR3000 (2 radio modules)
# OpenWrt       : 25.x
# Role          : Smart repeater
#                 - Connects to upstream router via 2.4 GHz STA (wwan)
#                 - Broadcasts its own 5 GHz AP on LAN
#                 - Wired WAN as primary uplink (lower metric)
#                 - Wireless WAN as secondary uplink (higher metric)
#
# ====== HOW TO RUN ======
#
# Copy script to router:
#   scp -O setup.sh root@192.168.1.1:/tmp/
#
# Connect:
#   ssh root@192.168.1.1
#
# Make executable and run:
#   chmod +x /tmp/setup.sh && /tmp/setup.sh
#
# After execution:
#   - SSH session will disconnect (network restart)
#   - Router LAN IP will change to LAN_IP value below
#   - Reconnect: ssh root@<LAN_IP>
#   - Run validate.sh to verify the configuration
#
# ====== OPTIONAL: DNS MODE SWITCH ======
#
# Current mode (strict):
#   - dnsmasq ignores upstream DNS from WAN/WWAN
#   - uses only manually defined DNS servers (1.1.1.1, 8.8.8.8)
#
# Switch to upstream DNS via LuCI:
#   Network -> DNS
#   Tab "Resolv & Hosts Files" -> uncheck "Ignore resolv file"
#   Tab "Forwards"             -> remove 1.1.1.1 and 8.8.8.8
#
# CLI equivalent:
#   uci set dhcp.@dnsmasq[0].noresolv='0'
#   uci -q delete dhcp.@dnsmasq[0].server
#   uci commit dhcp
#   /etc/init.d/dnsmasq restart
#
#   Result: dnsmasq will use DNS received from WAN/WWAN
#           (/tmp/resolv.conf.auto)
#

# ====== USER SETTINGS ======
# Upstream router credentials (the network this router connects to)
MAIN_SSID=""
MAIN_PASS=""

# This router's own AP credentials (broadcast to local clients)
MY_SSID=""
MY_PASS=""

# LAN IP for this router after setup
# Reconnect via SSH to this address after network restart
LAN_IP="10.10.2.1"

# Source subnet allowed to reach admin interfaces (SSH / HTTP / HTTPS)
# Typically the upstream router's LAN subnet
MAIN_NET="192.168.1.0/24"

# ====== SAFETY ======
# Validate required variables before making any changes
for var in MAIN_SSID MAIN_PASS MY_SSID MY_PASS; do
    eval val=\$$var
    if [ -z "$val" ]; then
        echo "ERROR: $var is not set. Fill in USER SETTINGS and re-run."
        exit 1
    fi
done

# Print all executed commands for easier debugging
set -x

echo "=== OpenWrt Smart Repeater Setup v3.0 ==="
echo "New LAN IP : $LAN_IP"
echo "SSH connection will be interrupted after network restart."
echo

# ====== [1/5] NETWORK ======
# Configure:
#   lan   — static IP bridge for local clients
#   wan   — wired uplink (primary, metric 10)
#   wwan  — wireless uplink via STA (secondary, metric 20)
#   wan6  — disabled (IPv6 not used)
echo "[1/5] Configuring network..."

uci batch <<EOF
set network.lan.device='br-lan'
set network.lan.proto='static'
set network.lan.ipaddr='$LAN_IP'
set network.lan.netmask='255.255.255.0'
set network.lan.ip6assign='0'
set network.lan.ipv6='0'
set network.lan.delegate='0'

# Wired WAN — primary uplink (lower metric = higher priority)
set network.wan.proto='dhcp'
set network.wan.metric='10'
set network.wan.ipv6='0'
set network.wan.delegate='0'

# Wireless WAN — secondary uplink, used when cable is unplugged
set network.wwan=interface
set network.wwan.proto='dhcp'
set network.wwan.metric='20'
set network.wwan.peerdns='0'
set network.wwan.ipv6='0'
set network.wwan.delegate='0'

# Disable IPv6 WAN interface entirely
set network.wan6.proto='none'
set network.wan6.delegate='0'
EOF

# Clean up any leftover IPv6 hints and custom DNS on wwan
# (peerdns=0 prevents upstream DNS from being used, but we remove
# any previously set static DNS entries too, just to be safe)
uci -q delete network.lan.ip6hint
uci -q delete network.wwan.dns

uci commit network

# ====== [2/5] WIRELESS ======
# radio0 (2.4 GHz) — STA mode, connects to upstream router (wwan interface)
# radio1 (5 GHz)   — AP mode, broadcasts local SSID (lan interface)
#
# Default interfaces are removed first to avoid duplicate/conflicting entries
echo "[2/5] Configuring Wi-Fi..."

# Remove factory default interfaces if they exist (safe with -q)
uci -q delete wireless.default_radio0
uci -q delete wireless.default_radio1

uci batch <<EOF
# 2.4 GHz STA — uplink to upstream router
set wireless.sta=wifi-iface
set wireless.sta.device='radio0'
set wireless.sta.mode='sta'
set wireless.sta.ssid='$MAIN_SSID'
set wireless.sta.encryption='psk2'
set wireless.sta.key='$MAIN_PASS'
set wireless.sta.network='wwan'

# 5 GHz AP — local clients connect here
set wireless.ap=wifi-iface
set wireless.ap.device='radio1'
set wireless.ap.mode='ap'
set wireless.ap.ssid='$MY_SSID'
set wireless.ap.encryption='psk2'
set wireless.ap.key='$MY_PASS'
set wireless.ap.network='lan'
EOF

uci commit wireless

# ====== [3/5] DHCP / DNS ======
# DHCP server for LAN clients:
#   pool  : <LAN_IP>.100 — <LAN_IP>.249 (150 leases)
#   lease : 12 hours
#
# DNS (strict mode):
#   dnsmasq does NOT forward to upstream resolvers from WAN/WWAN
#   uses only 1.1.1.1 and 8.8.8.8 defined here
#
# IPv6 services (DHCPv6 / RA / NDP) are disabled on LAN
echo "[3/5] Configuring DHCP and DNS..."

uci batch <<EOF
set dhcp.lan.start='100'
set dhcp.lan.limit='150'
set dhcp.lan.leasetime='12h'
set dhcp.lan.dhcpv4='server'

# Disable all IPv6 advertisement and delegation on LAN
set dhcp.lan.dhcpv6='disabled'
set dhcp.lan.ra='disabled'
set dhcp.lan.ndp='disabled'

# Strict DNS: ignore resolv file from upstream, use only servers below
set dhcp.@dnsmasq[0].noresolv='1'
EOF

# Remove unused IPv6 RA settings
# uci -q delete dhcp.lan.ra_slaac
# uci -q delete dhcp.lan.ra_flags

# Reset DNS server list to avoid duplicates on re-run, then add entries
uci -q delete dhcp.@dnsmasq[0].server
uci add_list dhcp.@dnsmasq[0].server='1.1.1.1'
uci add_list dhcp.@dnsmasq[0].server='8.8.8.8'

uci commit dhcp

# ====== [4/5] FIREWALL ======
# - Add wwan interface to the existing WAN firewall zone
#   so upstream traffic through Wi-Fi is treated as untrusted
# - Allow admin access (SSH/HTTP/HTTPS) from the upstream LAN subnet only
echo "[4/5] Configuring firewall..."

# Find the WAN zone by name and add wwan to its network list
# Uses del_list + add_list to avoid duplicate entries on re-run
for zone in $(uci show firewall | grep "=zone" | cut -d'=' -f1); do
    if [ "$(uci -q get $zone.name)" = "wan" ]; then
        uci -q del_list $zone.network='wwan'
        uci add_list $zone.network='wwan'
        break
    fi
done

# Admin access rule: allow TCP 22/80/443 from upstream subnet → this router
# No dest needed — OpenWrt applies rules without dest to the INPUT chain
uci -q delete firewall.admin_access
uci set firewall.admin_access=rule
uci set firewall.admin_access.name='Allow-Admin-From-MainNet'
uci set firewall.admin_access.src='wan'
uci set firewall.admin_access.src_ip="$MAIN_NET"
uci set firewall.admin_access.proto='tcp'
uci set firewall.admin_access.dest_port='22 80 443'
uci set firewall.admin_access.target='ACCEPT'

uci commit firewall

# ====== [5/5] DISABLE IPv6 ======
# Three-layer approach to fully suppress IPv6:
#   1. Stop and disable odhcpd (DHCPv6 / RA daemon)
#   2. Remove ULA prefix so router does not self-assign IPv6 addresses
#   3. ipv6=0 and delegate=0 already set on all interfaces above
echo "[5/5] Disabling IPv6..."

/etc/init.d/odhcpd stop    2>/dev/null
/etc/init.d/odhcpd disable 2>/dev/null

# Remove global ULA prefix to prevent router-generated IPv6 addresses
uci -q delete network.globals.ula_prefix
uci commit network

# ====== APPLY CONFIGURATION ======
# dnsmasq restart is intentionally omitted here —
# it will be restarted automatically as part of network restart below
echo
echo "Applying configuration..."
echo "SSH will disconnect. Reconnect with: ssh root@$LAN_IP"
echo "Then run validate.sh to verify the setup."

# network restart also reloads firewall and triggers wifi reload in OpenWrt 25
/etc/init.d/network restart

# Explicit wifi reload as a safety measure in case network restart
# does not bring up wireless interfaces (observed on some builds)
sleep 5 && wifi reload &

echo
echo "=== DONE ==="
echo "Reconnect: ssh root@$LAN_IP"

# ====== POST-INSTALL CHECKLIST ======
# Run validate.sh after reconnecting, or check manually:
#
# 1. Interfaces
#    ip addr show
#    Expected: br-lan with $LAN_IP/24, wwan with IP from upstream router
#
# 2. Routing table
#    ip route
#    Expected:
#    - default via wwan (metric 20, used when cable unplugged)
#    - default via wan  (metric 10, preferred when cable connected)
#
# 3. Internet reachability
#    ping -c 3 1.1.1.1
#    ping -c 3 openwrt.org
#
# 4. DNS mode
#    uci get dhcp.@dnsmasq[0].noresolv   → 1
#    uci show dhcp.@dnsmasq[0] | grep server  → 1.1.1.1 / 8.8.8.8
#
# 5. Firewall — wwan in WAN zone
#    uci show firewall | grep wwan
#
# 6. Admin access rule
#    uci show firewall.admin_access
#
# 7. IPv6 suppressed on all interfaces
#    uci show network | grep -E 'ipv6|delegate|ula'
#    Expected: ipv6='0', delegate='0', no ula_prefix
#
# 8. DHCPv6 / RA / NDP disabled on LAN
#    uci show dhcp.lan | grep -E 'dhcpv6|ra|ndp'
#    Expected: dhcpv6='disabled', ra='disabled', ndp='disabled'
#
# 9. odhcpd disabled
#    /etc/init.d/odhcpd enabled && echo enabled || echo disabled
#    Expected: disabled
#
# 10. Package manager reachable
#     apk update
#     Expected: package lists downloaded successfully
#
# ====== END OF CHECKLIST ======

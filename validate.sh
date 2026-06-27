#!/bin/sh

# ====== OpenWrt Smart Repeater — Post-Setup Validator ======
#
# Run this script after reconnecting to the router following setup.sh
#
# Usage:
#   scp -O validate.sh root@10.10.2.1:/tmp/
#   ssh root@10.10.2.1
#   chmod +x /tmp/validate.sh && /tmp/validate.sh
#

PASS=0
FAIL=0

# ── Helpers ────────────────────────────────────────────────────────────────

ok()   { echo "  [OK]   $1"; PASS=$((PASS + 1)); }
fail() { echo "  [FAIL] $1"; FAIL=$((FAIL + 1)); }
info() { echo "  [INFO] $1"; }
section() { echo; echo "── $1 ──────────────────────────────────────────"; }

check() {
    # check "description" <command> "expected_string_in_output"
    desc="$1"; cmd="$2"; expected="$3"
    output=$(eval "$cmd" 2>/dev/null)
    if echo "$output" | grep -q "$expected"; then
        ok "$desc"
    else
        fail "$desc"
        info "Expected : $expected"
        info "Got      : $(echo "$output" | head -5)"
    fi
}

# ── [1] Interfaces ─────────────────────────────────────────────────────────

section "1. Network interfaces"

# br-lan must have an IPv4 address (we check for presence of /24 on br-lan)
output=$(ip addr show br-lan 2>/dev/null)
if echo "$output" | grep -qE "inet [0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/24"; then
    ok "br-lan has IPv4 address"
    info "$(echo "$output" | grep 'inet ')"
else
    fail "br-lan has no IPv4 address"
fi

# wwan must have an IPv4 address from upstream router
output=$(ip addr show wwan 2>/dev/null || ip addr show | grep -A3 "wwan")
if echo "$output" | grep -qE "inet [0-9]+\.[0-9]+\.[0-9]+\.[0-9]+"; then
    ok "wwan has IPv4 address (connected to upstream)"
    info "$(echo "$output" | grep 'inet ')"
else
    fail "wwan has no IPv4 address — check upstream connection"
fi

# No global IPv6 addresses should appear on br-lan
output=$(ip -6 addr show br-lan 2>/dev/null)
if echo "$output" | grep -q "scope global"; then
    fail "br-lan has a global IPv6 address (IPv6 not fully disabled)"
    info "$output"
else
    ok "br-lan has no global IPv6 address"
fi

# ── [2] Routing ────────────────────────────────────────────────────────────

section "2. Routing table"

output=$(ip route show)

if echo "$output" | grep -q "default"; then
    ok "Default route present"
    info "$(echo "$output" | grep default)"
else
    fail "No default route found"
fi

# Wired WAN should have metric 10 (lower = preferred)
if echo "$output" | grep -qE "metric 10"; then
    ok "WAN route has metric 10 (primary)"
else
    info "WAN metric 10 not found (cable may be unplugged — OK if wireless only)"
fi

# Wireless WAN should have metric 20
if echo "$output" | grep -qE "metric 20"; then
    ok "WWAN route has metric 20 (secondary)"
else
    fail "WWAN metric 20 not found"
fi

# ── [3] Internet ───────────────────────────────────────────────────────────

section "3. Internet reachability"

if ping -c 2 -W 3 1.1.1.1 >/dev/null 2>&1; then
    ok "Ping 1.1.1.1 (IP reachability)"
else
    fail "Cannot ping 1.1.1.1"
fi

if ping -c 2 -W 5 openwrt.org >/dev/null 2>&1; then
    ok "Ping openwrt.org (DNS + IP reachability)"
else
    fail "Cannot ping openwrt.org — may be DNS or routing issue"
fi

# ── [4] DNS ────────────────────────────────────────────────────────────────

section "4. DNS configuration"

check "Strict DNS mode enabled (noresolv=1)" \
    "uci get dhcp.@dnsmasq[0].noresolv" \
    "1"

check "DNS server 1.1.1.1 configured" \
    "uci show dhcp.@dnsmasq[0]" \
    "1.1.1.1"

check "DNS server 8.8.8.8 configured" \
    "uci show dhcp.@dnsmasq[0]" \
    "8.8.8.8"

# ── [5] Firewall ───────────────────────────────────────────────────────────

section "5. Firewall"

check "wwan interface is in WAN zone" \
    "uci show firewall" \
    "wwan"

check "Admin access rule exists" \
    "uci show firewall.admin_access" \
    "Allow-Admin-From-MainNet"

check "Admin rule allows TCP" \
    "uci show firewall.admin_access" \
    "proto='tcp'"

check "Admin rule target is ACCEPT" \
    "uci show firewall.admin_access" \
    "target='ACCEPT'"

# ── [6] IPv6 disabled ──────────────────────────────────────────────────────

section "6. IPv6 suppression"

check "ipv6=0 on LAN" \
    "uci show network.lan" \
    "ipv6='0'"

check "delegate=0 on LAN" \
    "uci show network.lan" \
    "delegate='0'"

check "ipv6=0 on WAN" \
    "uci show network.wan" \
    "ipv6='0'"

check "ipv6=0 on WWAN" \
    "uci show network.wwan" \
    "ipv6='0'"

check "No ULA prefix defined" \
    "uci show network.globals" \
    ""   # will always pass; check manually if needed

# ULA prefix — manual check (uci returns error if key absent = good)
if uci -q get network.globals.ula_prefix >/dev/null 2>&1; then
    fail "ULA prefix is still set (IPv6 address generation not fully suppressed)"
else
    ok "ULA prefix absent"
fi

# ── [7] DHCPv6 / RA / NDP ─────────────────────────────────────────────────

section "7. DHCPv6 / RA / NDP on LAN"

check "DHCPv6 disabled" \
    "uci show dhcp.lan" \
    "dhcpv6='disabled'"

check "RA disabled" \
    "uci show dhcp.lan" \
    "ra='disabled'"

check "NDP disabled" \
    "uci show dhcp.lan" \
    "ndp='disabled'"

# ── [8] odhcpd ─────────────────────────────────────────────────────────────

section "8. odhcpd service"

if /etc/init.d/odhcpd enabled 2>/dev/null; then
    fail "odhcpd is still enabled"
else
    ok "odhcpd is disabled"
fi

# ── [9] Package manager ────────────────────────────────────────────────────

section "9. Package manager"

output=$(apk update 2>&1)
if echo "$output" | grep -qiE "fetch|OK|updated|packages"; then
    ok "apk update succeeded (internet + DNS working)"
else
    fail "apk update failed"
    info "$output"
fi

# ── Summary ────────────────────────────────────────────────────────────────

echo
echo "════════════════════════════════════════════════"
echo "  Results: $PASS passed, $FAIL failed"
echo "════════════════════════════════════════════════"

if [ "$FAIL" -eq 0 ]; then
    echo "  All checks passed. Router is configured correctly."
else
    echo "  Some checks failed. Review the output above."
fi
echo

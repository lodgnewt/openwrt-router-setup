# OpenWrt Smart Repeater Setup v3.0

**Target device:** CUDY TR3000 (2 radio modules)  
**OpenWrt:** 25.x  
**Role:** Smart repeater

- Connects to upstream router via 2.4 GHz STA (wwan)
- Broadcasts its own 5 GHz AP on LAN
- Wired WAN as primary uplink (lower metric)
- Wireless WAN as secondary uplink (higher metric)

---

# HOW TO RUN

### Copy script to router

```bash
scp -O setup.sh root@192.168.1.1:/tmp/
```

### Connect

```bash
ssh root@192.168.1.1
```

### Make executable and run

```bash
chmod +x /tmp/setup.sh && /tmp/setup.sh
```

### After execution

- SSH session will disconnect (network restart)
- Router LAN IP will change to `LAN_IP` value below
- Reconnect:

```bash
ssh root@<LAN_IP>
```

- Run `validate.sh` to verify the configuration

---

# OPTIONAL: DNS MODE SWITCH

### Current mode (strict)

- dnsmasq ignores upstream DNS from WAN/WWAN
- uses only manually defined DNS servers (`1.1.1.1`, `8.8.8.8`)

### Switch to upstream DNS via LuCI

```text
Network -> DNS

Tab "Resolv & Hosts Files" -> uncheck "Ignore resolv file"

Tab "Forwards" -> remove 1.1.1.1 and 8.8.8.8
```

### CLI equivalent

```bash
uci set dhcp.@dnsmasq[0].noresolv='0'
uci -q delete dhcp.@dnsmasq[0].server
uci commit dhcp
/etc/init.d/dnsmasq restart
```

Result:

```text
dnsmasq will use DNS received from WAN/WWAN
(/tmp/resolv.conf.auto)
```

---

# POST-INSTALL CHECKLIST

Run `validate.sh` after reconnecting, or check manually.

## 1. Interfaces

```bash
ip addr show
```

Expected:

- br-lan with `$LAN_IP/24`
- wwan with IP from upstream router

---

## 2. Routing table

```bash
ip route
```

Expected:

- default via wwan (metric 20, used when cable unplugged)
- default via wan (metric 10, preferred when cable connected)

---

## 3. Internet reachability

```bash
ping -c 3 1.1.1.1
ping -c 3 openwrt.org
```

---

## 4. DNS mode

```bash
uci get dhcp.@dnsmasq[0].noresolv
```

Expected:

```text
1
```

```bash
uci show dhcp.@dnsmasq[0] | grep server
```

Expected:

```text
1.1.1.1
8.8.8.8
```

---

## 5. Firewall — wwan in WAN zone

```bash
uci show firewall | grep wwan
```

---

## 6. Admin access rule

```bash
uci show firewall.admin_access
```

---

## 7. IPv6 suppressed on all interfaces

```bash
uci show network | grep -E 'ipv6|delegate|ula'
```

Expected:

- `ipv6='0'`
- `delegate='0'`
- no `ula_prefix`

---

## 8. DHCPv6 / RA / NDP disabled on LAN

```bash
uci show dhcp.lan | grep -E 'dhcpv6|ra|ndp'
```

Expected:

- `dhcpv6='disabled'`
- `ra='disabled'`
- `ndp='disabled'`

---

## 9. odhcpd disabled

```bash
/etc/init.d/odhcpd enabled && echo enabled || echo disabled
```

Expected:

```text
disabled
```

---

## 10. Package manager reachable

```bash
apk update
```

Expected:

```text
package lists downloaded successfully
```
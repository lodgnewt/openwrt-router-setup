# OpenWrt Smart Repeater Setup v3.0

## Overview

| Parameter | Value |
|-----------|-------|
| **Target device** | CUDY TR3000 (2 radio modules) |
| **OpenWrt** | 25.x |
| **Role** | Smart Repeater |

### Features

- Connects to the upstream router via **2.4 GHz STA (wwan)**.
- Broadcasts its own **5 GHz Access Point** on the LAN.
- Uses **wired WAN** as the primary uplink (lower metric).
- Automatically falls back to **wireless WAN** (higher metric).

---

# How to Run

### 1. Copy the script to the router

```bash
scp -O setup.sh root@192.168.1.1:/tmp/
```

### 2. Connect via SSH

```bash
ssh root@192.168.1.1
```

### 3. Make the script executable and run it

```bash
chmod +x /tmp/setup.sh
/tmp/setup.sh
```

---

## What Happens After Execution

- SSH session will disconnect because the network is restarted.
- Router LAN IP will change to the configured `LAN_IP`.
- Reconnect using:

```bash
ssh root@<LAN_IP>
```

- Run `validate.sh` to verify the configuration.

---

# Optional: DNS Mode Switch

## Current Mode (Strict DNS)

The script configures **dnsmasq** to:

- Ignore DNS servers received from WAN/WWAN.
- Use only manually configured DNS servers:
  - `1.1.1.1`
  - `8.8.8.8`

---

## Switch to Upstream DNS (LuCI)

Navigate to:

```
Network → DNS
```

Then:

1. Open **Resolv & Hosts Files**
   - Uncheck **Ignore resolv file**
2. Open **Forwards**
   - Remove:
     - `1.1.1.1`
     - `8.8.8.8`

---

## CLI Equivalent

```bash
uci set dhcp.@dnsmasq[0].noresolv='0'
uci -q delete dhcp.@dnsmasq[0].server
uci commit dhcp
/etc/init.d/dnsmasq restart
```

After that, **dnsmasq** will use the DNS servers received from WAN/WWAN:

```
/tmp/resolv.conf.auto
```
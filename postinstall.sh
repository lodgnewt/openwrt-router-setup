#!/bin/sh

# ====== OpenWrt Post-Install Script ======
#
# Installs after setup.sh has been applied and router is reachable
# at its new LAN IP.
#
# Packages installed:
#   1. AmneziaWG — WireGuard obfuscation tunnel
#        - amneziawg-tools
#        - kmod-amneziawg
#        - luci-proto-amneziawg
#        - luci-i18n-amneziawg-ru  (Russian UI translation)
#
#   2. Podkop — selective routing / bypass tool
#        - installed via official install.sh
#        - Russian LuCI language selected automatically (no prompt)
#
# ====== HOW TO RUN ======
#
#   scp -O postinstall.sh root@10.10.2.1:/tmp/
#   ssh root@10.10.2.1
#   chmod +x /tmp/postinstall.sh && /tmp/postinstall.sh
#

# ====== AWG FEED SETTINGS ======
# Update these values when moving to a newer OpenWrt or feed version.
# Feed page: https://slava-shchipunov.github.io/awg-openwrt/
#
# OpenWrt release (must match your installed version):
AWG_OPENWRT_VER="25.12.4"
# Target/subtarget for CUDU TR3000 (mediatek filogic, aarch64_cortex-a53):
AWG_TARGET="mediatek"
AWG_SUBTARGET="filogic"

# Derived feed URL — no need to edit below this line
AWG_FEED_BASE="https://slava-shchipunov.github.io/awg-openwrt"
AWG_KEY_URL="${AWG_FEED_BASE}/keys/awg-openwrt-feed.pem"
AWG_REPO_URL="${AWG_FEED_BASE}/${AWG_OPENWRT_VER}/${AWG_TARGET}/${AWG_SUBTARGET}/packages.adb"

# ====== SAFETY ======
set -e

echo "=== OpenWrt Post-Install Script ==="
echo

# ── Prerequisite: internet reachability ───────────────────────────────────

echo "[pre] Checking internet connectivity..."
if ! ping -c 2 -W 3 1.1.1.1 >/dev/null 2>&1; then
    echo "ERROR: No internet access. Check WAN/WWAN connection and retry."
    exit 1
fi

if ! nslookup github.com >/dev/null 2>&1; then
    echo "ERROR: DNS not working. Check dnsmasq configuration."
    exit 1
fi

echo "[pre] OK — internet and DNS are working."
echo

# ── [1/3] AmneziaWG — add custom APK feed ─────────────────────────────────
# The official OpenWrt feed does not include AmneziaWG packages.
# We add a third-party signed feed from slava-shchipunov.github.io,
# verify it with a downloaded PEM key, then install the three required
# packages plus the Russian LuCI translation.
echo "[1/3] Setting up AmneziaWG feed..."
echo "      Feed  : $AWG_REPO_URL"
echo "      Target: ${AWG_TARGET}/${AWG_SUBTARGET} (aarch64_cortex-a53)"
echo

# Create key directory if it doesn't exist (safe on re-run)
mkdir -p /etc/apk/keys

# Download and store the feed signing key
echo "[1/3] Downloading feed signing key..."
wget -O /etc/apk/keys/awg-openwrt-feed.pem "$AWG_KEY_URL" || {
    echo "ERROR: Failed to download AWG feed key."
    exit 1
}
echo "[1/3] Feed key saved to /etc/apk/keys/awg-openwrt-feed.pem"

# Add the feed URL to the custom feeds list.
# Check first to avoid duplicate entries on re-run.
FEEDS_FILE="/etc/apk/repositories.d/customfeeds.list"
mkdir -p "$(dirname "$FEEDS_FILE")"

if grep -qF "$AWG_REPO_URL" "$FEEDS_FILE" 2>/dev/null; then
    echo "[1/3] Feed already present in $FEEDS_FILE — skipping."
else
    echo "$AWG_REPO_URL" >> "$FEEDS_FILE"
    echo "[1/3] Feed URL added to $FEEDS_FILE"
fi

# ── [2/3] AmneziaWG — install packages ────────────────────────────────────
# amneziawg-tools       : userspace wg-like CLI tool
# kmod-amneziawg        : kernel module (replaces standard wireguard kmod)
# luci-proto-amneziawg  : LuCI network protocol handler (adds AWG in UI)
# luci-i18n-amneziawg-ru: Russian translation for the LuCI AWG pages
echo "[2/3] Installing AmneziaWG packages..."

apk update || { echo "ERROR: apk update failed."; exit 1; }

apk add amneziawg-tools kmod-amneziawg luci-proto-amneziawg luci-i18n-amneziawg-ru || {
    echo "ERROR: Failed to install AmneziaWG packages."
    exit 1
}

echo "[2/3] AmneziaWG installed successfully."
echo

# ── [3/3] Podkop — install via official script ────────────────────────────
# Podkop is a selective routing tool that routes chosen domains/IPs
# through a tunnel (e.g. AmneziaWG) while keeping the rest on direct.
#
# The official install.sh asks one interactive question:
#   "Русский язык интерфейса ставим? y/n"
# We pipe 'y' into stdin to answer automatically.
#
# The script also checks for https-dns-proxy conflicts and old podkop
# versions — on a fresh router neither will be present.
echo "[3/3] Installing Podkop..."
echo "      Source: https://raw.githubusercontent.com/itdoginfo/podkop/refs/heads/main/install.sh"
echo "      Russian language will be selected automatically."
echo

# Download the installer first so we can inspect it before running
wget -O /tmp/podkop_install.sh \
    https://raw.githubusercontent.com/itdoginfo/podkop/refs/heads/main/install.sh || {
    echo "ERROR: Failed to download Podkop installer."
    exit 1
}

chmod +x /tmp/podkop_install.sh

# Pass 'y' via stdin to answer the Russian language prompt.
# printf is used instead of echo for POSIX compatibility.
printf 'y\n' | sh /tmp/podkop_install.sh || {
    echo "ERROR: Podkop installation failed."
    exit 1
}

rm -f /tmp/podkop_install.sh

echo
echo "[3/3] Podkop installed successfully."

# ── Done ──────────────────────────────────────────────────────────────────

echo
echo "=== POST-INSTALL COMPLETE ==="
echo
echo "Installed:"
echo "  - amneziawg-tools"
echo "  - kmod-amneziawg"
echo "  - luci-proto-amneziawg"
echo "  - luci-i18n-amneziawg-ru"
echo "  - podkop + luci-app-podkop (Russian)"
echo
echo "Next steps:"
echo "  1. Open LuCI: http://10.10.2.1"
echo "  2. Network -> Interfaces -> Add new interface -> Protocol: AmneziaWG"
echo "  3. Services -> Podkop -> configure tunnel and domain lists"
echo

# ====== POST-INSTALL VERIFICATION ======
# Quick sanity check — verify key packages are present
echo "--- Package verification ---"
for pkg in amneziawg-tools kmod-amneziawg luci-proto-amneziawg podkop; do
    if apk list --installed 2>/dev/null | grep -q "^$pkg"; then
        echo "  [OK]   $pkg"
    else
        echo "  [WARN] $pkg not found in installed list — check manually"
    fi
done
echo "----------------------------"
echo

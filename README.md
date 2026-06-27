 ====== OpenWrt Smart Repeater Setup v3.0 ======

 Target device : CUDY TR3000 (2 radio modules)
 OpenWrt       : 25.x
 Role          : Smart repeater
                 - Connects to upstream router via 2.4 GHz STA (wwan)
                 - Broadcasts its own 5 GHz AP on LAN
                 - Wired WAN as primary uplink (lower metric)
                 - Wireless WAN as secondary uplink (higher metric)

 ====== HOW TO RUN ======

 Copy script to router:
   scp -O setup.sh root@192.168.1.1:/tmp/

 Connect:
   ssh root@192.168.1.1

 Make executable and run:
   chmod +x /tmp/setup.sh && /tmp/setup.sh

 After execution:
   - SSH session will disconnect (network restart)
   - Router LAN IP will change to LAN_IP value below
   - Reconnect: ssh root@<LAN_IP>
   - Run validate.sh to verify the configuration

 ====== OPTIONAL: DNS MODE SWITCH ======

 Current mode (strict):
   - dnsmasq ignores upstream DNS from WAN/WWAN
   - uses only manually defined DNS servers (1.1.1.1, 8.8.8.8)

 Switch to upstream DNS via LuCI:
   Network -> DNS
   Tab "Resolv & Hosts Files" -> uncheck "Ignore resolv file"
   Tab "Forwards"             -> remove 1.1.1.1 and 8.8.8.8

 CLI equivalent:
   uci set dhcp.@dnsmasq[0].noresolv='0'
   uci -q delete dhcp.@dnsmasq[0].server
   uci commit dhcp
   /etc/init.d/dnsmasq restart

   Result: dnsmasq will use DNS received from WAN/WWAN
           (/tmp/resolv.conf.auto)

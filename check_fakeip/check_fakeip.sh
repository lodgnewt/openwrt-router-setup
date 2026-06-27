#!/bin/sh

# how to use
# in browser dev console:
# [...new Set(
#     performance.getEntriesByType("resource")
#         .map(r => new URL(r.name).hostname)
# )].sort()
# cat domains.txt | ./check_fakeip.sh

DNS=10.10.2.1

while read host; do
    ip=$(dig +short "$host" @"$DNS" | head -n1)
    case "$ip" in
        198.18.*|198.19.*)
            echo "[OK]   $host -> $ip"
            ;;
        *)
            echo "[MISS] $host -> $ip"
            ;;
    esac
done

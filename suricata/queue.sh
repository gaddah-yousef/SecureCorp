#!/bin/bash
set -eu
rule() {
    local chain=$1
    shift
    local args=("$chain" "$@" -j NFQUEUE --queue-num 42 --queue-bypass)
    if iptables -w -t mangle -C "${args[@]}" 2>/dev/null; then
        if [[ $mode == stop ]]; then iptables -w -t mangle -D "${args[@]}"; fi
    elif [[ $mode == start ]]; then
        iptables -w -t mangle -A "${args[@]}"
    fi
}
mode=$1
rule FORWARD -i enp0s8
rule FORWARD -o enp0s8
rule OUTPUT -o enp0s9 -d 192.168.20.10 -p udp --dport 53
rule INPUT -i enp0s9 -s 192.168.20.10 -p udp --sport 53

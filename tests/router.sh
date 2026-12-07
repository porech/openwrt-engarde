#!/bin/sh
# Run as root on a disposable OpenWrt VM with this feed installed and an empty
# /etc/config/engarde (apart from the disabled global section). Needs ip-full
# and kernel veth/network namespaces. No Internet or production keys required.
set -eu
[ -z "$(uci show engarde | grep '=instance$' || true)" ]
[ "$(uci -q get engarde.global.enabled)" = 0 ]
umask 077
dir=$(mktemp -d)
cp /etc/config/engarde "$dir/uci"
ns=eg-feed-test
edge=/etc/wireguard/egfield.conf
hub=$dir/eghub.conf
[ ! -e "$edge" ]
hub_run() { ip netns exec "$ns" "$@"; }
cleanup() {
	/etc/init.d/engarde stop >/dev/null 2>&1 || true
	hub_run wg-engarde down "$hub" >/dev/null 2>&1 || true
	ip netns del "$ns" || true
	ip link del etesta 2>/dev/null || true
	ip link del etestb 2>/dev/null || true
	cp "$dir/uci" /etc/config/engarde
	rm -f "$edge"
	rm -rf "$dir"
}
ip netns add "$ns"
trap cleanup EXIT
hub_run ip link set lo up
line() {
	ip link add "$1" type veth peer name "$2"
	ip link set "$2" netns "$ns"
	ip addr add "198.18.$3.2/24" dev "$1"
	hub_run ip addr add "198.18.$3.1/24" dev "$2"
	ip link set "$1" up
	hub_run ip link set "$2" up
}
line etesta etestha 41
wg genkey > "$dir/client.key"
wg genkey > "$dir/server.key"
mkdir -p /etc/wireguard
cat > "$hub" <<CONF
[Interface]
PrivateKey = $(cat "$dir/server.key")
ListenPort = 51911
Address = 10.232.0.1/32
[Peer]
PublicKey = $(wg pubkey < "$dir/client.key")
AllowedIPs = 10.232.0.2/32
CONF
cat > "$edge" <<CONF
[Interface]
PrivateKey = $(cat "$dir/client.key")
Address = 10.232.0.2/32
[Peer]
PublicKey = $(wg pubkey < "$dir/server.key")
AllowedIPs = 10.232.0.1/32
Endpoint = 198.18.41.1:51911
CONF
hub_run wg-engarde up "$hub"
uci batch <<'CONFIG'
set engarde.global.enabled='1'
set engarde.field=instance
set engarde.field.enabled='1'
set engarde.field.type='managed'
set engarde.field.profile='egfield'
set engarde.field.webmanager_port='19007'
set engarde.field.webmanager_username='test'
set engarde.field.webmanager_password='lab-only'
add_list engarde.field.interface_label='etestb=Second link'
set engarde.backup=dst_override
set engarde.backup.instance='field'
set engarde.backup.interface='etestb'
set engarde.backup.dst_addr='198.18.42.1'
set engarde.backup.dst_port='51911'
commit engarde
CONFIG
/etc/init.d/engarde start
ubus call luci.engarde list_profiles | grep -q egfield
ubus call luci.engarde list_instances | grep -q managed
status() { ubus call luci.engarde get_status '{"instance":"field"}'; }
await_paths() {
	for i in $(seq 1 20); do
		[ "$(status | jsonfilter -e '@.replication[0].validated')" = "$1" ] && return 0
		sleep 1
	done
	return 1
}
await_paths 1
line etestb etesthb 42
await_paths 2
ping -c 4 -W 2 10.232.0.1
[ "$(status | jsonfilter -e '@.replication[0].extraCopies')" -gt 0 ]
status | grep -q 'Second link'
ubus call luci.engarde exclude_interface '{"instance":"field","interface":"etestb"}' >/dev/null
await_paths 1
ubus call luci.engarde include_interface '{"instance":"field","interface":"etestb"}' >/dev/null
await_paths 2
pid=$(pidof wg-engarde)
/etc/init.d/engarde reload
sleep 2
[ "$(pidof wg-engarde)" = "$pid" ]
uci set engarde.field.webmanager_port='19008'
uci commit engarde
/etc/init.d/engarde reload
await_paths 2
ip addr del 198.18.42.2/24 dev etestb
ip addr add 198.18.42.9/24 dev etestb
ping -c 3 -W 2 10.232.0.1
await_paths 2
/etc/init.d/engarde stop
for i in $(seq 1 30); do [ ! -e /sys/class/net/egfield ] && break; sleep 1; done
[ ! -e /sys/class/net/egfield ]
! ip route show 10.232.0.1 | grep -q egfield
echo 'PASS procd lifecycle, LuCI RPC, replicated traffic, hotplug and renumbering'

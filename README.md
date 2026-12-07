# Engarde v2 for OpenWrt

Use a normal WireGuard profile on a router with several Internet connections. Engarde discovers the available uplinks and sends a copy over each validated path to an Engarde peer. Ordinary WireGuard peers can share the same managed listener and use one path. LuCI shows which links actually carried the copies. [How Engarde works](https://github.com/porech/engarde/tree/v2)

**This is the development feed for v2. Both Engarde ends must run v2.** A v1 client with a v2 server, or a v2 client with a v1 server, is unsupported. Schedule both upgrades together. Existing v1 installations use the [main feed branch](https://github.com/porech/openwrt-engarde/tree/main).

## Install the development packages

Open a successful [v2 package build](https://github.com/porech/openwrt-engarde/actions/workflows/build.yml?query=branch%3Av2) while signed in to GitHub. Download the artifact matching your OpenWrt series and package architecture. The build matrix covers **24.10 (.ipk)** and **25.12 (.apk)** on x86_64, aarch64_generic and arm_cortex-a7_neon-vfpv4. Check the router's architecture with `opkg print-architecture` or `apk --print-arch`. Use the router's own distribution feeds for kernel modules and other dependencies.

Extract the artifact on your computer, check `SHA256SUMS`, then copy the extracted files to a fresh directory on the router, such as `/tmp/engarde-v2`. These downloads are development packages from GitHub Actions. The existing public package feed serves v1.

On **24.10**, for a managed tunnel with LuCI:

```sh
cd /tmp/engarde-v2
opkg update
opkg install ./engarde-client_*.ipk ./wg-engarde_*.ipk ./luci-app-engarde_*.ipk
```

On **25.12**, use the public key from the same build. The temporary key directory includes the router's trusted distribution keys so apk can also verify dependencies.

```sh
cd /tmp/engarde-v2
mkdir -p keys
cp /etc/apk/keys/* keys/
cp engarde-build.pem keys/
apk --keys-dir "$PWD/keys" add ./engarde-client-*.apk ./wg-engarde-*.apk ./luci-app-engarde-*.apk
```

`wg-engarde` runs the integrated tunnel. `engarde-client` also supplies the shared UCI configuration and procd service. For the standalone relay use `engarde-client` at the initiating end and install `engarde-server` at the listening end. LuCI works with both modes. Keep a backup of `/etc/config/engarde`, `/etc/config/network` and your private profiles when migrating.

## Bring up a profile

1. Place the router's WireGuard configuration in `/etc/wireguard/field.conf` with permissions `0600`. Use a unique interface name of up to 15 characters. Set addresses, peers, allowed IPs and endpoints in that file. A listening profile can serve multiple peers on one UDP port. [Example client and server profiles](https://github.com/porech/engarde/tree/v2#getting-started)
2. Open **Services → Engarde → Instances**. Enable Engarde, add a named instance, choose **Managed WireGuard profile**, select `field.conf` and enable the instance. Choose a unique web manager port, such as `9001`, for live statistics. The default bind address is loopback, which LuCI can reach from inside the router. Save and apply.
3. Associate the resulting device `field` with the appropriate firewall zone and configure forwarding for any LAN traffic you want to route through it. If an OpenWrt logical network is needed for zone membership, use an unmanaged interface bound to that device. The managed profile owns its addresses and routes. Allow the public UDP listen port on a receiving router. Each sending uplink needs a working route to its peer.

The equivalent service configuration is:

```sh
uci set engarde.global.enabled='1'
uci set engarde.field=instance
uci set engarde.field.enabled='1'
uci set engarde.field.type='managed'
uci set engarde.field.profile='field'
uci set engarde.field.webmanager_port='9001'
uci commit engarde
/etc/init.d/engarde enable
/etc/init.d/engarde reload
```

The service reads the existing peer list. Profiles with an outgoing endpoint use client options, while passive profiles use server options. UCI supplies the optional Engarde settings for service-managed profiles. Use instance settings for interface labels, exclusions or per-interface destinations. For example, assign a different destination to the second WAN when the two cables reach different IP addresses. Reload the service after editing the WireGuard file. For a full tunnel, ensure a supported firewall backend such as nftables is installed. [Managed profile and routing details](https://github.com/porech/engarde/blob/v2/experiments/wg-bind/README.md#managed-profiles)

## Check the second link

Send traffic through the tunnel, then open **Services → Engarde → Status**. Each Engarde group shows validated paths, outgoing tunnel datagrams and additional copies. The recent multiplier uses changes between polls. A value near 2 while a stream is active means that two copies were sent per datagram. The path table shows local TX and RX counts. You can temporarily exclude a client interface and include it again while traffic is running. Use the instance configuration for persistent exclusions.

For CLI diagnostics:

```sh
wg-engarde status /etc/wireguard/field.conf
ubus call luci.engarde get_status '{"instance":"field"}'
logread -e profile-service
```

## Upgrade or keep the relay

Existing UCI `type client` and `type server` instances retain relay mode, including their listen and destination addresses, labels, overrides and web manager settings. Keep the externally managed WireGuard interface when using those instances. Install the matching v2 relay at the other end.

To move to managed mode, save the WireGuard configuration as a profile, set its peer endpoint to the public server address, and stop the old relay and the old owner of that tunnel before enabling the managed instance. Manage any given interface with only one service. If several routers connect to a studio, the studio needs one profile with a peer entry per router. [Engarde relay guide](https://github.com/porech/engarde/blob/v2/docs/relay.md)

## Build with the SDK

The recipe pins the upstream source revision and verifies its SHA-256. Use the OpenWrt SDK for the target, with Go 1.25.3, Node 22.21 and npm on the build host. Enable the standard packages and LuCI feeds and add this line to `feeds.conf`:

```text
src-git engarde https://github.com/porech/openwrt-engarde.git;v2
```

```sh
./scripts/feeds update base packages luci engarde
./scripts/feeds install -a -p engarde
./scripts/feeds install bash coreutils-stat wireguard-tools ip-full luci-base
make menuconfig
make package/engarde/compile package/luci-app-engarde/compile NO_DEPS=1 V=s
```

Select the required packages in **Network → VPN** and **LuCI → Applications**. A build from source compiles the embedded web manager. The workflow reuses the frontend built once from the same pinned revision.

The [router integration test](tests/router.sh) exercises procd, hotplug, renumbering, authenticated LuCI RPC and replication on two paths in a disposable OpenWrt VM with network namespaces and veth support.

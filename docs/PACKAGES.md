# Xiaomi BE10000 RC04 — Packages

> The signed RC04 firmware-specific APK repository is published.

## Package management

- Package manager: APK.
- Architecture: aarch64_cortex-a53.
- Target: qualcommbe/ipq95xx.
- Kernel: Linux 6.18.64.

The project uses signed firmware-specific repositories
for kernel modules and ABI-dependent packages.

Kernel modules must match the running firmware ABI.
Do not mix kernel modules from different firmware releases.

Do not disable package signature verification or force
installation across incompatible kernel ABIs.

## RC04 repository

The final repository URL, kernel ABI, package counts
and package versions will be recorded after complete
build and repository verification.

## Optional packages

The following packages are selected for optional
installation in the RC04 build configuration.

They are not selected for inclusion in the default
firmware image. Runtime compatibility remains subject
to qualification.

### Docker and container management

- dockerd
- docker
- containerd
- runc
- docker-compose
- luci-app-dockerman
- libseccomp

### AmneziaWG and WireGuard

- kmod-amneziawg
- amneziawg-tools
- luci-proto-amneziawg
- kmod-wireguard
- wireguard-tools
- luci-proto-wireguard

### Additional networking modules

- kmod-nf-socket
- kmod-nft-socket
- kmod-inet-diag
- kmod-netlink-diag
- kmod-nfnetlink-queue
- kmod-nft-queue

### Container networking dependencies

- kmod-veth
- kmod-br-netfilter
- kmod-ipt-nat
- kmod-ipt-nat6
- kmod-ipt-physdev
- kmod-ipt-extra
- kmod-ipt-conntrack
- kmod-nf-ipvs
- kmod-macvlan
- kmod-ipvlan
- kmod-vxlan
- kmod-dummy
- kmod-ipsec
- kmod-udptunnel4
- kmod-udptunnel6
- iptables-mod-extra
- iptables-mod-physdev
- ip6tables-nft

## Common application repository

https://raw.githubusercontent.com/Mfmokoc/openwrt-be10000-packages/main/common/25.12/aarch64_cortex-a53/packages.adb

The common repository provides architecture-compatible
application packages, including:

- Diskman and LuCI integration.
- Yggdrasil and LuCI integration.
- Yggdrasil Jumper.
- v2rayA and LuCI integration.
- Xray and associated geodata.

Application dependencies must remain compatible with
the installed firmware.

## Historical firmware repositories

RC03:

https://raw.githubusercontent.com/Mfmokoc/openwrt-be10000-packages/main/releases/r0-fd8ca842/packages.adb

RC02.1:

https://raw.githubusercontent.com/Mfmokoc/openwrt-be10000-packages/main/releases/r0-d3199913/packages.adb

RC02:

https://raw.githubusercontent.com/Mfmokoc/openwrt-be10000-packages/main/releases/r0-31149fe5/packages.adb

Historical repositories are retained for their matching
firmware releases. They are not interchangeable.

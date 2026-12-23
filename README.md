# Redmi AX3000 (RA81) — OpenWrt mainline port

This repository is a fork of
[`hzyitc/openwrt-redmi-ax3000`](https://github.com/hzyitc/openwrt-redmi-ax3000)
ported to the current **OpenWrt mainline** (`openwrt/openwrt` main,
`qualcommax/ipq50xx`, Linux 6.18, `stmmac` + DSA `qca8k`, APK package manager).

**Scope: Xiaomi Redmi AX3000 (model RA81, M81 hardware) only.**
Do not flash it on AX3000T, AX3000E, RA82, CR880x/M79, or any other "AX3000"
router. No hardware validation has been performed for this repository's port;
keep a full NAND/ART backup and a recovery path before flashing.

## What is included

- RA81 board support: device tree, QCA8337/DSA network layout (single SGMII
  CPU port, LAN1-3 + WAN), LEDs/buttons, UART, MAC/ART layout, `qcom,smem-part`
  and factory calibration extraction from `0:art` (0x1000 / 0x26800).
- Variant-keyed RA81 board data (`qmi-board-id=255,variant=Xiaomi-Redmi-AX3000`)
  matching the payloads used by the existing RA81 ports, selected through
  `qcom,calibration-variant`.
- Xiaomi stock bootloader A/B dual-boot support: writes the inactive
  `rootfs`/`rootfs_1` slot, arms a trial boot in preinit, confirms it at the end
  of boot, and rolls back on failure.
- Backported 256 MB ath11k memory optimizations:
  - `kmod-ath11k-smallbuffers` (from hzyitc's `ath11k-smallbuffers` branch;
    ring-size reduction required for reliable Wi-Fi on 256 MiB IPQ5018 boards);
  - ath11k RX monitor ring leak fix on firmware recovery.
- `qcom,ath11k-fw-memory-mode = <2>` on both radios, TSENS enabled, a lower
  `vm.min_free_kbytes` floor (8 MiB), and a pre-sysupgrade memory-free hook.
- NAND ECC is left to the kernel's OOB-size based default (4-bit for 64-byte
  OOB, 8-bit for >=80-byte OOB), because RA81 units exist with both ESMT
  F50D1G41LB (2048+64) and GigaDevice GD5F1GQ5REYIG flashes.
- LuCI with Simplified Chinese, firewall UI, and a few diagnostics
  (`ethtool`, `iperf3`, BBR/sched/Cake). Extra kernel modules and packages are
  built as APK packages for the target package repository.
- `mihomo` (Clash Meta) v1.19.35 core at `/usr/bin/mihomo`, from the official
  linux-arm64 release and UPX-compressed to fit the RA81 rootfs slot.

**Not included:** Qualcomm NSS offload/ECM (the upstream `stmmac` + DSA stack
is used instead; for a 1 GbE-only router this keeps the port simple and fits
"basic functionality first"), overclocking (the CPU runs at the mainline
1008 MHz operating point), the second PHY-to-PHY CPU link, and non-RA81 models.

## Hardware summary

| Item | Detail |
|---|---|
| SoC | Qualcomm IPQ5018 (marketed as IPQ5000), 2x Cortex-A53 |
| RAM / flash | 256 MiB / 128 MiB SPI-NAND, stock A/B rootfs slots (36 MiB each) |
| Switch | QCA8337, LAN1-3 on PHY0-2, WAN on PHY3, SGMII CPU port 6 |
| Wi-Fi | IPQ5018 2.4 GHz (AHB) + QCN6102 5 GHz (WCSS user PD 2, reset GPIO27) |
| UART | GPIO28/29 (`blsp0_uart1`), 115200 8n1 |

## Building with GitHub Actions

Push to `main` (the paths in `.github/workflows/build-ra81.yml` trigger it) or
run the **Build Redmi AX3000 (RA81)** workflow manually from the Actions tab.
The workflow:

1. installs the pinned standard OpenWrt feeds (`feeds.conf.default`),
2. applies `.github/ci/ra81.config` and fails if `make defconfig` drops any
   requested symbol,
3. builds the firmware for `xiaomi_redmi-ax3000` plus the extra `=m` kmods and
   packages,
4. verifies the image manifest, the target package index, and that
   `CONFIG_ATH11K_SMALLBUFFERS` actually reached the ath11k compile command,
5. uploads `ra81-firmware-<run_id>-<run_attempt>` and
   `ra81-packages-<run_id>-<run_attempt>` artifacts,
6. publishes the signed APK repository under the orphan `packages` branch at
   `<run_id>-<run_attempt>/packages.adb`.

The image contains `/etc/apk/repositories.d/distfeeds.list` pointing at
that run's `https://raw.githubusercontent.com/lhxyzCJ/openwrt-redmi-ax3000/packages/<run_id>-<run_attempt>/packages.adb`
(`customfeeds.list` is left untouched for user feeds).
The build's own public key is installed in `/etc/apk/keys/`, so extra kmods can
be installed on the device without disabling signature checks:

```sh
apk update
apk add kmod-wireguard wireguard-tools luci-proto-wireguard
```

Each build generates a new signing key; only install kernel modules from the
repository directory matching the image's `run_id-run_attempt`. The newest ten
package repositories are kept on the `packages` branch; each run's repository
URL stops working after 10 newer builds.

### Local build

```sh
sudo apt install build-essential bzip2 clang flex bison g++ gawk gettext git \
  libncurses-dev libssl-dev python3 python3-setuptools python3-venv python3-yaml \
  rsync unzip wget zlib1g-dev file device-tree-compiler swig patch pkg-config \
  zstd squashfs-tools binutils upx-ucl

./scripts/feeds update -a
./scripts/feeds install -a
cp .github/ci/ra81.config .config
make defconfig
make -j"$(nproc)"
```

Output is under `bin/targets/qualcommax/ipq50xx/`
(`openwrt-qualcommax-ipq50xx-xiaomi_redmi-ax3000-*factory.ubi`,
`*sysupgrade.bin`, `*manifest`, `profiles.json`) and
`bin/targets/qualcommax/ipq50xx/packages/` (target kmods + `packages.adb`).

## Flashing

> **Warning:** flashing replaces the bootloader-managed system slots. Back up
> all MTD partitions, especially `0:art` (unique Wi-Fi calibration and MAC
> data), before doing anything. The stock U-Boot `bootmiwifi` is required; this
> port does not modify the bootloader.

### From U-Boot (UART + TFTP)

Connect UART at 115200 8n1 and interrupt U-Boot. Put
`openwrt-qualcommax-ipq50xx-xiaomi_redmi-ax3000-squashfs-factory.ubi` into a
TFTP root, then (from the historical RA81 instructions):

```sh
setenv ipaddr 192.168.1.2
setenv serverip 192.168.1.1
tftpboot openwrt-qualcommax-ipq50xx-xiaomi_redmi-ax3000-squashfs-factory.ubi

# Flash into the inactive slot (example: system 2 / rootfs_1)
flash rootfs_1
setenv flag_try_sys2_failed 0
setenv flag_boot_rootfs 1
setenv flag_last_success 1
saveenv
reset
```

### From the stock Xiaomi firmware

Get a root shell, fetch the `squashfs-factory.ubi` image into `/tmp`, check
`cat /proc/mtd` and `/proc/cmdline`, and write to the slot that is **not**
currently running (for example mtd18 = `rootfs`, mtd19 = `rootfs_1`):

```sh
mtd="$(grep -oE 'ubi.mtd=[a-zA-Z0-9_-]*' /proc/cmdline | cut -d= -f2)"
if [ "$mtd" = "rootfs" ]; then
    ubiformat /dev/mtd19 -f /tmp/openwrt-qualcommax-ipq50xx-xiaomi_redmi-ax3000-squashfs-factory.ubi -y
    nvram set flag_try_sys2_failed=0
    nvram set flag_boot_rootfs=1
    nvram set flag_last_success=1
    nvram commit
elif [ "$mtd" = "rootfs_1" ]; then
    ubiformat /dev/mtd18 -f /tmp/openwrt-qualcommax-ipq50xx-xiaomi_redmi-ax3000-squashfs-factory.ubi -y
    nvram set flag_try_sys1_failed=0
    nvram set flag_boot_rootfs=0
    nvram set flag_last_success=0
    nvram commit
fi
reboot
```

Adjust the mtd numbers if `cat /proc/mtd` differs. Once running OpenWrt, use
`sysupgrade` with the `*sysupgrade.bin` image: it flashes the other slot
(`-s` rewrites the currently running slot instead), sets `flag_ota_reboot=1`,
confirms success at the end of init, and otherwise lets U-Boot roll back to
the previous slot. OTA tools can hold confirmation by
creating `/var/run/xiaomi-dualboot.hold`.

## Research and sources

Decisions and source links (mainline layout, BDF/board-id behavior, memory
optimizations, CI packaging) are recorded in
[`docs/PORTING_NOTES.md`](docs/PORTING_NOTES.md).

Credits: [hzyitc/openwrt-redmi-ax3000](https://github.com/hzyitc/openwrt-redmi-ax3000),
[lutvzn/RA81OpenWRT](https://github.com/lutvzn/RA81OpenWRT),
[IcySakura/redmi-ax3000-openwrt-nss](https://github.com/IcySakura/redmi-ax3000-openwrt-nss),
[7noemo/ra81-support](https://github.com/7noemo/ra81-support),
[Rainflowers686/RainWrt-AX3000](https://github.com/Rainflowers686/RainWrt-AX3000),
[kuncy7/openwrt-nss-edma](https://github.com/kuncy7/openwrt-nss-edma), and
OpenWrt contributors.

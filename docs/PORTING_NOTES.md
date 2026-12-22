# RA81 mainline port — research notes

Date: 2026-12-22. Base: `openwrt/openwrt` `main` at
`fab6c816b9161dfa60d3ce56cfc4bcf8bfa8e002` (kernel 6.18, `qualcommax/ipq50xx`).

## Decisions

### Pure OpenWrt mainline base (no NSS stack)

The user clarified that NSS offload is not required; basic functionality is
enough. Upstream main already provides the IPQ5018 platform pieces:

- `stmmac`/`dwmac-ipq5018` + DSA `qca8k` with multi-CPU/PHY-to-PHY support
  (`target/linux/qualcommax/patches-6.18/0954-*`, generic `711-06/07/08`);
- QCN6122/QCN6102 multi-PD Wi-Fi support (`ipq5018-qcn6122.dtsi`,
  `patches-6.18/0801-0820`, ath11k patches `920-925`, `931`, `903`);
- OOB-size-driven QPIC NAND ECC defaults (`0422`, matching the RA81 flash
  variants), TSENS (`0073`), fixed 1008 MHz CPU OPP (`0912`, no 1296 MHz node).

What upstream lacks for RA81 is device support (DTS, BDF, profile,
dualboot/network/LED/caldata/env scripts), which this branch adds. A local
reference branch `wip-nss` (not pushed) carries the kuncy7-based NSS/ECM stack
and was not used for the build: that out-of-tree stack (and its warning-level
debug options) is unnecessary for an RA81 basic port.

### BDF / board-id

Linux 6.18 `ath11k` takes `qmi-board-id` from the QMI capability response; on
RA81 the firmware reports `0xff`, and the mainline driver does not parse
`0:art` for a board id. It does read `qcom,calibration-variant` (and the
deprecated `qcom,ath11k-calibration-variant`). Therefore this port uses the
variant-keyed BDF files from lutvzn/IcySakura (identical payloads to hzyitc's
M81 data, repacked as `qmi-board-id=255,variant=Xiaomi-Redmi-AX3000`) and sets
`qcom,calibration-variant = "Xiaomi-Redmi-AX3000"` on both radios:

| File | SHA-256 | Payload md5 |
|---|---|---|
| `board-xiaomi_redmi-ax3000.ipq5018` | `130de587…f60f2e4` | `4ff708b50823` (0x24/M81) |
| `board-xiaomi_redmi-ax3000.qcn6122` | `593ec662…837203` | `744abea52f1f` (0x60) |

Reference: `lutvzn/RA81OpenWRT` `firmware/bdf/README.md`, hzyitc QSDK board
files, Linux v6.18 `drivers/net/wireless/ath/ath11k/core.c`/`qmi.c`.
The older BDF keyed by board-id 16/36/96 needs an ath11k board-id override
patch (RainWrt `998-…` / hzyitc 211/212), so it is not used here.

### Ethernet and DTS

- Single SGMII CPU port 6 (`gmac1` -> QCA8337 port 6); WAN is DSA port 4.
  The second PHY-to-PHY CPU link (GMAC0/port 5) is left disabled: it needs
  the open DSA conduit fix (OpenWrt PR #26511 / issue #26157, not in this
  mainline snapshot) and lutvzn reported a bridge-flooding issue when WAN is
  bridged (`lutvzn/RA81OpenWRT` `issue.md`). Basic functionality takes
  priority; software forwarding already covers the 1 GbE ports.
- NAND ECC properties are intentionally omitted. hzyitc/lutvzn hardcoded
  BCH8, which fails probe on RA81 units with ESMT F50D1G41LB (2048+64 OOB).
  Upstream `0422` rejects OOB <64, picks 4-bit for 64 <= OOB < 80 and 8-bit
  for OOB >= 80.
- `coherent_pool=2M` matches all pure-main QCN6122 boards; the 512 KiB value
  used on the NSS branch relies on that branch's secure-WCSS/MPD changes.
- `tz_region` is enlarged to 4 MiB at `0x4ac00000` per vendor layout; upstream
  `0817` provides the separate 4 MiB `tz_apps` region.
- TSENS is enabled (upstream node is enabled by default; explicit `okay` here)
  based on measurements on RA81 in lutvzn/IcySakura ports (zones read
  62-68 °C, reasonable trips).
- Wi-Fi: `q6v5_wcss` gets PCIe1/UPD2/reset GPIO27 boot-args; `wifi` uses
  `q6_wcss_pd1` + `userpd1`, `wifi1` uses `q6_wcss_pd2` + `userpd2`, mode 2,
  `bdf-addr` 0x4c400000/0x4d100000, `m3-dump-addr` 0x4df00000.
- MACs: WAN `0:art+0`, LAN `0:art+6` (matching lutvzn/hzyitc).
- UART is GPIO28/29 (`blsp0_uart1`); 7noemo's GPIO20/21 is not used.

### Backported optimizations

| Patch | Source | Why |
|---|---|---|
| `mac80211: move the driver special cflags to the driver's makefile` + `mac80211: ath11k: provide smallbuffers variant` + `951-wifi-ath11k-introduct-CONFIG_ATH11K_SMALLBUFFERS.patch` | hzyitc/openwrt-redmi-ax3000 branch `ath11k-smallbuffers`, commits `680331b71d` and `498e92f214` (rebased on current main; original author preserved) | Upstream leaves Wi-Fi disabled on 256 MiB IPQ5018 boards (e.g. `cmcc_pz-l8`, `mercusys_mr80x-v2`); hzyitc/ADCDS/MR80X evidence shows the ring reduction makes 256 MB Wi-Fi usable. PR #21495 is still open upstream. |
| `957-wifi-ath11k-free-the-rx-monitor-dst-and-desc-rings.patch` | wip-nss/kuncy7 tree backport (Adriel Santos), applies cleanly to main's ath11k stack | Fixes RX monitor ring DMA/vmalloc leaks on firmware recovery / rmmod. |
| Xiaomi dual-boot preinit/init/upgrade scripts + uboot-envtools entry | hzyitc semantics, adapted from lutvzn/IcySakura `xiaomi-dualboot` scripts | Stock `bootmiwifi` A/B slot selection and rollback; generic sysupgrade does not update Xiaomi boot flags. |
| `15_min_free_kbytes` (8 MiB) + pre-sysupgrade ath11k unload/drop caches | lutvzn/RA81OpenWRT patches 0003/0004; IcySakura overlay | 256 MiB RAM: raises MemAvailable and avoids upgrade OOM; lutvzn measured 25 -> 44-52 MiB and successful sysupgrade. |
| TSENS enabled | pure main default + lutvzn patch 0008 / Icy patch 0002 | Temperature monitoring with validated readings; no bogus trips observed. |

Skipped intentionally: NSS/ECM stack and its debug aids, 1296 MHz CPU boost
(not present on pure main; issue kuncy7/openwrt-nss-edma#78 showed memory
corruption on RA81), overclock image, second CPU link, hzyitc's old 5.15 DTS
`tz_apps` 7 MiB node, old qca-ssdk/nss-dp/swconfig/yt9215 patches, and old
ath11k 311 buffer patch (superseded by smallbuffers).

### Build / package repository

- `.github/workflows/build-ra81.yml`: RA81 build (`build` job) on
  `ubuntu-24.04` plus a separate `publish` job with `contents: write`. It uses
  the pinned feeds (`feeds.conf.default`, unused `video` feed commented out to
  avoid its Qt Kconfig dependency cycles), config `.github/ci/ra81.config`,
  dropped-symbol checks (`ca-bundle=y`, regular `kmod-ath11k` unset),
  explicit `actions/cache/restore`/`save` steps for `dl` and ccache (saved even
  when the build or verification fails), `make package/index`, output
  validation (manifest contents, `DCONFIG_ATH11K_SMALLBUFFERS` in the
  `mac80211-smallbuffers` component object `.dp.o.cmd`; `ath11k.o` is a
  composite object whose `.cmd` only stores the link command), artifact upload
  and APK repo publication.
- Extra kmods/packages are built as `=m` into
  `bin/targets/qualcommax/ipq50xx/packages/` (and feed package dirs). The
  workflow collects them into a signed APK repository on the `packages`
  branch under `<run_id>-<run_attempt>/`; the image's `distfeeds.list` lists
  `https://raw.githubusercontent.com/<owner>/<repo>/packages/<run_id>-<run_attempt>/packages.adb`
  and the image includes the matching build public key (`public-key.pem`),
  because each OpenWrt build signs its index/packages with a fresh key.
  `distfeeds.list` is build-specific (not preserved by sysupgrade), so an
  upgraded image gets its own run's URL instead of the old build's; rolling
  official snapshot feeds (different revision/kernel modules) are not mixed
  in, while `customfeeds.list` stays untouched for user feeds.
- The build/Collect step verifies the generated index with `apk adbdump`
  (expected packages present, regular `kmod-ath11k` absent) and `apk verify`
  against the build public key (index and a sample package); HTTPS access to
  the repository works because `ca-bundle` stays installed (`ca-bundle=y`).
  Release `sha256sums` is generated from all release files except itself and
  verified with `sha256sum -c`. The `publish` job force-pushes a fresh root
  commit containing the newest 10 run repositories, so deleted package blobs
  do not accumulate in branch history; an image's per-run repo URL therefore
  remains available for the next 10 builds.
- raw.githubusercontent.com is used as a static feed host (no GitHub Pages
  enablement needed; apk does support redirects, but raw serves the files
  directly). If raw access is unsuitable, publish the same directory on Pages
  or another static host.
- `CONFIG_ALL_NONSHARED` was rejected: it builds all kmods/nonshared packages
  in one 6h job and historically needed `IGNORE_ERRORS=1`; the curated
  `=m` list is deterministic and validated against `.config`.

## References

- OpenWrt main commit: https://github.com/openwrt/openwrt/commit/fab6c816b9161dfa60d3ce56cfc4bcf8bfa8e002
- ipq50xx target PR: https://github.com/openwrt/openwrt/pull/17182
- 256 MB Wi-Fi disabled on MR80X: https://github.com/openwrt/openwrt/pull/24919
- QPIC NAND ECC defaults: https://github.com/openwrt/openwrt/pull/24763
- ath11k smallbuffers PR: https://github.com/openwrt/openwrt/pull/21495
- PHY-to-PHY conduit fix PR: https://github.com/openwrt/openwrt/pull/26511
  (issue https://github.com/openwrt/openwrt/issues/26157)
- Linux v6.18 ath11k: https://github.com/torvalds/linux/tree/v6.18/drivers/net/wireless/ath/ath11k
- hzyitc fork: https://github.com/hzyitc/openwrt-redmi-ax3000
- lutvzn RA81 port: https://github.com/lutvzn/RA81OpenWRT
- IcySakura RA81 recipe: https://github.com/IcySakura/redmi-ax3000-openwrt-nss
- kuncy7 NSS tree: https://github.com/kuncy7/openwrt-nss-edma
- 7noemo board support: https://github.com/7noemo/ra81-support
- RainWrt validation: https://github.com/Rainflowers686/RainWrt-AX3000
- AX3000T 6.18 smallbuffers forum report:
  https://forum.openwrt.org/t/xiaomi-ax3000t-rd03v2-ipq5018-working-openwrt-installs-to-nand/252985
- MR80X v2 smallbuffers forum thread:
  https://forum.openwrt.org/t/mercusys-mr80x-v2-working-openwrt-with-patched-ath11k/252380

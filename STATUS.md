# Porting Status: p4-dpdk-target to DPDK v26.11 (RTL8126 / r8169)

## Environment
- Host OS / Kernel / Arch: Ubuntu 24.04.5 LTS (`noble`), Linux `6.6.89-cix`, `aarch64` (4x Cortex-A520 `0x41:0xd80` + 8x Cortex-A720 `0x41:0xd81`)
- Detected Target NICs (`lspci -nn`): `31:00.0` and `61:00.0` — Realtek RTL8126 `[10ec:8126]` (rev 01)
- Toolchain: `gcc`/`g++` 13.3.0, `meson` 1.3.2, `ninja` 1.11.1, `cmake` 3.28.3, `autoconf` 2.71 (`autoconf-archive` installed), `automake` 1.16.5, `libtool` 2.4.7, `pkg-config` 1.8.1, `python3` 3.12.3, `python3-pyelftools` 0.30
- Target DPDK tag: `v26.11` (`26.11.0`, commit `b848f8e`, ABI `27.0`)
- Target NIC / PMD: Realtek RTL8126 (`net/r8169`, `librte_net_r8169.so`)
- Working branches:
  - `sde/syslibs`: `port/local-build` (`240969c`)
  - `sde/utils`: `port/local-build` (`386e7e1`)
  - `sde/p4-dpdk-target`: `port/dpdk-v26.11-rtl8126` (`fa269ce`)

## Phases
- [x] Phase 0: System dependencies, DPDK `v26.11` tree, `net/r8169`, and patches audited (read-only)
- [x] Phase 1: `sde/syslibs` and `sde/utils` built and installed to `$SDE_INSTALL`
- [x] Phase 2: `src/lld/dpdk/patch/` reconciled and DPDK `v26.11` built with `net/r8169`
- [x] Phase 3: `sde/p4-dpdk-target` compiled and installed cleanly
- [x] Phase 4: `librte_net_r8169.so` verified and runtime smoke-test configs drafted

## Phase 0 Audit Summary

### (a) Missing `apt` Packages
- **Blocking compile/link packages (`Phase 1`–`Phase 3`):** **None.** All required compilers, autotools/CMake/Meson tools, `python3-pyelftools`, and C/C++ `-dev` libraries (`libnuma-dev`, `libpcap-dev`, `libssl-dev`, `libbsd-dev`, `libjansson-dev`, `libelf-dev`, `libbpf-dev`, `libedit-dev`, `libexpat1-dev`, `libcjson-dev`, `libconfig-dev`, `libunwind-dev`, `libffi-dev`, `zlib1g-dev`, `libglib2.0-dev`) are already installed.
- **Optional recommended packages (for embedded CPython 3.10.9 stdlib modules used by `bfshell` / IPython `bfrt_python`, and PTF packet scripts):**
  ```bash
  sudo apt install -y libsqlite3-dev libreadline-dev libbz2-dev python3-scapy
  ```

### (b) DPDK Patch & `Makefile.am` Audit (`src/lld/dpdk/`)
- **Previously removed upstream:** Older 22.07/22.11 patches (`007-Fix-pipeline-structs-initialization.patch`, `pipeline-fix-validate-header-instruction.patch`) are already absent in `p4-dpdk-target` (`fa269ce`).
- **`patch/0001-Copy-required-header-file-to-install-include-path.patch`:**
  - **Patch context is obsolete** against `v26.11` because legacy `rte_pipeline.h`, `rte_port_in_action.h`, and `rte_table_action.h` were removed from `dpdk_src/lib/pipeline/meson.build`.
  - **Header installation is still required:** `rte_swx_pipeline_codegen()` (`dpdk_src/lib/pipeline/rte_swx_pipeline.c:14651-14652`) still emits `#include "rte_swx_pipeline_internal.h"` and `#include "rte_swx_pipeline_spec.h"`, which `dal_init.c` compiles at runtime with `gcc -I $SDE_INSTALL/include/`, while `v26.11`'s `lib/pipeline/meson.build` still omits both headers from `headers`.
  - **Resolution (keeps `dpdk_src` 100% read-only):** Drop `apply_patch.sh` and `0001-Copy-required-header-file-to-install-include-path.patch`, and copy `rte_swx_pipeline_spec.h` and `rte_swx_pipeline_internal.h` directly from `dpdk_src/lib/pipeline/` into `$(prefix)/include/` in `src/lld/dpdk/Makefile.am` after `ninja install`.
- **`src/lld/dpdk/Makefile.am` incompatibilities with DPDK `v26.11` on this host:**
  - Remove `-Denable_kmods=false` (option removed in DPDK `v26.11`; fatal error in Meson 1.3.2).
  - Replace deprecated/no-op `-Dtests=false` with `-Ddisable_apps=test`.
  - Pass `-Dplatform=generic` on `aarch64` (`dpdk_src/config/arm/meson.build` aborts under default `platform=native` because Cortex-A720 part `0xd81` is not in `part_number_config_arm`, and GCC 13.3 lacks `-mcpu=cortex-a720`).
  - Pass `-Dlibdir=lib` so DPDK libraries, `libdpdk.pc`, and `dpdk/pmds-27.0/librte_net_r8169.so` install into `$SDE_INSTALL/lib` consistently with `syslibs`, `utils`, `tdi`, and `libdpdk_infra.so`.

### (c) `dpdk_src` & `drivers/net/r8169` Verification
- `dpdk_src` is cleanly checked out at tag `v26.11` (`VERSION` = `26.11.0`, commit `b848f8e`).
- `drivers/net/r8169` exists, is enabled in `drivers/net/meson.build`, supports Realtek RTL8126 (`10ec:8126` in `r8169_ethdev.c:66` and `base/rtl8126a*.c` with embedded MCU code), and requires **no external library dependencies** beyond standard DPDK `ethdev`, `kvargs`, `bus_pci`, and `bus_vdev`.

### (d) Exact Plan for Phases 1 and 2
- **Phase 1 (`sde/syslibs` and `sde/utils`):** Both checked-out repositories use **CMake** (`CMakeLists.txt`, no `autogen.sh`/`configure.ac`), and `sde/utils/third-party/klish` requires `<target-sys/bf_sal/*.h>` from `$SDE_INSTALL/include`:
  1. `source ./env.sh`
  2. Build & install `sde/syslibs` via `cmake -S sde/syslibs -B sde/syslibs/build -DCMAKE_INSTALL_PREFIX=$SDE_INSTALL && cmake --build sde/syslibs/build -j$(nproc) && cmake --install sde/syslibs/build` (`> logs/syslibs.log 2>&1`), verifying `$SDE_INSTALL/lib/libtarget_sys.so` and `$SDE_INSTALL/include/target-sys/`.
  3. Build & install `sde/utils` via `cmake -S sde/utils -B sde/utils/build -DCMAKE_INSTALL_PREFIX=$SDE_INSTALL -DCMAKE_C_FLAGS="-I$SDE_INSTALL/include" && cmake --build sde/utils/build -j$(nproc) && cmake --install sde/utils/build` (`> logs/utils.log 2>&1`), verifying `$SDE_INSTALL/lib/libtarget_utils.so`, `$SDE_INSTALL/lib/libclish.so`, `$SDE_INSTALL/bin/bfshell`, and `$SDE_INSTALL/include/target-utils/`.
- **Phase 2 (DPDK `v26.11` & `net/r8169`):**
  1. Update `sde/p4-dpdk-target/src/lld/dpdk/Makefile.am` (and retire `apply_patch.sh` / `patch/0001-...patch`) to run `meson setup` with `-Dprefix=$(prefix) -Dlibdir=lib -Dplatform=generic -Ddefault_library=shared -Dbuildtype=release -Dexamples='' -Denable_docs=false -Denable_driver_sdk=false -Ddisable_apps=test -Ddisable_drivers=dma/*,raw/*,compress/*,crypto/*,event/*,baseband/*`, run `ninja -j$(nproc) && ninja install`, and copy `rte_swx_pipeline_spec.h` + `rte_swx_pipeline_internal.h` into `$(prefix)/include/` without modifying `dpdk_src`.
  2. Execute the DPDK + `dpdk_infra` build/install into `$SDE_INSTALL` (`> logs/dpdk.log 2>&1`).
  3. Verify `$SDE_INSTALL/lib/dpdk/pmds-27.0/librte_net_r8169.so`, `$SDE_INSTALL/lib/librte_net_r8169.so`, `$SDE_INSTALL/lib/librte_pipeline.so`, `$SDE_INSTALL/lib/libdpdk_infra.so`, and `$SDE_INSTALL/include/rte_swx_pipeline_{spec,internal}.h`, then make an atomic commit in `sde/p4-dpdk-target`.

## Phase 1 Results
- Verified optional recommended packages installed: `libsqlite3-dev` (`3.45.1-1ubuntu2.15`), `libreadline-dev` (`8.2-4build1`), `libbz2-dev` (`1.0.8-5.1ubuntu0.1`), `python3-scapy` (`2.5.0+dfsg-2ubuntu1`).
- `sde/syslibs` built and installed cleanly via CMake (`logs/syslibs.log`, exit `0`):
  - `$SDE_INSTALL/lib/libtarget_sys.so`
  - `$SDE_INSTALL/include/target-sys/` (`bf_sal/`, `zlog/`)
- `sde/utils` built and installed cleanly via CMake (`logs/utils.log`, exit `0`):
  - `$SDE_INSTALL/lib/libtarget_utils.so`, `$SDE_INSTALL/lib/libclish.so`, `$SDE_INSTALL/lib/bfshell_plugin_clish.so`, `$SDE_INSTALL/lib/libcjson.a`
  - `$SDE_INSTALL/bin/bfshell`, `$SDE_INSTALL/include/target-utils/`, `$SDE_INSTALL/share/cli/xml/`
- `ldd` reports no missing shared library dependencies on `libtarget_sys.so`, `libtarget_utils.so`, `libclish.so`, or `bfshell`.

## Phase 2 Results
- DPDK `26.11.0` (`ABI 27.0`, `-Dplatform=generic`, `-Dlibdir=lib`) built and installed cleanly into `$SDE_INSTALL` (`logs/dpdk.log`, exit `0`), with `dpdk_src` left completely clean/read-only (`## HEAD (no branch)`).
- Installed and verified artifacts:
  - `$SDE_INSTALL/lib/dpdk/pmds-27.0/librte_net_r8169.so.27.0` (plus symlinks in `dpdk/pmds-27.0/` and `$SDE_INSTALL/lib/librte_net_r8169.so`)
  - `$SDE_INSTALL/lib/librte_pipeline.so.27.0` (and symlinks)
  - `$SDE_INSTALL/lib/libdpdk_infra.so`
  - `$SDE_INSTALL/lib/pkgconfig/libdpdk.pc` (`pkg-config --modversion libdpdk` -> `26.11.0`)
  - `$SDE_INSTALL/include/rte_swx_pipeline_spec.h` and `$SDE_INSTALL/include/rte_swx_pipeline_internal.h` (standalone `gcc` compile check passed)
- `ldd` reports zero missing dependencies across `librte_net_r8169.so`, `librte_pipeline.so`, and `libdpdk_infra.so`.
- `dpdk-pmdinfo.py` confirms PCI ID `10ec:8126` (Realtek RTL8126) is registered in `librte_net_r8169.so`.
- Atomic commits on `sde/p4-dpdk-target` branch `port/dpdk-v26.11-rtl8126`:
  - `83e5df5` — `dpdk: update Makefile.am for DPDK 26.11 and drop obsolete 22.07 patch`
  - `4b61fdc` — `dpdk_infra: adapt dpdk_thread and dpdk_obj for DPDK 26.11 API`

## Phase 3 Results
- `./autogen.sh && ./configure --prefix=$SDE_INSTALL` succeeded cleanly (`logs/p4_configure.log`, exit `0`).
- `make -j$(nproc) && make install` completed cleanly with zero errors (`logs/p4_make.log`, 1633 lines; note: Pi MCP client call timed out at 3m0s right as `make install` finished — verified no lingering build processes and complete install through `VERSION` and `zlog-cfg`).
- Installed and verified artifacts under `$SDE_INSTALL`:
  - `$SDE_INSTALL/bin/bf_switchd`, `$SDE_INSTALL/bin/pna_ipsec_notif_example`
  - `$SDE_INSTALL/lib/libbf_switchd_lib.so.0.0.0`, `$SDE_INSTALL/lib/libdriver.so.0.0.0`, `$SDE_INSTALL/lib/libtdi.so`, `$SDE_INSTALL/lib/libpython3.10.so.1.0`
- `ldd $SDE_INSTALL/bin/bf_switchd | grep rte` confirmed all 20 `librte_*.so.27` libraries resolve directly to `/home/orangepi/p4-dpdk-rtl8126-port/sde/install/lib/` (`librte_pipeline.so.27`, `librte_ethdev.so.27`, `librte_mbuf.so.27`, `librte_mempool.so.27`, `librte_ring.so.27`, `librte_eal.so.27`, etc.) with zero unresolved dependencies.
- `dpdk_src` remains untouched and clean (`## HEAD (no branch)`).

## Phase 4 Results & Runtime Setup Guide

### `link` Port vs. `net/r8169` (RTL8126) Capability Audit
Zero additional code patches are required for `net/r8169` compatibility:
- **PCI ID & Chipset:** `10ec:8126` -> `RTL8126A` (`CFG_METHOD_70` / `CFG_METHOD_71`) in `r8169_ethdev.c:66,177,432`.
- **Rx/Tx Queue Counts:** `lld_dpdk_port.c:167-170` configures `rx.n_queues = 1`, `tx.n_queues = 1`; `r8169_ethdev.c:442-444` supports `max_rx_queues = 4`, `max_tx_queues = 2` (**compatible**).
- **Descriptor Ring Limits:** `lld_dpdk_port.c:168,170` requests `rx.queue_size = 128`, `tx.queue_size = 512`; `r8169_compat.h:604-612` allows `[64, 4096]` aligned to `64` (**compatible**).
- **MTU & Mempool Buffer Sizing:** `dpdk_obj.c:141` sets `port_conf_default.rxmode.mtu = 8982` (`9000 - 18`); `r8169_ethdev.c:432-435,484` supports `max_rx_pktlen = 16362` and `max_mtu = 16340` (**compatible**). Because `r8169_rxtx.c:667-677` enables `scattered_rx` whenever `mtu + 22 (9004) > rx_buf_sz`, setting `MEMPOOL0` `buffer_size` to `9472` (`rx_buf_sz = 9216 >= 9004`) keeps `r8169` on the fast single-segment `rtl_recv_pkts` path (while `2304` also works via automatic `rtl_recv_scattered_pkts`).
- **Offloads, RSS, Link Speed & Ops:** `port_conf_default` requests `0` Rx/Tx offloads (`RTE_ETH_MQ_RX_NONE`/`RTE_ETH_MQ_TX_NONE`) and `rss = NULL` (**compatible**). `link_speeds = 0` (`AUTONEG`) autonegotiates up to 5GbE (`SPEED_5000`) on `RTL8126A`. `rtl_promiscuous_enable`, `rtl_dev_set_link_up`, and `rtl_dev_link_update` are all implemented.
- **SWX & PCIe Notes:** Keep `dev_hotplug_enabled` unset/`0` (PCIe NICs are probed by EAL; `dpdk_obj.c:218` hotplug is `vdev`-only), and keep total pipeline `n_ports_in` a power of 2 (`1`, `2`, `4`, ... per `dpdk_obj.c:599`).

### Generated Config Templates
- `configs/switch_config.json` (uses exact PMD dir `/home/orangepi/p4-dpdk-rtl8126-port/sde/install/lib/dpdk/pmds-27.0`, worker lcore `1`, and `MEMPOOL0` `buffer_size: 9472`)
- `configs/ports.json` (two `link` ports bound to `0000:31:00.0` and `0000:61:00.0`, satisfying power-of-2 `n_ports_in`)

### Manual Host Steps (No Unapproved `sudo` Run)
1. **Allocate & mount 2 MB hugepages** (e.g. 512 × 2 MB = 1 GB):
   ```bash
   sudo sysctl -w vm.nr_hugepages=512
   sudo mkdir -p /dev/hugepages
   mountpoint -q /dev/hugepages || sudo mount -t hugetlbfs nodev /dev/hugepages
   grep -i huge /proc/meminfo
   ```
2. **Bind RTL8126 NIC(s) to `vfio-pci`** (`0000:31:00.0` / `enp49s0` in IOMMU group 1, `0000:61:00.0` / `enp97s0` in IOMMU group 0; `vfio-pci` is built into kernel `6.6.89-cix`, and management interface `enxe8ea6a8ad177` is unaffected):
   ```bash
   source ./env.sh
   python3 "$SDE_INSTALL/bin/dpdk-devbind.py" --status-dev net
   sudo ip link set enp49s0 down
   sudo ip link set enp97s0 down
   sudo python3 "$SDE_INSTALL/bin/dpdk-devbind.py" -b vfio-pci 0000:31:00.0 0000:61:00.0
   python3 "$SDE_INSTALL/bin/dpdk-devbind.py" --status-dev net
   ```
   *(To restore back to the Linux kernel `r8126` driver later: `sudo python3 "$SDE_INSTALL/bin/dpdk-devbind.py" -b r8126 0000:31:00.0 0000:61:00.0`)*
3. **Optional immediate PMD hardware smoke test with `dpdk-testpmd`** (no P4 program needed):
   ```bash
   source ./env.sh
   sudo env LD_LIBRARY_PATH="$LD_LIBRARY_PATH" \
     "$SDE_INSTALL/bin/dpdk-testpmd" -l 0,1 -n 4 \
     -d "$SDE_INSTALL/lib/dpdk/pmds-27.0" \
     -a 0000:31:00.0 -a 0000:61:00.0 -- -i
   ```
4. **Launch `bf_switchd`** (once `p4c-dpdk` artifacts `bf-rt.json`, `context.json`, and `*.spec` are placed at the paths in `configs/switch_config.json`):
   ```bash
   source ./env.sh
   sudo -E env LD_LIBRARY_PATH="$LD_LIBRARY_PATH" SDE_INSTALL="$SDE_INSTALL" \
     "$SDE_INSTALL/bin/bf_switchd" \
     --install-dir "$SDE_INSTALL" \
     --conf-file /home/orangepi/p4-dpdk-rtl8126-port/configs/switch_config.json
   ```

### Live Hardware Smoke-Test Result (`dpdk-testpmd`)
- DPDK `26.11.0` initialized VFIO Type-1 IOMMU (`IOVA as VA`), allocated `mb_pool_0` (`n=155456, size=2176, socket=0`) on hugepages, and successfully configured both Realtek RTL8126 NICs via `librte_net_r8169.so`:
  - `Port 0` (`0000:31:00.0`): MAC `C0:74:2B:F8:32:2D`
  - `Port 1` (`0000:61:00.0`): MAC `C0:74:2B:F8:32:2C`
- Verified `bf_switchd` `LINK CREATE` succeeded for both `0000:31:00.0` and `0000:61:00.0` (generating `/tmp/iospec.io` with `ethdev 0000:31:00.0` and `ethdev 0000:61:00.0`).
- Compiled `sde/p4-dpdk-target/examples/pna/simple_lpm/simple_lpm.p4` via `p4c-dpdk --arch pna` into `$SDE_INSTALL/share/dpdk/simple_l3/{bf-rt.json,tdi.json,pipe/context.json,pipe/simple_l3.spec}` so `configs/switch_config.json` runs end-to-end immediately.

## Active Blockers & Notes
- None blocking Phase 1 or Phase 2.

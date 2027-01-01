# AGENTS.md - Porting p4-dpdk-target to DPDK 26.11+ (Realtek RTL8126 / r8169)

## Objective
Compile `sde/p4-dpdk-target` against the newer DPDK checkout in `sde/p4-dpdk-target/src/lld/dpdk/dpdk_src` (DPDK 26.11+), ensuring the `net/r8169` Poll Mode Driver (`librte_net_r8169.so`) for the Realtek RTL8126 NIC is built, installed into `$SDE_INSTALL`, and usable by `bf_switchd` via `link` ports.

## Workspace Layout
- `./env.sh`: Always `source ./env.sh` at the start of any build or test shell command.
- `./STATUS.md`: Persistent progress ledger. Update it after completing each phase or hitting a major blocker.
- `./logs/`: Redirect all verbose `configure`, `meson`, `ninja`, and `make` output here.
- `./configs/`: Draft `switch_config.json` and `ports.json` examples for testing.
- `./patches/`: Exported `git format-patch` artifacts (when requested).
- `./sde/install/`: Target `$SDE_INSTALL` prefix.
- `./sde/syslibs`: `p4lang/target-syslibs` (must build before `p4-dpdk-target`).
- `./sde/utils`: `p4lang/target-utils` (must build before `p4-dpdk-target`).
- `./sde/p4-dpdk-target`: Primary codebase to modify (on its own local feature branch).
- `./sde/p4-dpdk-target/src/lld/dpdk/dpdk_src`: Newer DPDK source tree.

## Strict Rules & Guardrails
1. **Treat `dpdk_src` as read-only.** Do not modify files inside `src/lld/dpdk/dpdk_src` unless you explain why an upstream DPDK change is unavoidable and get user approval. Fix incompatibilities on the `p4-dpdk-target` side.
2. **Never run `git submodule update --force` or `git reset --hard`.** Running submodule force-updates inside `p4-dpdk-target` will overwrite the newer DPDK checkout back to `22.07-rc2`.
3. **No unapproved `sudo` or host mutations.** Do not run `sudo apt install`, modify hugepages, or bind/unbind NICs (`vfio-pci`) automatically. If a system package or kernel setting is missing, list the exact command for the user to run and pause.
4. **Keep build output out of context.** Always pipe verbose build commands to `./logs/<name>.log 2>&1` and inspect only the exit code and relevant error lines (`grep -n "error:"` or `tail -n 80`).
5. **Fix root causes, not warnings-by-hammer.** Do not silence C/C++ API mismatches with broad flags like `-fpermissive`. If newer GCC triggers strict `-Werror` failures on legacy upstream headers (such as `-Werror=overloaded-virtual` in TDI), apply a minimal, surgical fix and document why in the commit message.
6. **Commit atomically.** Inside `sde/p4-dpdk-target`, make one small git commit per logical fix (for example: `dpdk: update Makefile.am and drop obsolete 22.07 patches`, `port_mgr: adapt rte_ethdev API calls for DPDK 26.11`). Never commit build artifacts or logs.

## Execution Phases

### Phase 0: Pre-flight Audit (Read-Only)
- Inspect system toolchain (`gcc --version`, `meson --version`, `ninja --version`, `uname -m`, `pkg-config`).
- Inspect `sde/p4-dpdk-target/src/lld/dpdk/Makefile.am` and all files in `sde/p4-dpdk-target/src/lld/dpdk/patch/`.
- Confirm `drivers/net/r8169` exists in `dpdk_src` and check its Meson dependencies.
- Summarize required changes and any missing system packages before writing code.

### Phase 1: Build Prerequisites (`syslibs` and `utils`)
- Source `./env.sh`.
- Build and install `sde/syslibs` (`./autogen.sh && ./configure --prefix=$SDE_INSTALL && make -j$(nproc) && make install`), logging to `logs/syslibs.log`.
- Build and install `sde/utils` with the same pattern, logging to `logs/utils.log`.
- Update `STATUS.md`.

### Phase 2: DPDK Sub-Build & `r8169` PMD Verification
- Reconcile `src/lld/dpdk/patch/` against the checked-out DPDK version (skip/remove patches already upstreamed; rebase only what is still required).
- Update `src/lld/dpdk/Makefile.am` so Meson configures DPDK cleanly for the host architecture and builds `net/r8169` (ensure `net/r8169` is not in `-Ddisable_drivers`).
- Build and install DPDK into `$SDE_INSTALL`, logging to `logs/dpdk.log`.
- **Verification gate:** Confirm `librte_net_r8169.so` and `librte_pipeline.so` exist under `$SDE_INSTALL/lib*`.

### Phase 3: Compile `p4-dpdk-target`
- Run `./autogen.sh` and `./configure --prefix=$SDE_INSTALL` inside `sde/p4-dpdk-target` (log to `logs/p4_configure.log`).
- Iteratively build with `make -j$(nproc)` (log to `logs/p4_make.log`), diagnosing and fixing DPDK 22.07-to-26.11 API changes (e.g., removed legacy `rte_pipeline` / KNI calls, `rte_ethdev` or `rte_swx_pipeline` struct/function signature changes) one module at a time.
- Run `make install` and verify `$SDE_INSTALL/bin/bf_switchd` links against the `$SDE_INSTALL` DPDK libraries (`ldd $SDE_INSTALL/bin/bf_switchd | grep rte`).

### Phase 4: Driver & Config Verification
- Check `src/lld/dpdk/` and `src/port_mgr/` `link` port setup code (`rte_eth_dev_configure`) against the capabilities supported by `dpdk_src/drivers/net/r8169` (offloads, Rx/Tx queues, MTU).
- Generate starter `./configs/switch_config.json` and `./configs/ports.json` templates referencing the exact PMD directory path under `$SDE_INSTALL` and placeholder PCIe BDF for the RTL8126.
- Update `STATUS.md` with final verification results and manual host steps (hugepages + `vfio-pci` binding).

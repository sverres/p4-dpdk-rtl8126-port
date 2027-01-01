# Porting Status: p4-dpdk-target to DPDK v26.11 (RTL8126 / r8169)

## Environment
- Target DPDK tag: `v26.11`
- Target NIC / PMD: Realtek RTL8126 (`net/r8169`, `librte_net_r8169.so`)
- Working branch in `sde/p4-dpdk-target`: `port/dpdk-v26.11-rtl8126`

## Phases
- [ ] Phase 0: System dependencies verified (no sudo changes without approval)
- [ ] Phase 1: `sde/syslibs` and `sde/utils` built and installed to `$SDE_INSTALL`
- [ ] Phase 2: `src/lld/dpdk/patch/` audited and DPDK `v26.11` built with `net/r8169`
- [ ] Phase 3: `sde/p4-dpdk-target` compiled and installed cleanly
- [ ] Phase 4: `librte_net_r8169.so` verified and runtime smoke-test configs drafted

## Active Blockers & Notes
- None recorded yet.

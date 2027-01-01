#!/usr/bin/env bash
set -euo pipefail

WORKSPACE_DIR="${1:-p4-dpdk-rtl8126-port}"
DPDK_TAG="${DPDK_TAG:-v26.11}"
PORT_BRANCH="port/dpdk-${DPDK_TAG}-rtl8126"

echo "Creating workspace: ${WORKSPACE_DIR} (DPDK tag: ${DPDK_TAG})"
mkdir -p "${WORKSPACE_DIR}"/{sde/install,configs,logs,patches,scripts}
cd "${WORKSPACE_DIR}"
WORKSPACE_ROOT="$(pwd)"

# 1. Initialize outer wrapper git repo (tracks AGENTS.md, configs, patches, STATUS.md)
if [ ! -d ".git" ]; then
  git init -b main
fi

cat <<'EOF' > .gitignore
sde/
logs/
*.log
*.o
*.so
EOF

# 2. Create architecture-aware SDE environment script
cat <<EOF > env.sh
#!/usr/bin/env bash
# Source this file before building or running bf_switchd: source ./env.sh
export SDE="${WORKSPACE_ROOT}/sde"
export SDE_INSTALL="\${SDE}/install"
ARCH_TRIPLET="\$(gcc -dumpmachine 2>/dev/null || echo "\$(uname -m)-linux-gnu")"
export LD_LIBRARY_PATH="\${SDE_INSTALL}/lib:\${SDE_INSTALL}/lib64:\${SDE_INSTALL}/lib/\${ARCH_TRIPLET}:/usr/local/lib:/usr/local/lib64:\${LD_LIBRARY_PATH:-}"
export PKG_CONFIG_PATH="\${SDE_INSTALL}/lib/pkgconfig:\${SDE_INSTALL}/lib/\${ARCH_TRIPLET}/pkgconfig:\${PKG_CONFIG_PATH:-}"
export PATH="\${SDE_INSTALL}/bin:\${PATH}"
EOF
chmod +x env.sh

# 3. Create checkpoint ledger for Pi session continuity and compaction
cat <<EOF > STATUS.md
# Porting Status: p4-dpdk-target to DPDK ${DPDK_TAG} (RTL8126 / r8169)

## Environment
- Target DPDK tag: \`${DPDK_TAG}\`
- Target NIC / PMD: Realtek RTL8126 (\`net/r8169\`, \`librte_net_r8169.so\`)
- Working branch in \`sde/p4-dpdk-target\`: \`${PORT_BRANCH}\`

## Phases
- [ ] Phase 0: System dependencies verified (no sudo changes without approval)
- [ ] Phase 1: \`sde/syslibs\` and \`sde/utils\` built and installed to \`\$SDE_INSTALL\`
- [ ] Phase 2: \`src/lld/dpdk/patch/\` audited and DPDK \`${DPDK_TAG}\` built with \`net/r8169\`
- [ ] Phase 3: \`sde/p4-dpdk-target\` compiled and installed cleanly
- [ ] Phase 4: \`librte_net_r8169.so\` verified and runtime smoke-test configs drafted

## Active Blockers & Notes
- None recorded yet.
EOF

# 4. Clone P4 SDE sibling repositories
cd "${WORKSPACE_ROOT}/sde"

if [ ! -d "syslibs/.git" ]; then
  git clone --recursive https://github.com/p4lang/target-syslibs.git syslibs
  git -C syslibs checkout -b "port/local-build"
fi

if [ ! -d "utils/.git" ]; then
  git clone --recursive https://github.com/p4lang/target-utils.git utils
  git -C utils checkout -b "port/local-build"
fi

if [ ! -d "p4-dpdk-target/.git" ]; then
  git clone https://github.com/p4lang/p4-dpdk-target.git p4-dpdk-target
  git -C p4-dpdk-target checkout -b "${PORT_BRANCH}"
fi

# 5. Initialize non-DPDK submodules normally, then shallow-clone newer DPDK tag
cd "${WORKSPACE_ROOT}/sde/p4-dpdk-target"
git submodule update --init --recursive \
  third-party/tdi \
  third-party/ptf_grpc/ptf \
  third-party/gmock-global

if [ ! -d "src/lld/dpdk/dpdk_src/.git" ]; then
  rm -rf src/lld/dpdk/dpdk_src
  git clone --depth 1 --branch "${DPDK_TAG}" https://github.com/DPDK/dpdk.git src/lld/dpdk/dpdk_src
fi

# 6. Initial commit in wrapper repo
cd "${WORKSPACE_ROOT}"
if ! git rev-parse --verify HEAD >/dev/null 2>&1; then
  git add .gitignore env.sh STATUS.md
  git commit -m "chore: initialize p4-dpdk-target DPDK ${DPDK_TAG} workspace"
fi

echo ""
echo "Workspace ready at: ${WORKSPACE_ROOT}"
echo "Next: place AGENTS.md in ${WORKSPACE_ROOT}, commit it, and start 'pi'."

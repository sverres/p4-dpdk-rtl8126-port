#!/usr/bin/env bash
set -euo pipefail

# Resolve workspace root relative to this script
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

TARGET_REPO="${WORKSPACE_ROOT}/sde/p4-dpdk-target"
PATCH_DIR="${WORKSPACE_ROOT}/patches/p4-dpdk-target"
BASE_BRANCH="${1:-main}"

if [ ! -d "${TARGET_REPO}/.git" ]; then
  echo "Error: ${TARGET_REPO} is not a git repository." >&2
  exit 1
fi

# Warn if there are uncommitted changes in p4-dpdk-target
if [ -n "$(git -C "${TARGET_REPO}" status --porcelain)" ]; then
  echo "Warning: sde/p4-dpdk-target has uncommitted changes (only committed changes will be exported):"
  git -C "${TARGET_REPO}" status -s
  echo ""
fi

COMMIT_COUNT="$(git -C "${TARGET_REPO}" rev-list --count "${BASE_BRANCH}..HEAD")"
if [ "${COMMIT_COUNT}" -eq 0 ]; then
  echo "No commits found in ${BASE_BRANCH}..HEAD inside sde/p4-dpdk-target."
  exit 0
fi

# Clear stale patches and export fresh ones
mkdir -p "${PATCH_DIR}"
rm -f "${PATCH_DIR}"/*.patch

echo "Exporting ${COMMIT_COUNT} commit(s) from ${BASE_BRANCH}..HEAD..."
git -C "${TARGET_REPO}" format-patch "${BASE_BRANCH}..HEAD" -o "${PATCH_DIR}"

echo ""
echo "=== Outer Repo Status ==="
git -C "${WORKSPACE_ROOT}" status -s -- patches/ STATUS.md configs/

echo ""
echo "=== Patch Diff Summary ==="
git -C "${WORKSPACE_ROOT}" diff --stat -- patches/

echo ""
echo "Review the changes above, then commit with:"
echo "  git add patches/ STATUS.md configs/ && git commit -m \"chore: export DPDK port patches\""
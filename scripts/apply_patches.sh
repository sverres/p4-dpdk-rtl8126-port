#!/usr/bin/env bash
set -euo pipefail

# Resolve workspace root relative to this script
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

TARGET_REPO="${WORKSPACE_ROOT}/sde/p4-dpdk-target"
PATCH_DIR="${WORKSPACE_ROOT}/patches/p4-dpdk-target"

if [ ! -d "${TARGET_REPO}/.git" ]; then
  echo "Error: ${TARGET_REPO} is not a git repository." >&2
  exit 1
fi

# Abort if a previous git am session is still open
if [ -d "${TARGET_REPO}/.git/rebase-apply" ]; then
  echo "Error: A git am session is already in progress in sde/p4-dpdk-target." >&2
  echo "Resolve it first with:" >&2
  echo "  git -C sde/p4-dpdk-target am --continue" >&2
  echo "or cancel it with:" >&2
  echo "  git -C sde/p4-dpdk-target am --abort" >&2
  exit 1
fi

# Require a clean working tree before applying patches
if [ -n "$(git -C "${TARGET_REPO}" status --porcelain)" ]; then
  echo "Error: sde/p4-dpdk-target has uncommitted changes. Commit, stash, or clean them first:" >&2
  git -C "${TARGET_REPO}" status -s >&2
  exit 1
fi

shopt -s nullglob
PATCHES=("${PATCH_DIR}"/*.patch)
shopt -u nullglob

if [ "${#PATCHES[@]}" -eq 0 ]; then
  echo "No .patch files found in ${PATCH_DIR}."
  exit 0
fi

CURRENT_BRANCH="$(git -C "${TARGET_REPO}" branch --show-current)"
echo "Applying ${#PATCHES[@]} patch(es) onto sde/p4-dpdk-target (branch: ${CURRENT_BRANCH:-DETACHED})..."

if ! git -C "${TARGET_REPO}" am --3way "${PATCHES[@]}"; then
  echo "" >&2
  echo "Patch application paused due to a conflict." >&2
  echo "To cancel and restore the clean branch:" >&2
  echo "  git -C sde/p4-dpdk-target am --abort" >&2
  echo "Or fix the conflicting files, stage them, and run:" >&2
  echo "  git -C sde/p4-dpdk-target am --continue" >&2
  exit 1
fi

echo ""
echo "=== Applied Commits ==="
git -C "${TARGET_REPO}" log -n "${#PATCHES[@]}" --oneline
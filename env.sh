#!/usr/bin/env bash
# Source this file before building or running bf_switchd: source ./env.sh
export SDE="/home/orangepi/p4-dpdk-rtl8126-port/sde"
export SDE_INSTALL="${SDE}/install"
ARCH_TRIPLET="$(gcc -dumpmachine 2>/dev/null || echo "$(uname -m)-linux-gnu")"
export LD_LIBRARY_PATH="${SDE_INSTALL}/lib:${SDE_INSTALL}/lib64:${SDE_INSTALL}/lib/${ARCH_TRIPLET}:/usr/local/lib:/usr/local/lib64:${LD_LIBRARY_PATH:-}"
export PKG_CONFIG_PATH="${SDE_INSTALL}/lib/pkgconfig:${SDE_INSTALL}/lib/${ARCH_TRIPLET}/pkgconfig:${PKG_CONFIG_PATH:-}"
export PATH="${SDE_INSTALL}/bin:${PATH}"

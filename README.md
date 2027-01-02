# Porting p4-dpdk-target to DPDK 26.11+ (Realtek RTL8126 / r8169)

Port to include Realtek drivers for RTL8126 NIC.

Made in order to use poll mode drivers on Orange Pi 6 Plus with P4 software switch (SWX).


## Bash scripts

```code
bootstrap_workspace.sh	- clone DPDK and p4-dpdk-target repos and more
export_patches.sh	- used to create the patches 
apply_patches.sh	- apply patches on cloned repos
```



# Gaokun3 EL2 / KVM Boot Assets Provenance

This directory holds the vendor-signed Windows ARM64 bootloader component required by `slbounce` to transition Qualcomm SC8280XP (Huawei MateBook E Go 2023 / `gaokun3`) from EL1 (QHEE) into EL2 for KVM virtualization, while open-source UEFI drivers are fetched directly from their pinned upstream releases during `build-payload.sh`.

## Components

1. **`slbounceaa64.efi`** (fetched from upstream release at build time)
   - Upstream: https://github.com/TravMurav/slbounce (Release `v5`, asset `slbounce.efi`, installed as `slbounceaa64.efi`)
   - SHA256: `96c89a06a139b9e39cef9f52896a1a2c8cd5437d0feeefb2a5c7ea5b35614e17`
   - License: GPL-2.0-only (see upstream repository)

2. **`qebspilaa64.efi`** (fetched from upstream release at build time)
   - Upstream: https://github.com/stephan-gh/qebspil (Release `v1`, asset `qebspilaa64.efi`)
   - SHA256: `9bd7ca48d03c38a8acb6e35b6449af60959e45ef570863adc7b930c5680b0968`
   - License: GPL-2.0-only (see upstream repository)

3. **`tcblaunch.exe`** (vendored in this directory, verified against `SHA256SUMS`)
   - SHA256: `20679a1586d0211d1ff98730194bd53bbd10b7c844f3b6b3c6b404011b033b28`
   - Origin: Microsoft-signed Windows 11 ARM64 `tcblaunch.exe` (Qualcomm Secure Launch payload consumed by `slbounce` to invoke `SL_CMD_AUTH` / `SL_CMD_LAUNCH`).
   - Redistribution caveat: Proprietary Microsoft-signed binary provided solely for hardware enablement on Qualcomm Windows-on-ARM devices.

4. **Hexagon DSP firmware (`qcadsp8280.mbn`, `qccdsp8280.mbn`, `qcslpi8280.mbn`)**
   - Not duplicated in `gaokun3-el2`; copied at runtime from the installed `firmware-gaokun3` / `gaokun3-firmware` / `linux-firmware-gaokun3` package (`/usr/lib/firmware/qcom/sc8280xp/HUAWEI/gaokun3/`) into `/boot/efi/firmware/qcom/sc8280xp/HUAWEI/gaokun3/` and tracked in `/var/lib/gaokun3/el2/ledger.json`.

## Known EL2 Platform Boundary

In EL2 mode without QHEE, the ADSP, CDSP, and SLPI subsystems are pre-started by `qebspil` during UEFI `ExitBootServices` and attached read-only by Linux (`qcom,broken-reset`). If a DSP encounters a fatal crash while running in EL2, it cannot be hot-restarted via PAS and requires a full system reboot.

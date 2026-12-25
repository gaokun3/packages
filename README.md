# gaokun3/packages

**English** · [简体中文](README.zh-CN.md)

Native ARM64 kernel, firmware, board support and userspace packages for Huawei MateBook E Go (Gaokun3 / SC8280XP) across Ubuntu 26.04, Debian 14 (`forky`), Fedora 45 and rolling Arch Linux ARM. [gaokun3/linux](https://github.com/gaokun3/linux) supplies the kernel source. [gaokun3/firmware](https://github.com/gaokun3/firmware) supplies firmware snapshots. [gaokun3/build](https://github.com/gaokun3/build) installs packages through the [signed repository](https://github.com/gaokun3/repo#readme).

## Installing the hardware stack

On current images the package source is already configured. Install `linux-gaokun3` (`kernel-gaokun3` on Fedora) and `gaokun3-userspace` with the native package manager. Use a full upgrade on Arch. The kernel brings in firmware and board support. The userspace metapackage brings in the matching libraries, drivers and sensor configuration. The desktop lists include `fprintd` separately.

[userspace.json](userspace.json) defines common and distribution-specific dependencies. Debian and Arch obtain `iio-sensor-proxy` from their own distributions. When dependencies change, bump the metapackage version. The [repository inputs](https://github.com/gaokun3/repo/blob/main/releases.env) select a reviewed recipe commit and checksum, four release archives and three sensor packages. Repository assembly verifies the package set and generates the native metapackages. New images and installed systems use the same signed channel.

## Platform packages

- Kernel: native image, modules and optional external-module headers, built once for ARM64 and packaged as DEB (Ubuntu/Debian), RPM (Fedora) and Arch packages.
- Firmware: device firmware and DSP companion; independent of kernel updates.
- Support: hardware configuration and the shared UKI installation/update hook.
- Optional EL2/KVM boot (`gaokun3-el2`, published with `support-v…`): adds a side-by-side `[EL2/KVM]` UKI entry (`*-el2.efi`) and ledger-tracked UEFI boot assets (`slbounce`, `qebspil`, `tcblaunch.exe`) without modifying default EL1 images.
- Optional Visor graphical boot manager (`gaokun3-visor`, published with `support-v…`): installs touch-enabled Visor BootManager into `/boot/efi/EFI/visor` and activates it at `\EFI\BOOT\BOOTAA64.EFI` while preserving `systemd-boot`, syncing EL2 UEFI drivers with `gaokun3-el2`, and atomically restoring `systemd-boot` on removal.
- Optional Plymouth splash theme (`gaokun3-plymouth-theme`, published with `support-v…`): installs the Gaokun3 boot and shutdown animation assets without changing local Plymouth or kernel command-line settings.

See [platform/README.md](platform/README.md) for build commands, installation and upgrades. [Releases](https://github.com/gaokun3/packages/releases) provide independently versioned `kernel-v…`, `firmware-v…`, `support-v…`, `sensors-config-v…` and userspace packages. Headers are not needed for ordinary desktop use.

## Userspace packages

- **Sensors (SLPI / SSC)**:
  - `qrtr` (Arch ARM): Qualcomm IPC Router library and tools (`v1.2`).
  - `pd-mapper` (Fedora 45, Arch ARM): Qualcomm Protection Domain mapper (`v1.2`).
  - `hexagonrpc` / `hexagonrpcd` (all 4 distros): `v0.5.0` patched to strip trailing `\r` from Windows-built SLPI FastRPC paths, with unified `hexagonrpcd.service`, `sysusers.d`, and udev rules.
  - `libssc` / `libssc2` (all 4 distros): `v0.4.4` patched to select the continuous `ambient_light` (TCS3701) SUID instead of the crashing DRI SUID and to wait for SLPI sensor registration after `registry` appears.
  - `iio-sensor-proxy` (Ubuntu 26.04, Fedora 45): `3.9` built with `-Dssc-support=enabled` against patched `libssc` (Debian 14 and Arch ARM official `iio-sensor-proxy 3.9` already link `libssc`).
- **Fingerprint**:
  - `libfprint` / `libfprint-2-2` (all 4 distros): Built from `gaokun3/libfprint-gaokun` (`v1.94.10-gaokun3`) with the `gaokun3_fpcmd` Goodix GDIX5125 and FocalTech FTE7001 driver.
- **Camera**:
  - `libcamera-gaokun` (all 4 distros): Built from `gaokun3/libcamera-gaokun` (`v0.8.0-gaokun3`) with the `qcom-ife` hardware ISP pipeline, `simple`, and `uvcvideo`, installed into `/opt/libcamera-gaokun` (`--sysconfdir=/etc`, with `/etc/ld.so.conf.d/libcamera-gaokun.conf` and `/etc/profile.d/libcamera-gaokun.sh`) so it has zero file overlap with distro `libcamera 0.7`.
  - `libspa-0.2-libcamera` / `pipewire-plugin-libcamera` / `pipewire-libcamera` (all 4 distros): PipeWire SPA libcamera plugin built from PipeWire `1.6.12` linked against `libcamera-gaokun 0.8.0`.
- **Video Acceleration (VA-API)**:
  - `qcom-va-driver` (all 4 distros): Built from `radxa-pkg/qcom-va-driver` (`v1.2.0`, `-Dcdsp_vpp=disabled -Dgpu_copy=enabled -Dvulkan_vpp=enabled`) providing `qcom_drv_video.so` + `msm_drv_video.so` alias and GStreamer VA environment configuration for Qualcomm Iris V4L2 M2M hardware decode/encode.

## Usage

```bash
./build.sh ubuntu
./build.sh debian
./build.sh fedora
sudo ./build.sh arch
```

Outputs are written to `out/<distro>/` along with `SHA256SUMS`. GitHub Actions (`.github/workflows/build-packages.yml`) builds all four targets on `ubuntu-26.04-arm` and optionally publishes per-distro tarballs (`gaokun3-packages-<distro>-arm64.tar.gz`) + `SHA256SUMS` to a GitHub Release.

Arch uses the upstream rolling bootstrap over HTTPS; normal distribution package signature checks are retained. Userspace recipe changes on main trigger artifact-only builds; platform builds remain manual. Package publication is explicit and never replaces an existing release. A successful build does not prove physical hardware functionality.

## Gaokun3 sensor configuration

The separate **gaokun3-sensors-config** package owns the Gaokun3 SSC data,
FastRPC service drop-in and udev rule. The signed source distributes the DEB, RPM and Arch
packages from a versioned **sensors-config-v…** release. It depends on the
sensor userspace packages; it does not install board firmware or enable
services. See [the board profile](files/gaokun3-sensors/README.md) for
the firmware path and the precedence of local overrides.

For a config-only build, run ./scripts/build-sensors-config.sh deb|rpm|arch OUT_DIR
in the matching packaging environment. The config release is separate from the
userspace bundle: bump files/gaokun3-sensors/VERSION for a new release. Merging that version bump into main triggers publication. A manual run of the sensor workflow on main also attempts publication. Existing release assets are never overwritten.

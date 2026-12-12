# gaokun3/packages

Native ARM64 userspace packages for Huawei MateBook E Go (Gaokun3 / SC8280XP) across Ubuntu 26.04, Debian 14 (`forky`), Fedora 45, and Arch Linux ARM.

## Included Packages

- **Sensors (SLPI / SSC)**:
  - `qrtr` (Arch ARM): Qualcomm IPC Router library and tools (`v1.2`).
  - `pd-mapper` (Fedora 45, Arch ARM): Qualcomm Protection Domain mapper (`v1.2`).
  - `hexagonrpc` / `hexagonrpcd` (all 4 distros): `v0.5.0` patched to strip trailing `\r` from Windows-built SLPI FastRPC paths, with unified `hexagonrpcd.service`, `sysusers.d`, and udev rules.
  - `libssc` / `libssc2` (all 4 distros): `v0.4.4` patched to select the continuous `ambient_light` (TCS3701) SUID instead of the crashing DRI SUID and to wait for SLPI sensor registration after `registry` appears.
  - `iio-sensor-proxy` (Ubuntu 26.04, Fedora 45): `3.9` built with `-Dssc-support=enabled` against patched `libssc` (Debian 14 and Arch ARM official `iio-sensor-proxy 3.9` already link `libssc`).
- **Fingerprint**:
  - `libfprint` / `libfprint-2-2` (all 4 distros): Built from `gaokun3/libfprint-gaokun` (`v1.94.10-gaokun3`) with the `gaokun3_fpcmd` Goodix GDIX5125 driver.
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

## Kernel, firmware and hardware support

See [platform/README.md](platform/README.md) for the independent native platform packages. Build them with `./build.sh platform-payload` and `./build.sh platform-package`. The image builder consumes the resulting runtime packages; headers are optional.

## Gaokun3 sensor configuration

The separate **gaokun3-sensors-config** package owns the Gaokun3 SSC data,
FastRPC service drop-in and udev rule. Use the matching DEB, RPM or Arch
package from a versioned **sensors-config-v…** release. It depends on the
sensor userspace packages; it does not install board firmware or enable
services. See [the board profile](files/gaokun3-sensors/README.md) for
the firmware path and the precedence of local overrides.

For a config-only build, run ./scripts/build-sensors-config.sh deb|rpm|arch OUT_DIR
in the matching packaging environment. The config release is separate from the
userspace bundle: bump files/gaokun3-sensors/VERSION for a new release. A release's
assets are never overwritten.

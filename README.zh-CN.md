# gaokun3/packages

[English](README.md) · **简体中文**

为华为 MateBook E Go（Gaokun3 / SC8280XP）构建 ARM64 原生内核、固件、板级支持和用户态软件包。支持 Ubuntu 26.04、Debian 14（`forky`）、Fedora 45 和滚动更新的 Arch Linux ARM。[linux](https://github.com/gaokun3/linux) 提供内核源码，[firmware](https://github.com/gaokun3/firmware/blob/main/README.zh-CN.md) 提供固件快照，[build](https://github.com/gaokun3/build/blob/main/README.zh-CN.md) 从[签名软件源](https://github.com/gaokun3/repo/blob/main/README.zh-CN.md)安装软件包。

## 安装硬件支持

新镜像已配置软件源。用原生包管理器安装 `linux-gaokun3`（Fedora 用 `kernel-gaokun3`）和 `gaokun3-userspace`，Arch 同时完整升级系统。内核跟踪包带入固件与板级支持，用户态元包带入匹配的库、驱动与传感器配置。桌面镜像另行安装 `fprintd`。

[userspace.json](userspace.json) 定义公共依赖及各发行版专用依赖。Debian 和 Arch 从发行版安装 `iio-sensor-proxy`。修改依赖时提升元包版本。[软件源配置](https://github.com/gaokun3/repo/blob/main/releases.env) 固定已审核的配方提交与哈希、四份发布归档和三份传感器包。构建软件源时核对包集合，生成对应格式的元包。新镜像和已有系统共用同一签名源。

## 平台包

- **内核**在 ARM64 上构建一次，生成内核镜像、模块、DTB 和可选的外部模块头文件，再打包为 Ubuntu / Debian 共用的 DEB、Fedora RPM 和 Arch 包。
- **固件**包含设备固件和 DSP 配套数据，可独立于内核更新。
- **板级支持**包含硬件配置和安装、更新统一内核镜像（UKI）所用的公共钩子。
- **可选 EL2/KVM 引导**（`gaokun3-el2`）随 `support-v…` 一同发布，按需安装后新增并存的 `[EL2/KVM]` UKI 启动项（`*-el2.efi`）及带账本追踪的 UEFI 引导资产（`slbounce`、`qebspil`、`tcblaunch.exe`），不影响默认 EL1 镜像。
- **可选 Visor 图形引导器**（`gaokun3-visor`）随 `support-v…` 一同发布，按需安装后将适配触摸屏与华为 Logo 过渡的 Visor BootManager 部署到 `/boot/efi/EFI/visor` 并激活 `\EFI\BOOT\BOOTAA64.EFI`，完整保留 `systemd-boot`，与 `gaokun3-el2` 自动双向同步 EL2 驱动，卸载时按账本原子切回 `systemd-boot`。
- **可选 Plymouth 开关机动画**（`gaokun3-plymouth-theme`）随 `support-v…` 一同发布，仅安装横竖屏开关机动画主题文件与来源说明，不改动本机 Plymouth 或启动参数配置。

构建、安装和升级步骤见[平台包指南](platform/README.zh-CN.md)。[Releases](https://github.com/gaokun3/packages/releases) 分别发布 `kernel-v…`、`firmware-v…`、`support-v…`、`sensors-config-v…` 和用户态包。普通桌面使用无需安装内核头文件。

## 用户态包

### 传感器（SLPI / SSC）

- `qrtr`（Arch ARM）提供 Qualcomm IPC Router 库及工具，版本 v1.2。
- `pd-mapper`（Fedora 45、Arch ARM）提供 Qualcomm Protection Domain 映射服务，版本 v1.2。
- `hexagonrpc` / `hexagonrpcd`（四个发行版）基于 v0.5.0，清理 Windows 构建的 SLPI FastRPC 路径末尾的 `\r`，统一 `hexagonrpcd.service`、`sysusers.d` 和 udev 规则。
- `libssc` / `libssc2`（四个发行版）基于 v0.4.4，为 TCS3701 选择连续上报的 `ambient_light` SUID，避开会导致崩溃的 DRI SUID。出现 `registry` 后继续等待 SLPI 注册传感器。
- `iio-sensor-proxy`（Ubuntu 26.04、Fedora 45）使用 3.9 版，开启 `-Dssc-support=enabled` 并链接修补后的 `libssc`。Debian 14 和 Arch ARM 的官方 3.9 包已链接该库。

### 指纹、相机与视频加速

四个发行版均包含以下组件。

- `libfprint` / `libfprint-2-2` 来自 [libfprint-gaokun](https://github.com/gaokun3/libfprint-gaokun)，包含适配 Goodix GDIX5125 与 FocalTech FTE7001 的 `gaokun3_fpcmd` 驱动。构建提交见 [packages.env](packages.env) 及各发行版配方。
- `libcamera-gaokun` 来自 [libcamera-gaokun](https://github.com/gaokun3/libcamera-gaokun) 的 `v0.8.0-gaokun3` 分支，提供 `qcom-ife` 硬件 ISP 管线、`simple` 和 `uvcvideo`。安装到 `/opt/libcamera-gaokun`，设置 `--sysconfdir=/etc`、`/etc/ld.so.conf.d/libcamera-gaokun.conf` 和 `/etc/profile.d/libcamera-gaokun.sh`，与发行版的 libcamera 0.7 共存。
- `libspa-0.2-libcamera` / `pipewire-plugin-libcamera` / `pipewire-libcamera` 使用 PipeWire 1.6.12 构建 SPA 插件，链接 libcamera-gaokun 0.8.0。
- `qcom-va-driver` 基于 radxa-pkg/qcom-va-driver v1.2.0，使用 `-Dcdsp_vpp=disabled -Dgpu_copy=enabled -Dvulkan_vpp=enabled`，提供 `qcom_drv_video.so`、`msm_drv_video.so` 别名及 GStreamer VA 环境配置，用于 Qualcomm Iris V4L2 M2M 硬件编解码。

## 构建用户态包

```bash
./build.sh ubuntu
./build.sh debian
./build.sh fedora
sudo ./build.sh arch
```

产物和 `SHA256SUMS` 位于 `out/<distro>/`。[用户态工作流](.github/workflows/build-packages.yml) 在 `ubuntu-26.04-arm` 上构建四个发行版。主分支上匹配配方路径的推送仅生成制品。手动运行时填写新的 `release_tag`，才会重新构建并发布各发行版的 `gaokun3-packages-<distro>-arm64.tar.gz` 和 `SHA256SUMS`。

Arch 通过 HTTPS 获取滚动更新的上游引导归档，保留正常的软件包签名检查。平台包单独手动构建。已发布资产不会被覆盖。构建成功后仍需验证真机功能。

## 传感器配置

`gaokun3-sensors-config` 独立管理 SSC 数据、FastRPC 服务的附加配置和 udev 规则。签名源分发对应 `sensors-config-v…` Release 中的 DEB、RPM 或 Arch 包。它依赖传感器用户态组件，固件安装和服务启用由其他步骤负责。固件路径及本地配置优先级见[板级配置](files/gaokun3-sensors/README.zh-CN.md)。

在对应打包环境中运行 `./scripts/build-sensors-config.sh deb|rpm|arch OUT_DIR`，从三种格式中选一种。修改 `files/gaokun3-sensors/VERSION` 并合入 `main` 会触发独立发布。在 `main` 手动运行该工作流也会尝试发布。

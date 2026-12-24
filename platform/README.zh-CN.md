# Gaokun3 平台包

[English](https://github.com/gaokun3/packages/blob/main/platform/README.md) · **简体中文**

内核、固件和板级支持在 [versions.env](versions.env) 中独立管理版本。源码来自 [gaokun3/linux](https://github.com/gaokun3/linux) 和 [gaokun3/firmware](https://github.com/gaokun3/firmware/blob/main/README.zh-CN.md)。镜像构建器直接安装原生包。

[boot.env](boot.env) 定义每个内核的 `dtb/` 目录下的相对路径和新镜像的板级默认启动参数。`gaokun3-support` 将它安装到 `/usr/share/gaokun3/boot.env`。DTB 路径应保持与旧内核包兼容。缺少 EL2 DTB 的内核只生成 EL1 启动项。EL1 UKI 原样读取本机的 `/etc/kernel/cmdline`，EL2 UKI 在读取时仅剥离 `arm64.nopauth` 以启用硬件 PAC；升级软件包时保留用户对 `/etc/kernel/cmdline` 的修改，包括用户主动删除的参数。

## 构建

内核任务通过 `ccache` 跨次复用最多 2 GB 的编译缓存。打包、签名和升级验证使用本次构建的产物。

在原生 ARM64 Linux 环境中安装常用的内核构建依赖。Debian / Ubuntu 上需要 gcc、g++、make、bc、bison、flex、libssl-dev、libelf-dev、dwarves、kmod、git 和 zstd。另需 Python 3，RPM 和 Arch 打包需要 Docker。

在 packages 仓库根目录执行以下命令。

```bash
./build.sh platform-payload all out/payload
./build.sh platform-package deb out/payload out/platform-deb
./build.sh platform-package rpm out/payload out/platform-rpm
./build.sh platform-package arch out/payload out/platform-arch
```

`platform-payload` 也接受 `kernel`、`firmware`、`support` 和 `data`（固件与板级支持）。独立构建时使用干净的输出目录。同一内核版本重新发包需递增 `KERNEL_REVISION`。固件和板级支持各自维护修订号。Ubuntu 和 Debian 共用 ARM64 DEB。内核镜像、模块、DTB 和外部模块头文件来自同一次构建。

| 内容 | Debian / Ubuntu | Fedora | Arch ARM |
| --- | --- | --- | --- |
| 跟踪最新运行时的包 | linux-gaokun3 | kernel-gaokun3 | linux-gaokun3 |
| 内核镜像 | linux-image-KREL | kernel-gaokun3-core | linux-gaokun3-runtime-VERSION |
| 模块 | linux-modules-KREL | kernel-gaokun3-modules | 随运行时包安装 |
| 外部模块头文件 | linux-headers-KREL | kernel-gaokun3-devel | linux-gaokun3-headers-VERSION |
| 固件 | firmware-gaokun3 | gaokun3-firmware | linux-firmware-gaokun3 |
| 板级支持 | gaokun3-support | gaokun3-support | gaokun3-support |
| 可选 EL2/KVM 引导 | gaokun3-el2 | gaokun3-el2 | gaokun3-el2 |
| 可选 Visor 图形引导器 | gaokun3-visor | gaokun3-visor | gaokun3-visor |
| 可选 Plymouth 开关机动画 | gaokun3-plymouth-theme | gaokun3-plymouth-theme | gaokun3-plymouth-theme |

每份制品包含原生包、`manifest.json` 和 `SHA256SUMS`。构建流程用原生工具解包并逐字节校验，另行试编译外部模块。头文件按需安装。

## 安装和升级

挂载 `/boot/efi`，保留 `/etc/kernel/{cmdline,entry-token,install.conf}` 中的设备配置及 `layout=uki`。使用 apt、dnf 或 pacman 安装可信且版本匹配的运行时包。软件包事务通过 kernel-install 调用 gaokun3-uki。dracut 和 ukify 生成带版本号的 UKI，校验后才替换。固件和板级支持更新会刷新已安装内核的 UKI。

Fedora 使用 installonly 包，Debian、Ubuntu 和 Arch 采用带版本号的运行时包名，保留旧模块与 UKI。不要移除运行中的内核及其模块。systemd-boot 原有选择策略保持不变。按需安装可选包 `gaokun3-el2` 后，系统会为包含 EL2 DTB 的内核额外生成一个并存的 `[EL2/KVM]` 启动项（`*-el2.efi`），并在 `/boot/efi` 中部署固定版本的 `slbounce`、`qebspil`、`tcblaunch.exe` 与 DSP 固件副本；所有由该包写入的 ESP 文件均记录在 `/var/lib/gaokun3/el2/ledger.json`，卸载时按账本精确清理且不改动原 EL1 启动项。EL2 模式下无 QHEE，三大 DSP 由 UEFI 预启动并启用 `qcom,broken-reset`，运行期若 DSP 崩溃需整机重启恢复。按需安装可选包 `gaokun3-visor` 后，系统会按严格账本（`/var/lib/gaokun3/visor/ledger.json`）在 `/boot/efi/EFI/visor/` 部署适配 Gaokun3 的 Visor BootManager 并替换 `\EFI\BOOT\BOOTAA64.EFI`，完整保留 `\EFI\systemd\systemd-bootaa64.efi` 与 `\loader\loader.conf`；若同时安装 `gaokun3-el2`，无论先后顺序都会自动同步 `\EFI\visor\drivers\` 中的 EL2 驱动；卸载时先原子恢复 `systemd-boot` 再按账本清理（`apt remove` 保留用户修改过的 `boot.conf`，`apt purge` 彻底清除不留残留）。仅首次组装镜像时使用 `GAOKUN3_UKI_DEFER=1`，等待 EFI 系统分区和引导配置就绪后再执行钩子。Secure Boot 需要另行配置签名策略。

通用固件覆盖文件位于 `/usr/lib/firmware/updates`，设备专用 DSP、GPU、音频和指纹文件沿用已有路径。固件包保留来源说明与原始 SHA256SUMS。厂商二进制文件的再分发条款尚未独立核实。蓝牙助手修改包内覆盖文件。RSCS.bin 与传感器配置包分开维护。板级支持包注册声卡专属 ALSA UCM 别名，保留发行版的共享分派配置。Fedora SELinux 和桌面设置由镜像管理。

### Plymouth 开关机动画

安装可选包 `gaokun3-plymouth-theme`。在使用 Gaokun3 UKI 钩子的系统上，按以下步骤启用主题：

1. 记下当前主题设置，再在 `/etc/plymouth/plymouthd.conf` 的 `[Daemon]` 段中设置
   `Theme=gaokun3`。
2. 在 `/etc/kernel/cmdline` 的现有一行末尾加上 `splash`，保留其他参数。
3. 挂载 `/boot/efi` 后运行 `sudo gaokun3-uki rebuild`。主题升级后也可运行此命令，
   将更新后的动画放入现有 UKI。

恢复时还原原来的主题设置，移除第 2 步新增的 `splash`，并在卸载主题包后运行
`sudo gaokun3-uki rebuild`。主题包只安装主题文件和素材来源说明。

## CI 与验证

[平台构建工作流](../.github/workflows/platform-packages.yml) 手动运行，与本地共用 `build.sh`。完整验证选择 `components=all` 和 `image_smoke=true`，在四个发行版的最小化镜像上执行（跳过完整桌面包安装以加速验证）。发布另有独立工作流。

1. 将 `IMAGE_BUILDER_COMMIT` 指向已审核的 build 提交。CI 只在临时检出目录中去掉线上内核跟踪包，通过签名源安装用户态组件。`ci-install.py` 校验候选制品的清单、来源提交、版本、架构和哈希，然后在组装镜像前安装本次构建的运行时包。
2. 每张一次性镜像从线上签名源重装用户态元包、传感器配置和关键库。线上与本地版本一致时也重装内核跟踪包。
3. 用独立的测试内核和固件修订版验证内核单独升级、旧内核保留、固件升级与降级、失败保护、卸载和索引清理。测试版本不会发布或混入普通制品。

构建制品带有完整性校验。软件源签名由 repo 完成。旧版未受包管理的镜像需要单独验证迁移，硬件功能需要真机测试。

## 发布

确认需要发布后，把成功构建的运行编号、packages 源提交完整 SHA 和发布范围写入 [release.env](release.env)。可选 `all`、`kernel`、`firmware`、`support` 或 `data`。改动合入 `main` 即触发发布，在 `main` 手动运行也会读取同一文件。全量验证后可以只发布一个组件。

发布流程复用已校验的正常包，核实版本和哈希，按组件创建 `kernel-v…`、`firmware-v…`、`support-v…`，不覆盖已有资产。每组包含三种包格式、`manifest.json` 和 `SHA256SUMS`。上传文件名用下划线替换 GitHub 可能改写的字符，清单保留原生文件名。

将变更组件的新标签和清单 SHA256 写入 `repo/releases.env`，验证并部署签名源。新镜像和已有系统共用该源，`build.env` 无需同步组件版本。详见[维护指南](https://github.com/gaokun3/.github/blob/main/MAINTENANCE.zh-CN.md)。

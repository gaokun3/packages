# Gaokun3 传感器配置

[English](README.md) · **简体中文**

[签名源](https://github.com/gaokun3/repo/blob/main/README.zh-CN.md)通过 `gaokun3-userspace` 的依赖安装 `gaokun3-sensors-config`。`registry/registry` 是有意保留的零字节文件，验证时检查文件存在性与清单哈希。

这些设备文件原样迁自 gaokun3/build 的 `board/sensors`，来源提交为 `1553e0de6634289c096d9402b2c3b7bd8b4291ed`。软件包提供传感器注册表、配置文件、SoC 标识、守护进程附加配置和 udev 规则。内核、传感器固件及 RSCS.bin 由其他包提供，本包不会启用服务。

已有系统需保留匹配的 SLPI 固件，以及 `/usr/share/gaokun3/hexagonrpcd-root/dsp/sdsp/RSCS.bin`。可按需启用 `hexagonrpcd`，现有镜像默认启用。本地 `/etc` 下同名的覆盖配置优先于随包提供的服务附加配置和 udev 规则。

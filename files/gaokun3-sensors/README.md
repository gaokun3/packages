# Gaokun3 sensor configuration

**English** · [简体中文](README.zh-CN.md)

The [signed repository](https://github.com/gaokun3/repo#readme) installs `gaokun3-sensors-config` as a dependency of `gaokun3-userspace`. The `registry/registry` marker is intentionally empty. Verify its presence and checksum.

These device files are migrated unchanged from gaokun3/build's board/sensors
profile at 1553e0de6634289c096d9402b2c3b7bd8b4291ed. The package supplies the
sensor registry/configuration, SoC identity, daemon drop-in and udev rule.
It does not enable services or install a kernel, sensor firmware or RSCS.bin.

For existing systems, keep the board's compatible SLPI firmware and companion
RSCS.bin at /usr/share/gaokun3/hexagonrpcd-root/dsp/sdsp/RSCS.bin. Enable
hexagonrpcd separately if desired; the existing image policy still does so.
A local /etc override takes precedence over the vendor drop-in or udev rule.

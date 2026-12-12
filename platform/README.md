# Gaokun3 platform packages

**English** · [简体中文](https://github.com/gaokun3/packages/blob/main/platform/README.zh-CN.md)

Kernel, firmware and hardware support have independent versions in versions.env. The pinned kernel is from gaokun3/linux; the firmware snapshot comes from [gaokun3/firmware](https://github.com/gaokun3/firmware). The image builder installs these packages; it does not compile the kernel or copy firmware.

## Build

On native ARM64 Linux, install the standard kernel build dependencies (gcc, g++, make, bc, bison, flex, libssl-dev, libelf-dev, dwarves, kmod, git and zstd on Debian/Ubuntu), Python 3, and Docker for RPM/Arch wrapping.

```bash
./build.sh platform-payload all out/payload
./build.sh platform-package deb out/payload out/platform-deb
./build.sh platform-package rpm out/payload out/platform-rpm
./build.sh platform-package arch out/payload out/platform-arch
```

The payload command also accepts kernel, firmware, support or data (firmware + support). Use a clean output directory for an independent component build. Increment KERNEL_REVISION for a new immutable build of the same Linux version; firmware and support revisions are separate. Ubuntu/Debian share native ARM64 DEBs. The image, modules, DTB and external-module headers originate from the same kernel build.

| Content | Debian / Ubuntu | Fedora | Arch ARM |
| --- | --- | --- | --- |
| Latest runtime | linux-gaokun3 | kernel-gaokun3 | linux-gaokun3 |
| Image | linux-image-KREL | kernel-gaokun3-core | linux-gaokun3-runtime-VERSION |
| Modules | linux-modules-KREL | kernel-gaokun3-modules | included in runtime |
| External-module headers | linux-headers-KREL | kernel-gaokun3-devel | linux-gaokun3-headers-VERSION |
| Firmware | firmware-gaokun3 | gaokun3-firmware | linux-firmware-gaokun3 |
| Support | gaokun3-support | gaokun3-support | gaokun3-support |

Each artifact contains native packages, manifest.json and SHA256SUMS. Native tools unpack and byte-check every package. Headers are optional and never a runtime dependency. The kernel build smoke-tests an external module.

## Installation and updates

Use apt, dnf or pacman with a trusted matching runtime package set. Mount /boot/efi and preserve the device-specific /etc/kernel/{cmdline,entry-token,install.conf} (layout=uki). The native transaction calls gaokun3-uki via kernel-install; dracut and ukify generate and verify a versioned UKI before replacing it. Firmware/support updates refresh installed packaged kernels. Fedora uses installonly packages, and Debian/Ubuntu and Arch use versioned runtime names, so previous modules and UKIs remain available. Do not remove a running kernel or its matching modules. The existing systemd-boot selection policy is not changed. For initial image assembly only, GAOKUN3_UKI_DEFER=1 defers the hook until the target ESP and boot configuration exist. Secure Boot requires an explicitly configured signing policy.

The firmware uses /usr/lib/firmware/updates for generic overrides and the existing paths for device-specific DSP, GPU, audio and fingerprint files. The package includes firmware provenance and original SHA256SUMS; vendor redistribution terms have not been independently verified. The Bluetooth helper edits the packaged override. RSCS.bin is separate from the sensor configuration package. The support package registers card-specific ALSA UCM aliases and does not overwrite the shared distro dispatcher. Fedora SELinux and desktop setup remain image-specific.

## CI and validation

The manual build workflow runs the same build.sh commands and uploads native package artifacts; publication is a separate explicit workflow. Full image validation requires components=all and image_smoke=true. Each of the four targets uses GNOME. Before testing a new version, set IMAGE_BUILDER_COMMIT to a reviewed build commit whose build.env matches the candidate kernel release, firmware version and support version. The test sets the two source commits in its temporary checkout from platform/versions.env. Public images keep their own released source pins. A test branch can carry those values before publication. PLATFORM_PACKAGES_DIR bypasses the Release download and retains the checks against those values. Each disposable image checks its signed online source and reinstalls the tracking package when the public version matches the installed candidate. The kernel and firmware upgrade tests use separate local fixtures. The workflow builds a real second kernel release and a firmware revision in a separate test payload, checks all four distro images, and exercises kernel-only upgrade, firmware upgrade/downgrade and removal, including generated index cleanup. Test fixture versions are never released or mixed into normal artifacts. The image checks do not establish physical hardware functionality.

Artifacts are integrity-checked, not signed repository metadata. Existing unmanaged legacy images need separate migration testing.

## Publish

After CI succeeds, set the successful normal platform build run ID, its exact source commit and the requested components (all, kernel, firmware, support or data) in release.env. Merging a change to platform/release.env into main triggers publication. A manual run on main reads the same file. A full validation run can supply just one component for release. It promotes the original checked binaries, verifies versions and checksums, and publishes separate kernel-v…, firmware-v… and support-v… releases without replacing existing assets. Test fixtures are excluded. Each release includes all three native formats, a manifest.json and SHA256SUMS. Asset filenames use underscores instead of characters GitHub may normalize; manifest.json preserves the native filename. The image builder pins the release manifests by SHA256 and downloads runtime packages only. For each changed component, update its tag and manifest SHA256 in repo/releases.env for online updates and in build/build.env for new images. Also align the corresponding source commit and version fields in build.env. See the [maintenance guide](https://github.com/gaokun3/.github/blob/main/MAINTENANCE.md) for the release sequence.

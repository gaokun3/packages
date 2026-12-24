# Gaokun3 platform packages

**English** · [简体中文](https://github.com/gaokun3/packages/blob/main/platform/README.zh-CN.md)

Kernel, firmware and hardware support have independent versions in versions.env. The pinned kernel is from gaokun3/linux; the firmware snapshot comes from [gaokun3/firmware](https://github.com/gaokun3/firmware). The image builder installs these packages; it does not compile the kernel or copy firmware.

[boot.env](boot.env) defines stable DTB paths relative to each kernel’s `dtb/` directory and the board arguments for new images. `gaokun3-support` installs it at `/usr/share/gaokun3/boot.env`. Keep the paths compatible with previous kernel packages. A kernel without its own EL2 DTB keeps only its EL1 entry. The EL1 UKI reads `/etc/kernel/cmdline` verbatim, while the EL2 UKI reads `/etc/kernel/cmdline` and strips only `arm64.nopauth` so hardware PAC stays enabled in EL2. Package upgrades leave `/etc/kernel/cmdline` alone, including arguments the user has removed.

## Build

The kernel job reuses up to 2 GB of `ccache` compiler outputs across runs. Packaging, signing and upgrade checks use fresh outputs.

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
| Optional EL2/KVM boot | gaokun3-el2 | gaokun3-el2 | gaokun3-el2 |
| Optional Visor boot manager | gaokun3-visor | gaokun3-visor | gaokun3-visor |
| Optional Plymouth splash | gaokun3-plymouth-theme | gaokun3-plymouth-theme | gaokun3-plymouth-theme |

Each artifact contains native packages, manifest.json and SHA256SUMS. Native tools unpack and byte-check every package. Headers are optional and never a runtime dependency. The kernel build smoke-tests an external module.

## Installation and updates

Use apt, dnf or pacman with a trusted matching runtime package set. Mount /boot/efi and preserve the device-specific /etc/kernel/{cmdline,entry-token,install.conf} (layout=uki). The native transaction calls gaokun3-uki via kernel-install; dracut and ukify generate and verify a versioned UKI before replacing it. Firmware/support updates refresh installed packaged kernels. Fedora uses installonly packages, and Debian/Ubuntu and Arch use versioned runtime names, so previous modules and UKIs remain available. Do not remove a running kernel or its matching modules. The existing systemd-boot selection policy is not changed. Installing the optional `gaokun3-el2` package adds a side-by-side `[EL2/KVM]` UKI entry (`*-el2.efi`) for each kernel that ships the EL2 DTB, deploys pinned UEFI boot drivers (`slbounce` and `qebspil`), `tcblaunch.exe`, and DSP firmware copies into `/boot/efi`, and tracks every owned ESP file in `/var/lib/gaokun3/el2/ledger.json` for clean removal while keeping the original EL1 boot entry untouched. In EL2 mode without QHEE, DSP subsystems are pre-started by UEFI (`qcom,broken-reset`) and cannot be hot-restarted if a DSP crashes. Installing the optional `gaokun3-visor` package deploys the Gaokun3-adapted Visor BootManager (`\EFI\visor\`) and activates it at `\EFI\BOOT\BOOTAA64.EFI` with a strict ledger (`/var/lib/gaokun3/visor/ledger.json`) while preserving `\EFI\systemd\systemd-bootaa64.efi` and `\loader\loader.conf`, coordinating EL2 UEFI drivers in `\EFI\visor\drivers\` with `gaokun3-el2` in any install/remove order, preserving user-modified `boot.conf` across upgrades and `apt remove`, and atomically restoring `systemd-boot` on removal (`apt purge` cleans modified config too). For initial image assembly only, GAOKUN3_UKI_DEFER=1 defers the hook until the target ESP and boot configuration exist. Secure Boot requires an explicitly configured signing policy.

The firmware uses /usr/lib/firmware/updates for generic overrides and the existing paths for device-specific DSP, GPU, audio and fingerprint files. The package includes firmware provenance and original SHA256SUMS; vendor redistribution terms have not been independently verified. The Bluetooth helper edits the packaged override. RSCS.bin is separate from the sensor configuration package. The support package registers card-specific ALSA UCM aliases and does not overwrite the shared distro dispatcher. Fedora SELinux and desktop setup remain image-specific.

### Plymouth boot and shutdown animation

Install `gaokun3-plymouth-theme` to make the theme available. To activate it
on a Gaokun3 installation that uses the packaged UKI hook:

1. Record the current theme setting, then set `Theme=gaokun3` in the
   `[Daemon]` section of `/etc/plymouth/plymouthd.conf`.
2. Append `splash` to the existing line in `/etc/kernel/cmdline`, preserving
   the other arguments.
3. With `/boot/efi` mounted, run `sudo gaokun3-uki rebuild`. Use the same
   command to pick up changed animation files in existing UKIs after an upgrade.

To switch back, restore the previous theme setting, remove `splash` if you
added it in step 2, and run `sudo gaokun3-uki rebuild` after removing the theme
package. The package itself only installs theme files and provenance.

## CI and validation

The manual build workflow runs the same build.sh commands and uploads native package artifacts; publication is a separate explicit workflow. Full image validation requires components=all and image_smoke=true. Each of the four targets uses the headless minimal profile to keep CI fast while testing real package-manager transactions. Pin `IMAGE_BUILDER_COMMIT` to a reviewed image builder. CI edits only its disposable checkout to omit the public kernel tracking package. It installs userspace from the signed repository. `ci-install.py` checks the local candidate manifest, source commits, versions, architectures and digests, then installs the runtime candidates before the image stage. Each test reinstalls userspace, sensor data and selected libraries from the live source. It also reinstalls the kernel tracking package when the online and installed versions match. The kernel and firmware upgrade tests use separate local fixtures. The workflow builds a real second kernel release and a firmware revision in a separate test payload, checks all four distro images, and exercises kernel-only upgrade, firmware upgrade/downgrade and removal, including generated index cleanup. Test fixture versions are never released or mixed into normal artifacts. The image checks do not establish physical hardware functionality.

Artifacts are integrity-checked, not signed repository metadata. Existing unmanaged legacy images need separate migration testing.

## Publish

After CI succeeds, set the successful normal platform build run ID, its exact source commit and the requested components (all, kernel, firmware, support or data) in release.env. Merging a change to platform/release.env into main triggers publication. A manual run on main reads the same file. A full validation run can supply just one component for release. It promotes the original checked binaries, verifies versions and checksums, and publishes separate kernel-v…, firmware-v… and support-v… releases without replacing existing assets. Test fixtures are excluded. Each release includes all three native formats, a manifest.json and SHA256SUMS. Asset filenames use underscores instead of characters GitHub may normalize; manifest.json preserves the native filename. For each changed component, update the tag and manifest SHA256 in `repo/releases.env`, validate and deploy the signed repository. Existing systems and new images consume that source. Keep `build.env` independent of component releases. See the [maintenance guide](https://github.com/gaokun3/.github/blob/main/MAINTENANCE.md) for the release sequence.

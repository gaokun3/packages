# Gaokun3 platform packages (development)

Kernel, firmware and board support are versioned separately. `versions.env` pins the kernel and the byte-identical firmware snapshot (currently on gaokun3/build's firmware-source branch). This preserves an independent build boundary even before dedicated repositories can be created. No GitHub Release is produced by validation CI.

Build payloads on a native ARM64 Linux host with the kernel toolchain (`platform/build-payload.sh kernel`); data payloads can be built independently (`platform/build-payload.sh data`, or `firmware` and `support` separately). The runtime and external-module header packages share one kernel build. A new immutable kernel release must bump KERNEL_REVISION; firmware/support revisions are independent. Headers are not a runtime dependency. No UAPI header package replaces the distro's libc headers.

Common firmware is packaged under /usr/lib/firmware/updates, which the kernel searches before the stock directory. Device-specific files remain at the original paths for remoteproc, pd-mapper and fingerprint userspace. The Bluetooth NVM helper edits the override, not the distro's firmware; its per-device backup is generated at runtime. See the firmware provenance in the firmware package; vendor redistribution terms have not been independently verified. The DSP companion RSCS.bin is included, but not the separately packaged sensor configuration.

The support package calls kernel-install through gaokun3-uki using a dedicated plugin, avoiding duplicate distribution hooks. Initial image creation must provide /etc/kernel/{cmdline,entry-token,install.conf} and a mounted /boot/efi before running gaokun3-uki sync. The cmdline and boot token remain user/image-specific. Existing UKIs are not overwritten until a replacement has been built and checked for Linux, initrd, DTB, cmdline and uname sections. Firmware/support updates refresh all packaged kernels. Existing unmanaged legacy UKIs are intentionally not removed or refreshed. The user may boot the previous kernel; do not remove the running kernel or its matching modules. No automatic signing keys are generated. Secure Boot needs a configured signing policy.

The shared SC8280XP ALSA UCM dispatcher can already be owned by alsa-ucm-conf. It is supplied as a reference in /usr/share/gaokun3/ucm2, not claimed at the distro path; the image builder retains its existing dispatcher installation until a collision-free ALSA overlay is validated. Other Gaokun3 board files are packaged. Fedora SELinux and first-boot/desktop setup remain image-specific. On old images, review any conffile prompts for changed board files (especially Bluetooth); do not replace local cmdline or boot token.

Source integration and package/boot validation must precede releases. Firmware-only and kernel-only builds may be packaged independently; installation requires matching runtime dependencies. The existing image pipeline remains available until package-based assembly is verified.

## Package names and use

| Content | Debian / Ubuntu | Fedora | Arch ARM |
| --- | --- | --- | --- |
| Latest runtime | linux-gaokun3 | kernel-gaokun3 | linux-gaokun3 |
| Versioned image | linux-image-KREL | kernel-gaokun3-core | linux-gaokun3-runtime-VERSION |
| Runtime modules | linux-modules-KREL | kernel-gaokun3-modules | included in versioned runtime |
| External-module headers | linux-headers-KREL | kernel-gaokun3-devel | linux-gaokun3-headers-VERSION |
| Firmware | firmware-gaokun3 | gaokun3-firmware | linux-firmware-gaokun3 |
| Board support | gaokun3-support | gaokun3-support | gaokun3-support |

Run `python3 platform/package.py deb|rpm|arch PAYLOAD OUT` in the appropriate packaging environment. Each package is built by native packaging tools, extracted, and checked byte-for-byte against its source payload. The output includes manifest.json (roles, versions, SHA256, size and default install set) and SHA256SUMS. Ubuntu and Debian use the identical runtime DEBs; target-specific installation testing is still required. The Arch tracking package depends on a versioned runtime rather than replacing the previous runtime's modules. Fedora uses installonlypkg(kernel) for the runtime and devel subpackages. Headers are optional on all targets; users should install a matching exact version when building external modules.

Do not publish validation artifacts as production releases before installation and upgrade tests. The artifact manifest is an integrity check, not a signature or trusted package repository. For local migration, only install files from a trusted build. A future signed APT/DNF/pacman repository can publish the same native packages. For initial rootfs assembly only, GAOKUN3_UKI_DEFER=1 defers package hooks until the target ESP and cmdline are ready. Normal upgrades must not set it.

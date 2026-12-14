# Gaokun3 Visor BootManager Provenance

`gaokun3-visor` packages the Gaokun3-adapted [Visor BootManager](https://github.com/gaokun3/Visor-BootManager) (forked from [gaokun3-dev/Visor-BootManager](https://github.com/gaokun3-dev/Visor-BootManager)) as an optional graphical UEFI boot manager with touchscreen, volume/power key, EC watchdog, Huawei BGRT logo handoff, UKI auto-discovery, and `qebspil` + `slbounce` EL2/KVM driver support.

## Pinned Release Inputs

- Repository: https://github.com/gaokun3/Visor-BootManager (`gaokun3` branch)
- Release tag: `v1.6.4-gaokun3.2` (commit `de2756a8138d1785355a9bb3ac56414f7031986a`)
- `visor_aa64.efi` SHA256: `cc3e5e2aebd838d10fa3383f072a4c430744d4c4bb55c475a7559da8fe3d6a29`
- `visor-esp-assets.tar` SHA256: `9d08a21dacd7d6acb6c6cf2faaac11654298993fa0e26d2385f38f88b7307fc5`

## Licensing & Attribution

See the bundled `LICENSE` and `CREDITS.md` files installed under `/usr/lib/gaokun3/visor/assets/` (and copied to `/boot/efi/EFI/visor/`).

# Gaokun3 Visor BootManager Provenance

`gaokun3-visor` packages the Gaokun3-adapted [Visor BootManager](https://github.com/gaokun3/Visor-BootManager) (forked from [gaokun3-dev/Visor-BootManager](https://github.com/gaokun3-dev/Visor-BootManager)) as an optional graphical UEFI boot manager with touchscreen, volume/power key, EC watchdog, Huawei BGRT logo handoff, UKI auto-discovery, and `qebspil` + `slbounce` EL2/KVM driver support.

## Pinned Release Inputs

- Repository: https://github.com/gaokun3/Visor-BootManager (`gaokun3` branch)
- Release tag: `v1.6.4-gaokun3.4` (commit `9b073190c5abf531e34e4b4b826967c6dd97f5a7`)
- `visor_aa64.efi` SHA256: `4275520260318bc25de74910ca72089c67847862d5b703036ed8cac89cc37d35`
- `visor-esp-assets.tar` SHA256: `664b10d9b4ecde30ea2fe7603a90d1a66bfcfacf3a6585c8b2ee2c0784ada3e7`

## Licensing & Attribution

See the bundled `LICENSE` and `CREDITS.md` files installed under `/usr/lib/gaokun3/visor/assets/` (and copied to `/boot/efi/EFI/visor/`).

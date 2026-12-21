# Gaokun3 Visor BootManager Provenance

`gaokun3-visor` packages the Gaokun3-adapted [Visor BootManager](https://github.com/gaokun3/Visor-BootManager) (forked from [gaokun3-dev/Visor-BootManager](https://github.com/gaokun3-dev/Visor-BootManager)) as an optional graphical UEFI boot manager with touchscreen, volume/power key, EC watchdog, Huawei BGRT logo handoff, UKI auto-discovery, and `qebspil` + `slbounce` EL2/KVM driver support.

## Pinned Release Inputs

- Repository: https://github.com/gaokun3/Visor-BootManager (`gaokun3` branch)
- Release tag: `v1.6.4-gaokun3.3` (commit `e27d18e9ca7ae440aea53aa6e9ad692c4c7c1d9b`)
- `visor_aa64.efi` SHA256: `6ea5b64740d3a04325557c82dcc62baadedb4432b4495371b1af6ca603df25b7`
- `visor-esp-assets.tar` SHA256: `c1e4e80fe041a74b9c79be172aa2c6442a6c098363f2e7c5da0c976b2688b604`

## Licensing & Attribution

See the bundled `LICENSE` and `CREDITS.md` files installed under `/usr/lib/gaokun3/visor/assets/` (and copied to `/boot/efi/EFI/visor/`).

# OKC Limitless

The recipe for OKC Limitless, based on LineageOS branch `lineage-24.0` (Android 17).

This branch doesn't contain the Android source. [rom-build.sh](https://github.com/droidcore/okcore-rom/tree/rombuild) downloads it from LineageOS and adds these files.

| File | Purpose |
| --- | --- |
| `okcore.conf` | ROM name, edition, device and hosting |
| `manifests/device.xml` | Device, kernel and vendor sources |
| `vendor/okcore/` | What OkCore adds, with pinned app downloads in `apps.tsv` |
| `patches/` | Small changes to LineageOS |
| `cleanse.sh`, `cleanse.bat` | Remove emulator support |

To make a ROM for your phone, follow [Your first device](https://github.com/droidcore/okcore-rom/blob/main/wiki/Your-first-device.md).

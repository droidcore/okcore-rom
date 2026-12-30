# Emulator support

The emulator build uses LineageOS's `lineage_sdk_phone_x86_64` product and its drivers. The files here are added on top.

`cleanse.sh` (or `cleanse.bat` on Windows) removes this folder and every block marked `okcore-emulator`. `rom-build.sh create` does that for you.

# Patches

Small changes to LineageOS. The folder name is the path in the Android source:

    patches/frameworks/base/0001-example.patch

`rom-build.sh build` applies them in name order with `git am`, and stops at the first one that doesn't fit.

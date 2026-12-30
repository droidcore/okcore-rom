# How it works

The Android source is far too big for one GitHub repository, so each branch is only a recipe. `build` then:

1. downloads the matching LineageOS branch, without old history
2. adds your sources from `manifests/`
3. adds `vendor/okcore/` through LineageOS's `vendor/extra/product.mk`, so LineageOS itself isn't changed
4. downloads the apps in `apps.tsv` and checks their SHA-256
5. applies `patches/`
6. compiles

## Why there are no GitHub forks

GitHub lets an account fork a repository only once, which would limit you to one phone. `create` downloads each branch as a ZIP, changes it for your phone and uploads it as a new repository. `.okcore-base` remembers which commit it came from, so `update` can still merge later changes.

## Emulator support

The base branches build for the Android emulator. `cleanse.sh` and `cleanse.bat` remove that part, and `create` does it for you.

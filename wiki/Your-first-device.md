# Your first device

You need a phone with an unlocked bootloader, a GitHub account, and Linux or WSL.

Start with a phone and version that LineageOS already supports. You can check by looking for `android_device_BRAND_CODENAME` at [github.com/LineageOS](https://github.com/LineageOS).

## 1. Get the tool

```sh
curl -fLO https://raw.githubusercontent.com/droidcore/okcore-rom/rombuild/rom-build.sh
chmod +x rom-build.sh
./rom-build.sh setup
```

`setup` names anything that's missing. It doesn't install anything.

## 2. Make your repository

```sh
./rom-build.sh create onclite
cd okcore-rom-onclite
git switch 5
```

Use your phone's codename instead of `onclite`. The examples below assume `rom-build.sh` is in the folder above.

## 3. Choose your settings

```sh
../rom-build.sh config
git commit -am "Set up my device"
```

For phones LineageOS supports, its build finds the device and kernel sources by itself. Add others by hand:

```sh
../rom-build.sh config source device/xiaomi/onclite LineageOS/android_device_xiaomi_onclite lineage-21
```

**Vendor files:** phones also need closed files from their maker, which LineageOS doesn't publish. The LineageOS build guide for your phone explains how to extract them. The build stops if they're missing.

## 4. Build

```sh
../rom-build.sh build --dry-run
../rom-build.sh build
```

Set `OKC_TREE` to put the Android source on another drive. It needs hundreds of GB, and the first build can take many hours.

## 5. Sign and test

```sh
../rom-build.sh keys      # only once; back up the folder it names
../rom-build.sh sign
```

Back up your phone, then install the ZIP from `out/` with your recovery. Check that it starts and that the basics work.

## 6. Publish

```sh
git push
../rom-build.sh publish
```

It shows the files and asks before uploading.

## Upload failed

If `create` made the repository but couldn't upload it, your local copy is safe. Go into it and run `git push --atomic origin --all`.

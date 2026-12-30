# OkCore

**Website:** https://droidcore.github.io/okcore-rom/

OkCore (OKC) is LineageOS with [DroidCore](https://github.com/droidcore/droidcore-services) built in. Maintainers build and host it for their own phones.

**Status: early development.** There are no ROMs to download yet, and no real build has been finished with these recipes.

## Versions

| Branch | Name | LineageOS | Android |
| --- | --- | --- | --- |
| [`1`](../../tree/1) | OKC-1 | 17.1 | 10 |
| [`2`](../../tree/2) | OKC-2 | 18.1 | 11 |
| [`3`](../../tree/3) | OKC-3 | 19.1 | 12L |
| [`4`](../../tree/4) | OKC-4 | 20 | 13 |
| [`5`](../../tree/5) | OKC-5 | 21 | 14 |
| [`6`](../../tree/6) | OKC-6 | 22.2 | 15 |
| [`7`](../../tree/7) | OKC-7 | 23.2 | 16 |
| [`limitless8`](../../tree/limitless8) | OKC Limitless (OKC-8) | 24.0 | 17 |

## Editions

| Edition | What's in it | Who builds it |
| --- | --- | --- |
| **EMB** (embedded) | No DroidCore apps or F-Droid until you add them | The organization that uses it, always |
| **STND** (standard) | F-Droid and DroidCore Services | Device maintainers |
| **MX** (max) | Standard plus DroidCore Messages and Video | Device maintainers, for `limitless8` only |

## Make a ROM for your phone

You need Linux (or WSL) and a GitHub account. Compiling needs hundreds of GB of disk space; the other steps don't.

```sh
curl -fLO https://raw.githubusercontent.com/droidcore/okcore-rom/rombuild/rom-build.sh
chmod +x rom-build.sh
./rom-build.sh setup
./rom-build.sh create CODENAME
```

`create` shows what it will make on GitHub and asks first. Then follow [Your first device](wiki/Your-first-device.md).

## More

- [Guides](wiki/Home.md)
- [Contributing](CONTRIBUTING.md): improve OkCore itself
- [Maintaining](MAINTAINING.md): look after a device
- [Security](SECURITY.md)
- [Device list](devices.json)

OkCore is an independent project. It is not affiliated with LineageOS, Google or F-Droid. The files here are under [Apache-2.0](LICENSE); the software a build downloads keeps its own licenses.

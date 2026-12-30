# rom-build.sh

One script that makes, configures, builds, signs and publishes OkCore ROMs.

```sh
curl -fLO https://raw.githubusercontent.com/droidcore/okcore-rom/rombuild/rom-build.sh
chmod +x rom-build.sh
./rom-build.sh setup
```

See [Your first device](https://github.com/droidcore/okcore-rom/blob/main/wiki/Your-first-device.md) and [all commands](https://github.com/droidcore/okcore-rom/blob/main/wiki/rom-build-commands.md).

The tests are offline and use stand-ins for GitHub and the Android build. No full Android build has been finished with this tool yet.

```sh
git clone https://github.com/droidcore/okcore-rom base
tests/test.sh base
```

# Embedded builds

EMB is for kiosks, signs, machines and other devices an organization controls. You build it yourself, so you decide what's allowed and what's blocked, and nobody else holds your keys.

1. Make a repository with `rom-build.sh create`. It's public; change that in its GitHub settings if you need to.
2. Set the edition: `rom-build.sh config EDITION=EMB`
3. Add only the modules you need: `rom-build.sh config APPS_EXTRA="MyKiosk"`. Put the source of your own apps in `manifests/device.xml`.
4. Put your restrictions in `vendor/okcore/okcore.mk` or `patches/`.
5. Build and sign it with your own keys, then install it yourself. `publish` always refuses EMB.

OkCore doesn't lock anything down for you. Check your restrictions on the real device before you rely on them.

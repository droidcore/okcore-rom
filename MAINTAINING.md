# Maintaining a device

A maintainer owns `USER/okcore-rom-CODENAME`, builds the ROMs and hosts them. OkCore doesn't host them for you, except the newest MX builds once our server is ready.

## Your repository

- Keep the name `okcore-rom-CODENAME`.
- Keep these branches: `main`, `1` to `7`, and `limitless8`. Leave a version you don't support as it is.
- Don't commit ROM files or signing keys.

## Every release

1. `git switch 5` (or another version)
2. `rom-build.sh update`, then check and push the changes
3. `rom-build.sh build`
4. `rom-build.sh sign`
5. Install it on a real phone. Check that it starts, and test calls, Wi-Fi, sound, camera and charging.
6. `rom-build.sh publish`

List what doesn't work in the release notes. Never publish a ROM you haven't started on a real phone.

## Support levels

The level comes from how many of the 8 versions have a published **STND** build.

| Versions | Share | Level |
| --- | --- | --- |
| 7–8 | 87.5–100% | Supported and Mainstream |
| 6 | 75% | Supported |
| 5 | 62.5% | Stable |
| 2–4 | 25–50% | Early progress |
| 1 | 12.5% | Newborn |
| 0 | 0% | Unsupported |

*Supported* and *Supported and Mainstream* count only versions published within **21 days** of OkCore opening that version. Later ones count up to *Stable*. Check yours with `rom-build.sh status USER/okcore-rom-CODENAME`.

## Get listed

Open a [device request](../../issues/new/choose) once you have a published build. It gets added to [`devices.json`](devices.json).

## Your signing keys

Make them once with `rom-build.sh keys` and back them up offline. If you lose them, people have to erase their phones to move to your next ROM. If someone else gets them, they can make fake updates. See [Signing keys](wiki/Signing-keys.md).

## Stepping down

Say so in your README and open an issue here. Don't hand over your keys: the next maintainer makes new ones and tells users they need a clean install.

# Versions and editions

Each OkCore version has its own branch and follows one LineageOS branch. See the table in the [README](https://github.com/droidcore/okcore-rom#versions).

`limitless8` uses LineageOS 24.0. LineageOS has started 24.2, but not all of its parts have that branch yet.

## Editions

- **EMB** has no DroidCore apps or F-Droid until you add them. The organization that uses it builds it, and `publish` refuses it. See [Embedded builds](Embedded-builds.md).
- **STND** adds F-Droid and DroidCore Services. This edition decides a device's support level.
- **MX** also adds DroidCore Messages and Video. It's only for `limitless8`.

The exact app versions and checksums are in `vendor/okcore/apps.tsv` on each branch.

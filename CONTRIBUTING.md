# Contributing

This repository holds the OkCore base. Problems with one phone belong in that phone's `okcore-rom-CODENAME` repository.

## Where changes go

| Change | Branch |
| --- | --- |
| One OkCore version | `1` to `7`, or `limitless8` |
| The build tool or its tests | `rombuild` |
| README, guides, device list | `main` |

If a fix applies to several versions, open one pull request per branch.

## Before you open a pull request

1. Keep it to one change, and say why it's needed.
2. For `rombuild`, run ShellCheck and the tests. They work offline and take a few seconds:
   ```sh
   git clone https://github.com/droidcore/okcore-rom base
   shellcheck rom-build.sh
   tests/test.sh base
   ```
3. For a version branch, say what you tested: a dry run, a full build, the emulator or a phone. "Not built" is fine if you say so.
4. Put emulator-only lines between `okcore-emulator begin` and `okcore-emulator end`, so `cleanse` can remove them.

## Not accepted

- Android source code, ROM files or APKs. Add a source to `manifests/` or a pinned download to `vendor/okcore/apps.tsv` instead.
- Signing keys, passwords or tokens. If you pushed one by accident, replace it: deleting the commit isn't enough.
- Google apps, or files you have no right to share.

Contributions are under [Apache-2.0](LICENSE). Please follow the [code of conduct](CODE_OF_CONDUCT.md).

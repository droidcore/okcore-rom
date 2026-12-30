# Signing keys

Your keys prove that an update comes from you. Android's public test keys prove nothing, so `publish` refuses them.

```sh
rom-build.sh keys
```

This makes a folder at `~/.config/okcore/keys`. The keys have no password.

- Back it up offline, in two places.
- Never put it in a repository, a shared folder or a chat.
- `publish` stops if it finds a private key in your repository.

## DroidCore apps keep their own signature

DroidCore apps trust each other because DroidCore signed them. The build includes them as they are and checks their SHA-256. Don't sign them again.

## Known limit: APEX modules

From OKC-3 on, parts of Android come as APEX modules with their own inner keys. `sign` doesn't replace those yet, so they keep the test keys from the source. Treat OKC-3 and later as development builds until this is done.

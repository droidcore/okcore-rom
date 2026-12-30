# rom-build.sh commands

Run without a command to open a menu. Add `--yes` to skip questions.

| Command | What it does | Changes GitHub |
| --- | --- | --- |
| `setup` | Checks tools, disk, memory and login | No |
| `create CODENAME` | Makes your repository from ZIP copies of the base | Yes, asks first |
| `config` | Shows or changes settings | No |
| `config source PATH REPOSITORY BRANCH` | Adds a device, kernel or vendor source | No |
| `update` | Merges newer OkCore changes into the current branch | No |
| `keys` | Makes your ROM signing keys | No |
| `build` | Downloads the source and compiles | No |
| `sign` | Signs the last build | No |
| `publish [FILE]` | Uploads a signed ROM as a release | Yes, asks first |
| `status [USER/REPOSITORY]` | Shows versions and the support level | No |

## Settings from the environment

| Name | Meaning |
| --- | --- |
| `OKC_TREE` | Folder for the Android source |
| `OKC_JOBS` | Parallel compile jobs. Use fewer if you run out of memory |
| `OKC_MIN_DISK_GB`, `OKC_MIN_RAM_GB` | Change the resource check |
| `OKC_KEYS` | Folder with your signing keys |

The minimums are estimates until real builds have been measured. `build --force` ignores them.

## Not available yet

GitLab, building on another computer, and hosting outside GitHub releases.

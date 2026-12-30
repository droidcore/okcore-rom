# Troubleshooting

Look for the **first** error. The ones after it are usually caused by it.

| Message | What to do |
| --- | --- |
| `Nothing was downloaded. To try anyway...` | Free up disk space, add swap, or use a bigger machine. Set `OKC_TREE` to use another drive |
| `belongs to another project or version` | Give each LineageOS version its own source folder with `OKC_TREE` |
| `doesn't match its checksum` | Try again. If it keeps happening, open an issue: the file may have been changed |
| `doesn't fit this source` | LineageOS changed the code your patch edits. Make the patch again |
| `You and OkCore changed the same lines` | Compare your files with the copies in `okcore-conflicts/`, fix them by hand and commit |
| The build stops with `Killed` | It ran out of memory. Add swap, or use fewer jobs: `OKC_JOBS=2` |
| Missing `vendor/...` files | Extract them as the LineageOS guide for your phone explains |
| The phone doesn't start | Go back to your backup, then compare with a plain LineageOS build of the same version |

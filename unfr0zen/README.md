# unfr0zen changes

| Path | Contents |
|---|---|
| `UPSTREAM` | Upstream URL and the commit everything here is based on |
| `patches/` | The fork: one patch per commit, applied in order. Empty until milestone M5 |
| `fork.sh` | Turns the patches into a checkout and back |
| `theme/minisplit/` | Home screen theme, installed separately from the firmware |
| `theme/preview/` | Scenes for rendering the theme on a computer |
| `test-patches/` | Test-only patches, never part of a build |
| `render-theme.sh` | Renders the scenes with unfr0zen's own engine |

## Why patches

A submodule can't hold modified commits without a second repository to host them. A vendored copy buries a few hundred changed lines in a large tree that upstream changes daily. Patches keep the difference small, readable and easy to send upstream.

## Work on the fork

```sh
unfr0zen/fork.sh checkout     # clones into upstream/unfr0zen-fork
# edit and commit there
unfr0zen/fork.sh export       # rewrites patches/ from your commits
```

## Move to a newer upstream commit

```sh
cd upstream/unfr0zen-fork
git fetch origin
git rebase --onto <new commit> <old commit>
```

Put the new commit in `UPSTREAM`, run `fork.sh export`, and update the same commit in `tools/fetch-sources.sh` and PLAN.md section 11.

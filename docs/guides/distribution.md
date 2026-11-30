# Game repositories and the engine archive

A game can live outside this repository. The engine is a versioned source
archive, and the game pins one archive by commit hash. The game never clones
the engine repository and never contains its git history.

```text
~/Work/robi2d        engine repository, builds archives
~/Work/my_game       game repository, vendors one archive
```

## The archive

`make dist` writes `dist/robi2d-<label>.tar.gz` and prints its SHA-256. The
label defaults to the short commit hash. Set `LABEL=<tag>` for a release.
The archive holds:

| Path | Why |
|---|---|
| `engine/`, `engine_runtime/`, `engine_sdl3/` | Engine source |
| `vendor/karl2d/` | Must sit beside `engine/`, because the engine imports `../vendor/karl2d` |
| `tools/` | `assetc`, `trackc`, `check_trace`, `setup-odin.sh`, and the game build rules |
| `game/_template/` | The game a new repository copies |
| `docs/reference/api_index.md` | Used for the API diff during an update |
| `docs/schemas/` | Editor schemas for the asset sources |
| `LICENSE` | Engine license |
| `license/` | Third-party terms |
| `COMMIT` | Full commit hash, written by `dist.sh` |

The archive keeps the engine and tool test files. `make check-dist` runs
`odin check`, which compiles them, and they keep code paths alive for the vet
check. A game's `make test` still runs only the game package.

`vendor/karl2d/` is trimmed to the build inputs. It has no `examples/`,
`tests/`, `tools/`, or `.github/`.

`make dist` refuses a dirty tree, because `git archive` cannot see uncommitted
files. For a local check, `make dist COMMIT=WORKTREE` archives the working tree
and writes `<HEAD>-dirty` to `COMMIT`. Do not pin a worktree archive for a
shared game.

Robi2D tags monthly betas in the form `beta-YYYY-MM`, for example
`beta-2026-11`. A hotfix adds a letter: `beta-2026-11a`. The tag is a label for
people and GitHub Releases. The commit hash is still the source identity. It
appears in the lock and in the archive `COMMIT` file.

## Create a game

```sh
cd ~/Work/robi2d
make new GAME=my_game OUT=~/Work/my_game
```

The command builds the current archive, copies `game/_template` from it, writes
`robi2d.lock`, fetches the engine into `vendor/robi2d`, and builds the asset
tools. The game source and the engine pin come from the same commit.

If the engine tree has uncommitted changes, `make dist` refuses to run. Use
`COMMIT=WORKTREE make new GAME=my_game OUT=~/Work/my_game` for a local pin, and
commit before you share the game.

Without `OUT`, `make new GAME=my_game` copies the template to `game/my_game`
inside this repository. That path is for engine development.

## The lock

`robi2d.lock` is the only dependency record:

```ini
repo   = /path/to/robi2d
commit = b9fead87f1ae1857970d615ae501ca650b17fec2
source = file:///path/to/robi2d/dist/robi2d-b9fead8.tar.gz
sha256 = 9c1e4f...
odin   = dev-2026-11a
```

- `commit` is the source identity. It also appears in the archive `COMMIT`.
- `source` is where the archive comes from. `file://`, `http://`, and `https://`
  work.
- `sha256` detects a changed archive.
- `repo` is the local engine checkout used by `make update`.
- `odin` is the compiler pin. `make odin` installs it into `.tools/`.

`vendor/` is ignored by git. Any machine rebuilds it from the lock with
`make vendor`.

## Commands

Run these in the game repository.

| Command | What it does |
|---|---|
| `make vendor` | Fetch and verify the archive into `vendor/robi2d` |
| `make tools` | Build `bin/assetc`, `bin/trackc`, and `bin/check_trace` |
| `make build` | Build the game to `bin/<name>` |
| `make release` | Build an optimized binary with `-o:speed`; does not run it |
| `make debug` | Build a debug binary with `-debug -o:none`; does not run it |
| `make run` | Build and run |
| `make test` | Run the game package tests |
| `make check` | Vet the game with the engine flags |
| `make headless` | Build and run with no window, GPU, or audio |
| `make web` | Build the web version into `web/` |
| `make assets` | Build `assets/pack` from `assets/source` |
| `make check-assets` | Check the checked-in pack against its manifest |
| `make screenshot` | Capture one window screenshot |
| `make update COMMIT=<hash>` | Pin a new engine commit |
| `make version` | Print the vendored engine commit |
| `make doctor` | Report a missing tool or a compiler mismatch |
| `make clean` | Remove `bin/`, `build/`, and `web/` |

`make build` and `make test` fetch the archive and resolve the compiler first.
The collection flag `-collection:robi2d=vendor/robi2d` is added by
`tools/game.mk`, so the game source always imports `robi2d:engine`.

`make assets` builds the starter pack with no SoundFont, because it has no
songs. If you add music, pass the font path:
`make assets ASSET_BUILD_FLAGS="--soundfont /path/to/FluidR3_GM.sf2"`.

`tools/dist.sh` needs git 2.27 or newer for `git archive --add-file`.

## Update and rollback

```sh
cd ~/Work/robi2d
make dist COMMIT=HEAD
cd ~/Work/my_game
make update COMMIT=HEAD
```

`COMMIT` accepts a hash or a tag.

`make update` builds the requested commit in `repo`, compares the old and new
`docs/reference/api_index.md`, prints added and removed public procs, rewrites
the lock, fetches the archive, rebuilds the tools, and runs `make check`.

To roll back, run `make update COMMIT=<old hash>` again. The old archive must
still exist under `repo/dist/`. Keep archives you may need.

## Releases

Publish one annotated `beta-YYYY-MM` tag and one GitHub Release. Run this from
a clean `main` after `make gate`:

```sh
git tag -a beta-2026-11 -m "Robi2D beta-2026-11"
git push origin main
git push origin beta-2026-11
make dist LABEL=beta-2026-11
(cd dist && sha256sum robi2d-beta-2026-11.tar.gz > robi2d-beta-2026-11.tar.gz.sha256)
gh release create beta-2026-11 \
  --title "Robi2D beta-2026-11" \
  --notes-file docs/releases/beta-2026-11.md \
  dist/robi2d-beta-2026-11.tar.gz \
  dist/robi2d-beta-2026-11.tar.gz.sha256
```

The release holds the source archive, not a binary. Games still pin the commit
hash. `make update COMMIT=beta-2026-11` works because git resolves the tag to
that hash.

GitHub also writes automatic "Source code" zips and tarballs for a release.
They are full repository snapshots, not the engine archive. They have no
`COMMIT` file. Use the attached `robi2d-<tag>.tar.gz`.

## Public source

The local archive uses a `file://` source. A public game can point the lock at
the release asset:

```ini
source = https://github.com/total-function/robi2d/releases/download/beta-2026-11/robi2d-beta-2026-11.tar.gz
sha256 = <hash from the .sha256 asset>
```

The engine repository and the archive both carry `LICENSE` and the third-party
terms. `make check-dist` checks the archive layout.

## Invariants

- `engine/` and `vendor/karl2d/` stay siblings.
- `tools/assetc/` and `tools/assetlib/` stay siblings.
- The archive comes from a clean commit.
- `vendor/` stays out of git. The lock is the dependency record.
- One archive pins the engine and the asset tools, because the pack schema and
  the runtime reader must match.

## Troubleshooting

| Message | Cause | Fix |
|---|---|---|
| `the working tree is dirty; commit first` | `make dist` uses git, which skips uncommitted files | Commit, or use `COMMIT=WORKTREE` for a local check |
| `sha256 mismatch` | The archive changed after the lock was written | Restore the archive or update the lock |
| `archive commit ... does not match lock` | A different archive sits at the lock source | Fix `source` or the file |
| `the compiler differs from the lock` | `make doctor` found another Odin month | Run `make odin`, or set `ODIN` |
| `no robi2d.lock` | The command ran outside the game root | `cd` to the game root |

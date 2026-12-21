# Windows (MSYS2 UCRT64)

Robi2D builds natively on Windows with MSYS2 UCRT64. The native build uses
D3D11 for rendering and waveout for audio. WSL2 is a fallback, not the native
path.

## Install MSYS2

Download and install MSYS2 from <https://www.msys2.org/>. Open the **MSYS2
UCRT64** shell from the Start menu.

Do not use the plain MSYS2 or MINGW64 shell. The UCRT64 shell puts the UCRT64
compiler and libraries first.

Update the package database, then close and reopen the shell when pacman asks:

```sh
pacman -Syu
```

## Install packages

```sh
pacman -S --needed base-devel git curl tar unzip \
  mingw-w64-ucrt-x86_64-gcc \
  mingw-w64-ucrt-x86_64-pkgconf \
  mingw-w64-ucrt-x86_64-sdl3 \
  mingw-w64-ucrt-x86_64-ffmpeg
```

`ffmpeg` is needed for the OGG checks. The web smoke check needs Chrome or
Chromium; `make ci` finds it on `PATH` or in the standard Program Files paths.

Check the compiler path:

```sh
command -v gcc
```

The result must be under `/ucrt64/`, for example `/ucrt64/bin/gcc`. If it
prints `/usr/bin/gcc`, you opened the wrong shell.

## Build and run

```sh
git clone https://github.com/total-function/robi2d.git
cd robi2d
make doctor
make run
```

`make run` builds `bin/examples.exe` and opens the examples app. The Makefile
adds the `.exe` suffix and uses `pwd -W` for the Odin collection path.

The first build downloads the pinned Odin compiler into `.tools/`. The Windows
Odin archive also ships `wasm-ld.exe` for the web build.

## Line endings

The repository forces LF through `.gitattributes`. Keep Git from rewriting
line endings:

```sh
git config --global core.autocrlf false
```

If an existing checkout has CRLF files, clone it again. `make check-fmt` and
`make check-api-index` compare bytes and will fail on a CRLF tree.

## SDL3 desktop wrapper

```sh
make run SDL3=1
```

The UCRT64 `pkgconf` finds SDL3 without extra setup.

## Web build

```sh
make build TARGET=web
make check-web
```

`make check-web` serves `bin/web` and renders the shared smoke probe in headless
Chrome. It needs Chrome or Chromium and looks in the usual Program Files
locations. Set `CHROME_BIN` to use another browser:

```sh
export CHROME_BIN="C:/Program Files/Google/Chrome/Application/chrome.exe"
```

## Assets and music

`make check-assets` works with the committed packs.

`make assets` and `make check-assets-repro` need a SoundFont and an ffmpeg
with the `libvorbis` encoder. Download the FluidR3_GM SoundFont, then point the
build at it:

```sh
export SOUNDFONT="C:/Users/you/soundfonts/FluidR3_GM.sf2"
make assets
```

Without a SoundFont, `make check-tracks` still checks the songs with the
oscillator fallback.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `gcc` is under `/usr/bin` | The plain MSYS2 shell is open | Open **MSYS2 UCRT64** |
| `web build needs wasm-ld` | The local Odin copy is incomplete | Run `make odin` and check `.tools/odin/bin/wasm-ld.exe` |
| `check-fmt` reports every file | CRLF checkout | Set `core.autocrlf false` and clone again |
| `make assets` reports a missing SoundFont | No font or `SOUNDFONT` | Set `SOUNDFONT` to the `.sf2` path |
| `check-web` cannot find Chrome | Non-default install path | Set `CHROME_BIN` |
| `audio device` errors on a machine without sound | No output device | Use `make headless` for the gate checks |

## WSL2

WSL2 runs the Linux build. WSLg provides a window, and audio needs the WSLg
PulseAudio setup. Use the Linux quick start in `README.md`.

The native MSYS2 path is the supported Windows build. WSL2 is a fallback for
machines that cannot run MSYS2.

## What CI runs

The Windows job runs `make ci` under MSYS2 UCRT64: the full gate, the native
and web smoke probes, the native build, and a headless run. See
`docs/guides/testing.md`.

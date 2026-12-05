# macOS

Robi2D builds natively on macOS. The native build uses OpenGL for rendering and
CoreAudio for sound. This guide covers Apple Silicon and Intel Macs.

## Install the tools

Install the Xcode command line tools first. They provide the compiler and
linker that Odin needs:

```sh
xcode-select --install
```

Then install Homebrew packages:

```sh
brew install lld ffmpeg-full
export PATH="$(brew --prefix lld)/bin:$(brew --prefix ffmpeg-full)/bin:$PATH"
```

Both formulas are keg-only, so `PATH` must include their `bin` directories.
`lld` provides `wasm-ld` for the web build. `ffmpeg-full` provides the
`libvorbis` encoder for the asset tests and pack builds.

Check the encoder:

```sh
ffmpeg -hide_banner -encoders | grep libvorbis
```

The base Homebrew `ffmpeg` does not include this encoder. Use `ffmpeg-full` for
this repository. `make doctor` reports a missing encoder and names the fix.

## Apple Silicon

Odin ships a native arm64 binary for the pinned release. The first `make`
downloads it into `.tools/`. Homebrew installs under `/opt/homebrew`.

## Intel

Odin ships no macOS amd64 binary for the pinned release. `tools/setup-odin.sh`
builds Odin from source. The build needs LLVM 17 to 22 and a C++ compiler.
Homebrew's current `llvm` is 23, so install a supported version:

```sh
brew install llvm@22
export PATH="$(brew --prefix llvm@22)/bin:$PATH"
```

`llvm@22` also provides `wasm-ld`, so `lld` is optional. Set `LLVM_CONFIG` and
`ODIN_CXX` when the tools are not on `PATH`:

```sh
export LLVM_CONFIG="$(brew --prefix llvm@22)/bin/llvm-config"
export ODIN_CXX="$(brew --prefix llvm@22)/bin/clang++"
```

The first build takes several minutes. Later builds use `.tools/odin`.

If Rosetta reports `x86_64`, the setup script still selects the arm64 build on
an Apple Silicon Mac.

## Build and run

```sh
git clone https://github.com/total-function/robi2d.git
cd robi2d
make doctor
make run
```

`make run` builds `bin/examples` and opens the examples app. The first build
downloads the pinned Odin compiler and the formatter into `.tools/`.

For the optional SDL3 desktop wrapper:

```sh
brew install sdl3 pkg-config
make run SDL3=1
```

## Web build

```sh
make build TARGET=web
make check-web
```

`make check-web` serves `bin/web` and renders it in headless Chrome. Set
`CHROME_BIN` when Chrome is not in a default location.

## Screenshots

```sh
make screenshot GAME=examples SHOT_PATH=shots/examples.png
make shots
```

Screenshots need a visible window. `make shots` captures every example scene.
It builds a contact sheet when ImageMagick's `magick` is installed.

## Command key

karl2d forwards only Command-modified key events to AppKit. It skips Cmd+A,
Cmd+C, Cmd+V, and Cmd+X because the UI handles those shortcuts. Ctrl+C and
Ctrl+V stay in karl2d too. This stops AppKit from beeping on keys without a
matching menu item.

A macOS-only unit test covers the UI side of that rule. The vendor patch is in
`tools/patches/0001-mac-command-key.patch` and is described in
`docs/vendor/karl2d_changes.md`.

Check the AppKit side by hand. Open a text box in the examples app, press Cmd+C,
and confirm the text copies without a beep. Press Ctrl+C and confirm it does not
copy.

## CoreAudio

The native build selects `core_audio`. `make run` plays sound through the
default output device. `make headless` uses the nil audio backend and needs no
device. Check audio by running the examples and playing a sound on a Mac with
an output device.

## The gate

```sh
make gate
make fmt
```

`make gate` runs the full gate. It includes the asset tool tests, which need an
ffmpeg with `libvorbis`. `make fmt` rewrites source and must leave no diff.

`make check-assets` works with the committed packs. `make assets` and
`make check-assets-repro` need a SoundFont:

```sh
export SOUNDFONT="/path/to/FluidR3_GM.sf2"
make assets
```

OGG bytes depend on the ffmpeg and libvorbis versions. Do not commit packs
rebuilt on macOS with a different encoder version. `make check-tracks` uses the
oscillator fallback when no SoundFont is set.

## What CI runs

The macOS job runs `make ci`: the full gate, a headless run, and the web check.
It installs `lld` and `ffmpeg-full`, checks the encoder, and builds the native
app to check that `platform_mac` and `core_audio` link. See
`docs/guides/testing.md`.

| Symptom | Cause | Fix |
|---|---|---|
| `xcrun: error: invalid active developer path` | No command line tools | Run `xcode-select --install` |
| `Unknown encoder 'libvorbis'` | Base Homebrew ffmpeg | Install `ffmpeg-full` and put its `bin` first on `PATH` |
| `web build needs wasm-ld` | `lld` is not on `PATH` | Run `brew install lld` and add `$(brew --prefix lld)/bin` |
| `no llvm-config found` | Intel Mac without a supported LLVM | Install `llvm@22` and set `LLVM_CONFIG` |
| First build takes many minutes | Odin builds from source on Intel | Wait for the build, then use `.tools/odin` |
| `make screenshot` writes no PNG | No visible window | Run from a desktop session |

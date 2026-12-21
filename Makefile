SHELL := /bin/bash

GAME       ?= examples
TARGET     ?= native
ODIN_FLAGS ?=
ARGS       ?=
SDL3       ?= 0
HEADLESS_FRAMES ?= 120
SCREENSHOT_FRAME ?= 60
SHOT_PATH ?= shots/$(GAME).png
SHADER_SOURCE_DIR ?= assets/shaders
SHADER_OUTPUT_DIR ?= assets/shaders/compiled

# Android builds use `make android`, which selects the ABI and karl2d's build
# tool. TARGET=android would use the host target flags.
ifeq ($(TARGET),android)
  $(error use `make android`, not TARGET=android)
endif

# Toolchain versions default to the pins in tools/setup-odin.sh; override to bump.
ODIN_VERSION ?=
OLS_VERSION  ?=

# MSYS2 reports POSIX paths, but the Windows Odin and linker need C:/ paths.
ifeq ($(OS),Windows_NT)
  WIN_CURDIR := $(shell pwd -W)
else
  WIN_CURDIR := $(CURDIR)
endif

UNAME_S := $(shell uname -s)
MSYS := $(shell printf '%s' '$(UNAME_S)' | grep -Eq '^(MINGW|MSYS|CYGWIN)' && echo yes)
ifeq ($(MSYS),yes)
  EXE := .exe
else
  EXE :=
endif

# Locally downloaded toolchains (see tools/setup-odin.sh)
TOOLS_DIR ?= $(WIN_CURDIR)/.tools
ODIN_HOME ?= $(TOOLS_DIR)/odin
OLS_HOME  ?= $(TOOLS_DIR)/ols

# Prefer an Odin/odinfmt already on PATH; otherwise fall back to the local copy.
ODIN    ?= $(shell command -v odin 2>/dev/null || echo $(ODIN_HOME)/odin$(EXE))
ODINFMT ?= $(shell command -v odinfmt 2>/dev/null || echo $(OLS_HOME)/odinfmt$(EXE))

GAME_DIR   := game/$(GAME)
GAME_BIN   := bin/$(GAME)$(EXE)
GAME_HEADLESS := bin/$(GAME)_headless$(EXE)

# Games import the engine through this collection. It lets the same game
# source build here and from a vendored copy in another repository.
ROBI2D_FLAGS := -collection:robi2d=$(WIN_CURDIR)

# A game pins one engine archive by commit hash. See tools/dist.sh.
DIST_DIR    ?= $(WIN_CURDIR)/dist
DIST_COMMIT ?= $(if $(COMMIT),$(COMMIT),HEAD)
DIST_LABEL  ?= $(LABEL)

# SDL3=1 builds the desktop wrapper inside the game, which adds SDL3 gamepad
# and clipboard support. The default build and tests stay SDL3-free.
ifeq ($(SDL3),1)
  GAME_DIR        := game/$(GAME)/desktop
  GAME_BIN        := bin/$(GAME)_desktop$(EXE)
  SDL3_LINK_FLAGS := $(shell pkg-config --libs sdl3 2>/dev/null)
endif

# Scripted play always uses the plain game package, never the desktop wrapper.
PLAY_BIN := bin/$(GAME)_play$(EXE)

ifneq ($(filter $(UNAME_S),Linux Darwin),)
  ifeq ($(UNAME_S),Linux)
    RENDER_native := gl
    AUDIO_native  := alsa
  else
    RENDER_native := gl
    AUDIO_native  := core_audio
  endif
else ifeq ($(MSYS),yes)
  RENDER_native := d3d11
  AUDIO_native  := waveout
else
  RENDER_native := gl
  AUDIO_native  := nil
endif

ODIN_TARGET_native  :=
ODIN_TARGET_web     := -target:js_wasm32
ODIN_TARGET_linux   := -target:linux_amd64
ODIN_TARGET_windows := -target:windows_amd64
ODIN_TARGET_mac     := -target:darwin_amd64

RENDER_linux   := gl
RENDER_windows := d3d11
RENDER_mac     := gl
RENDER_web     := webgl

AUDIO_linux   := alsa
AUDIO_windows := waveout
AUDIO_mac     := core_audio
AUDIO_web     := web_audio

.PHONY: all build run headless build-headless build-play build-check-trace build-fake-ffmpeg build-fake-adb check check-tests check-tools check-api-index check-template check-fmt test test-tools test-unit test-integration test-audio check-leaks test-sdl3 test-game screenshot shots shots-ui fmt clean debug release odin ols api-index new scene entity doctor gate ci check-web play check-play assets check-assets check-assets-repro preview build-assetc build-trackc build-smoke build-smoke-native check-tracks check-native check-android check-smoke-probe dist clean-dist check-dist check-game shaders android android-run

all: run

debug: ODIN_FLAGS += -debug -o:none
debug: run

release: ODIN_FLAGS += -o:speed
release: run

# Download the local toolchains on first use; skipped when already available.
odin:
	@tools/setup-odin.sh --odin-only $(if $(ODIN_VERSION),--version "$(ODIN_VERSION)") --dir "$(TOOLS_DIR)"

ols:
	@tools/setup-odin.sh --ols-only $(if $(OLS_VERSION),--ols-version "$(OLS_VERSION)") --dir "$(TOOLS_DIR)"

# Report the tools this repository needs. It never installs anything.
doctor:
	@tools/doctor.sh

# Package one commit as a source archive for a game repository.
# The tree must be clean. `make dist COMMIT=WORKTREE` archives the working tree
# for a local check and writes "<HEAD>-dirty" to the archive COMMIT file.
# `make dist LABEL=beta-2026-12` names a release archive.
dist:
	@DIST_DIR="$(DIST_DIR)" LABEL="$(DIST_LABEL)" ./tools/dist.sh "$(DIST_COMMIT)"

clean-dist:
	rm -rf "$(DIST_DIR)"

# Build a worktree archive and check that the template compiles from it.
# This guards the archive layout and the collection imports.
check-dist: odin build-assetc
	@set -eu; \
	tmp="$$(mktemp -d)"; \
	trap 'rm -rf "$$tmp"' EXIT; \
	DIST_DIR="$$tmp/dist" ./tools/dist.sh WORKTREE >/dev/null; \
	archive="$$(sed -n 1p "$$tmp/dist/last")"; \
	commit="$$(sed -n 3p "$$tmp/dist/last")"; \
	unpack="$$tmp/unpack"; \
	mkdir -p "$$unpack"; \
	tar -xzf "$$tmp/dist/$$archive" -C "$$unpack"; \
	root="$$(find "$$unpack" -mindepth 1 -maxdepth 1 -type d)"; \
	collection="$$root"; \
	if [ "$(MSYS)" = "yes" ]; then \
		collection="$$(cygpath -m "$$root")"; \
	fi; \
	test -f "$$root/COMMIT"; \
	test -f "$$root/LICENSE"; \
	test -f "$$root/licenses/fluidr3_gm-license"; \
	test -f "$$root/licenses/roboto-license"; \
	test -f "$$root/engine/engine.odin"; \
	test -d "$$root/vendor/karl2d"; \
	test ! -e "$$root/vendor/karl2d/examples"; \
	test -f "$$root/vendor/karl2d/default_fonts/roboto.ttf"; \
	test -d "$$root/vendor/karl2d/build_web"; \
	test -d "$$root/vendor/karl2d/build_android"; \
	test -f "$$root/tools/setup-android.sh"; \
	test -f "$$root/tools/smoke/main.odin"; \
	test -d "$$root/tools/assetlib"; \
	test -f "$$root/game/_template/main_test.odin"; \
	test ! -e "$$root/game/examples"; \
	test ! -e "$$root/game/smoke_probe"; \
	grep -qx "$$commit" "$$root/COMMIT"; \
	./$(ASSETC_TOOL) check --pack "$$collection/game/_template/assets/pack"; \
	$(ODIN) check "$$collection/game/_template" -collection:robi2d="$$collection" \
		-define:KARL2D_RENDER_BACKEND=$(RENDER_BACKEND) \
		-define:KARL2D_AUDIO_BACKEND=$(AUDIO_BACKEND) \
		-no-threaded-checker -vet -strict-style -vet-tabs \
		-warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing \
		-vet-cast -vet-using-param $(ODIN_FLAGS); \
	$(ODIN) check "$$collection/game/_template/desktop" -collection:robi2d="$$collection" \
		-define:KARL2D_RENDER_BACKEND=$(RENDER_BACKEND) \
		-define:KARL2D_AUDIO_BACKEND=$(AUDIO_BACKEND) \
		-no-threaded-checker -vet -strict-style -vet-tabs \
		-warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing \
		-vet-cast -vet-using-param $(ODIN_FLAGS); \
	echo "check-dist: archive layout and template imports ok"

# Create a game outside the repo and build it headless. This checks the
# archive, the template, the lock, and the vendored build rules together.
check-game: odin
	@set -eu; \
	tmp="$$(mktemp -d)"; \
	trap 'rm -rf "$$tmp"' EXIT; \
	COMMIT=WORKTREE ODIN="$(ODIN)" ./tools/new_game.sh check_game "$$tmp/game"; \
	$(MAKE) -C "$$tmp/game" headless ODIN="$(ODIN)"; \
	$(MAKE) -C "$$tmp/game" assets ODIN="$(ODIN)" >/dev/null; \
	echo "check-game: a new game builds headless from the archive"

TARGET_FLAGS   := $(ODIN_TARGET_$(TARGET))
RENDER_BACKEND := $(RENDER_$(TARGET))
AUDIO_BACKEND  := $(AUDIO_$(TARGET))

# Android defaults to the arm64 ABI. Set ANDROID_ABIS=x86_64 for an x86_64
# emulator. ANDROID_ASSETS points at the checked-in pack when the game has one.
# ANDROID_ARGS takes extra build flags; android-run adds -run to install on a
# connected device.
ANDROID_ABIS   ?=
ANDROID_ASSETS ?= $(if $(wildcard $(GAME_DIR)/assets/pack),-assets:assets/pack)
ANDROID_ARGS   ?=

build: odin
ifeq ($(TARGET),web)
	# build_web spawns `odin` from PATH. The Windows Odin archive also ships
	# wasm-ld under <odin>/bin, so add both directories when they exist.
	@set -eu; \
	odin_root="$$($(ODIN) root 2>/dev/null || true)"; \
	if [ -n "$$odin_root" ]; then \
		if command -v cygpath >/dev/null 2>&1; then \
			odin_root="$$(cygpath -u "$$odin_root")"; \
		fi; \
		odin_dir="$$odin_root"; \
		if [ -x "$$odin_root/bin/wasm-ld$(EXE)" ]; then \
			PATH="$$odin_root/bin:$$PATH"; \
		fi; \
	else \
		odin_dir="$$(dirname "$(ODIN)")"; \
	fi; \
	command -v wasm-ld >/dev/null 2>&1 || { \
		echo "web build needs wasm-ld (LLVM lld)."; \
		echo "Arch: sudo pacman -S lld   Debian: sudo apt install lld   macOS: brew install lld"; \
		exit 1; \
	}; \
	trap 'rm -f build_web; rm -rf $(GAME_DIR)/bin $(GAME_DIR)/build' EXIT; \
	rm -rf bin/web; \
	PATH="$$odin_dir:$$PATH" $(ODIN) run vendor/karl2d/build_web -- \
		$(GAME_DIR) $(ROBI2D_FLAGS) -o:size; \
	mkdir -p bin; \
	cp -r $(GAME_DIR)/bin/web bin/web
else
	mkdir -p bin
	$(ODIN) build $(GAME_DIR) -out:$(GAME_BIN) $(TARGET_FLAGS) \
		-define:KARL2D_RENDER_BACKEND=$(RENDER_BACKEND) \
		-define:KARL2D_AUDIO_BACKEND=$(AUDIO_BACKEND) \
		$(if $(SDL3_LINK_FLAGS),-extra-linker-flags:"$(SDL3_LINK_FLAGS)") \
		$(ROBI2D_FLAGS) $(ODIN_FLAGS)
endif

run: build
ifeq ($(TARGET),web)
	@echo "bin/web is ready. Serve it with a static file server."
else
	./$(GAME_BIN) $(ARGS)
endif

# Build an APK with karl2d's build_android. It spawns `odin` from PATH, so add
# the Odin directory first, as the web target does. The tool writes into the
# game directory; copy the APK to bin/ and clean the rest.
android: odin
	@if [ "$(SDL3)" = "1" ]; then \
		echo "android does not use the SDL3 desktop wrapper; run make android SDL3=0" >&2; \
		exit 1; \
	fi
	@set -eu; \
	odin_root="$$($(ODIN) root 2>/dev/null || true)"; \
	if [ -n "$$odin_root" ]; then \
		if command -v cygpath >/dev/null 2>&1; then \
			odin_root="$$(cygpath -u "$$odin_root")"; \
		fi; \
		odin_dir="$$odin_root"; \
	else \
		odin_dir="$$(dirname "$(ODIN)")"; \
	fi; \
	trap 'rm -rf $(GAME_DIR)/bin/android $(GAME_DIR)/build/android' EXIT; \
	PATH="$$odin_dir:$$PATH" $(ODIN) run vendor/karl2d/build_android -- \
		$(GAME_DIR) $(ROBI2D_FLAGS) \
		$(if $(ANDROID_ABIS),-abis:$(ANDROID_ABIS)) \
		$(ANDROID_ASSETS) $(ANDROID_ARGS); \
	mkdir -p bin/android; \
	cp $(GAME_DIR)/bin/android/$(GAME).apk bin/android/$(GAME).apk; \
	echo "Wrote bin/android/$(GAME).apk"

android-run: ANDROID_ARGS += -run
android-run: android

# Captures the rendered window to a PNG after SCREENSHOT_FRAME frames. The
# window must be visible. The game reads --shot and --shot-frame.
screenshot: build
	@mkdir -p $(dir $(SHOT_PATH))
	./$(GAME_BIN) --shot "$(SHOT_PATH)" --shot-frame $(SCREENSHOT_FRAME) $(ARGS)
	@echo "Wrote $(SHOT_PATH)"

# Capture every example and one contact sheet. Needs a visible window.
SHOT_SCENES := Launcher:30 Bullet_Heaven:700 Auto_Chess:120 Trials:240 \
	Bunnymark:120 Factory:120 Rts:60 Colony:30 Four_X:30 \
	Platformer:700 Physics_Puzzle:300 Tower_Defense:600 Roguelike:120 \
	Stealth:300 Skeleton_Demo:90

shots: build
	@mkdir -p shots/examples
	@rm -f shots/examples/*.png
	@for entry in $(SHOT_SCENES); do \
		name="$${entry%%:*}"; frame="$${entry##*:}"; \
		echo "shots: $$name"; \
		./$(GAME_BIN) --example "$$name" --shot "shots/examples/$$name.png" \
			--shot-frame "$$frame" || exit 1; \
	done
	@if command -v magick >/dev/null 2>&1; then \
		files="$$(find shots/examples -maxdepth 1 -name '*.png' ! -name 'contact.png' | sort)"; \
		magick montage -label "%f" $$files -tile 3x -geometry 480x270+8+8 \
			shots/examples/contact.png; \
		echo "Wrote shots/examples/contact.png"; \
	fi

# Capture the shell panels on one scene.
shots-ui: build
	@mkdir -p shots/examples/ui
	./$(GAME_BIN) --example Bullet_Heaven --debug --shot shots/examples/ui/debug.png --shot-frame 120
	./$(GAME_BIN) --example Bullet_Heaven --settings --shot shots/examples/ui/settings.png --shot-frame 120
	./$(GAME_BIN) --example Bullet_Heaven --paused --shot shots/examples/ui/paused.png --shot-frame 120

# Runs without a window, GPU, or audio device. The loop stops after
# HEADLESS_FRAMES frames. Pair the nil platform with the nil backends.
build-headless: odin
	mkdir -p bin
	$(ODIN) build $(GAME_DIR) -out:$(GAME_HEADLESS) \
		-define:KARL2D_RENDER_BACKEND=nil \
		-define:KARL2D_AUDIO_BACKEND=nil \
		-define:KARL2D_PLATFORM=nil \
		-define:ROBI2D_HEADLESS_FRAMES=$(HEADLESS_FRAMES) \
		$(ROBI2D_FLAGS) $(ODIN_FLAGS)

headless: build-headless
	./$(GAME_HEADLESS) $(ARGS)

# Scripted play uses the nil platform and no frame cap. A scenario stops it.
build-play: odin
	mkdir -p bin
	$(ODIN) build game/$(GAME) -out:$(PLAY_BIN) \
		-define:KARL2D_RENDER_BACKEND=nil \
		-define:KARL2D_AUDIO_BACKEND=nil \
		-define:KARL2D_PLATFORM=nil $(ROBI2D_FLAGS) $(ODIN_FLAGS)

SCENARIO ?= trials_finish
CHECK_TRACE_TOOL := bin/check_trace$(EXE)

build-check-trace: odin
	mkdir -p bin
	$(ODIN) build tools/check_trace -out:$(CHECK_TRACE_TOOL)

play: build-play build-check-trace
	@mkdir -p shots/traces
	./$(PLAY_BIN) --scenario game/examples/scenarios/$(SCENARIO).json \
		--trace shots/traces/$(SCENARIO).jsonl
	./$(CHECK_TRACE_TOOL) shots/traces/$(SCENARIO).jsonl \
		game/examples/scenarios/$(SCENARIO).json

check-play: build-play build-check-trace
	@mkdir -p shots/traces
	@set -eu; \
	count=0; \
	while IFS= read -r scenario; do \
		name="$$(basename "$$scenario" .json)"; \
		echo "play: $$name"; \
		./$(PLAY_BIN) --scenario "$$scenario" --trace "shots/traces/$$name.jsonl" || exit 1; \
		./$(CHECK_TRACE_TOOL) "shots/traces/$$name.jsonl" "$$scenario" || exit 1; \
		count=$$((count + 1)); \
	done < <(find game/examples/scenarios -maxdepth 1 -name '*.json' -print | LC_ALL=C sort); \
	if [ "$$count" -eq 0 ]; then \
		echo "check-play: no scenarios under game/examples/scenarios" >&2; \
		exit 1; \
	fi; \
	echo "check-play: $$count scenarios ok"

# -disallow-do is left out because vendor/karl2d still uses `do`. The engine
# and game sources do not.
check: odin check-tests check-tools check-api-index check-template check-smoke-probe
	$(ODIN) check $(GAME_DIR) $(TARGET_FLAGS) \
		-define:KARL2D_RENDER_BACKEND=$(RENDER_BACKEND) \
		-define:KARL2D_AUDIO_BACKEND=$(AUDIO_BACKEND) \
		-no-threaded-checker -vet -strict-style -vet-tabs \
		-warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing \
		-vet-cast -vet-using-param $(ROBI2D_FLAGS) $(ODIN_FLAGS)

# The shared probe must keep compiling on the host so the platform smoke jobs
# cannot rot behind a stale game package.
check-smoke-probe: odin
	$(ODIN) check game/smoke_probe $(TARGET_FLAGS) \
		-define:KARL2D_RENDER_BACKEND=$(RENDER_BACKEND) \
		-define:KARL2D_AUDIO_BACKEND=$(AUDIO_BACKEND) \
		-no-threaded-checker -vet -strict-style -vet-tabs \
		-warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing \
		-vet-cast -vet-using-param $(ROBI2D_FLAGS) $(ODIN_FLAGS)

# Two asset packs, each with its own source and output folder under assets/.
# The examples pack also owns the music sources used by check-tracks and preview.
# make assets, check-assets, and check-assets-repro cover both packs.
PREVIEW_DIR ?= shots/assets
ASSET_PACKS := examples game_test
ASSET_SOURCE := assets/examples/source
ASSET_PACK := assets/examples/pack
GAME_TEST_ASSET_PACK := assets/game_test/pack
ASSET_PREVIEW_DIR := $(PREVIEW_DIR)

# assetc builds a pack from .vec.json sheets, .rig.json rigs, and audio.json.
ASSETC_TOOL := bin/assetc$(EXE)

# trackc builds, checks, and previews .song.json tracker sources.
TRACKC_TOOL := bin/trackc$(EXE)

# smoke runs the native, web, and Android runtime smoke checks.
SMOKE_TOOL := bin/smoke$(EXE)

# The example music uses FluidR3_GM from a system package. Set SOUNDFONT or
# ROBI2D_SOUNDFONT to another file. The flags fall back to the oscillator when
# the font is absent, so the gate works without it.
SOUNDFONT ?= $(shell if [ -n "$$ROBI2D_SOUNDFONT" ] && [ -f "$$ROBI2D_SOUNDFONT" ]; then echo "$$ROBI2D_SOUNDFONT"; else for path in /usr/share/soundfonts/FluidR3_GM.sf2 /usr/share/sounds/sf2/FluidR3_GM.sf2 "$$HOME/.local/share/soundfonts/FluidR3_GM.sf2"; do if [ -f "$$path" ]; then echo "$$path"; break; fi; done; fi)
SOUNDFONT_LICENSE ?= MIT
# A wildcard also matches a directory, so test for a regular file.
SOUNDFONT_PRESENT := $(shell test -f "$(SOUNDFONT)" && echo yes)
TRACK_SOUNDFONT_FLAGS := $(if $(SOUNDFONT_PRESENT),--soundfont $(SOUNDFONT),--fallback-osc)
CHECK_ASSET_SOUNDFONT_FLAGS := $(if $(SOUNDFONT_PRESENT),--soundfont $(SOUNDFONT),)

SOUNDFONT_HINT := install soundfont-fluid (Arch) or fluid-soundfont-gm (Debian), or set SOUNDFONT=<path>

build-assetc: odin
	mkdir -p bin
	$(ODIN) build tools/assetc -out:$(ASSETC_TOOL)

build-trackc: odin
	mkdir -p bin
	$(ODIN) build tools/trackc -out:$(TRACKC_TOOL)

build-smoke: odin
	mkdir -p bin
	$(ODIN) build tools/smoke -out:$(SMOKE_TOOL)

# Check every song source in sorted order. The loop stops on the first failure
# and prints that song's report, so the diagnostics name the bad file and field.
check-tracks: build-trackc
	@set -eu; \
	if [ -z "$(SOUNDFONT_PRESENT)" ]; then \
		echo "check-tracks: soundfont missing; checked the oscillator fallback"; \
	fi; \
	count=0; \
	while IFS= read -r song; do \
		if ! report="$$(./$(TRACKC_TOOL) check --song "$$song" $(TRACK_SOUNDFONT_FLAGS) 2>&1)"; then \
			printf '%s\n' "$$report" >&2; \
			exit 1; \
		fi; \
		count=$$((count + 1)); \
	done < <(find $(ASSET_SOURCE)/audio/music -maxdepth 1 -name '*.song.json' -print | LC_ALL=C sort); \
	if [ "$$count" -eq 0 ]; then \
		echo "check-tracks: no songs under $(ASSET_SOURCE)/audio/music" >&2; \
		exit 1; \
	fi; \
	echo "check-tracks: $$count songs ok"

# Build each pack into a staging directory beside it, check it, then swap it
# into place. Staging beside the pack keeps the final move a rename. A failed
# build or check leaves the old pack untouched. A failed swap restores the
# backup; if the restore also fails, the backup is kept beside the pack. Only
# the examples pack has audio, so only it gets the SoundFont build flags.
assets: build-assetc
	@if [ ! -f "$(SOUNDFONT)" ]; then \
		echo "soundfont missing: $(SOUNDFONT_HINT)" >&2; \
		exit 1; \
	fi
	@set -eu; \
	for pack_name in $(ASSET_PACKS); do ( \
		set -eu; \
		src="assets/$$pack_name/source"; \
		pack="assets/$$pack_name/pack"; \
		build_flags=(); \
		if [ "$$pack_name" = "examples" ]; then \
			build_flags=(--soundfont "$(SOUNDFONT)" --soundfont-license "$(SOUNDFONT_LICENSE)"); \
		fi; \
		tmp="$$(mktemp -d "$$(dirname "$$pack")/.asset_stage.XXXXXX")"; \
		backup="$$pack.backup"; \
		trap 'status=$$?; if [ ! -e "$$pack" ] && [ -e "$$backup" ]; then mv "$$backup" "$$pack" || true; fi; rm -rf "$$tmp"; exit $$status' EXIT; \
		stage="$$tmp/pack"; \
		if [ -e "$$backup" ]; then \
			echo "assetc: backup $$backup already exists; move it away first" >&2; \
			exit 1; \
		fi; \
		./$(ASSETC_TOOL) build --source "$$src" --out "$$stage" --root "$$pack" "$${build_flags[@]}"; \
		./$(ASSETC_TOOL) check --pack "$$stage" --soundfont "$(SOUNDFONT)"; \
		if [ -f "$$pack/README.md" ]; then \
			cp "$$pack/README.md" "$$stage/README.md"; \
		fi; \
		if [ -e "$$pack" ]; then \
			mv "$$pack" "$$backup"; \
		fi; \
		if mv "$$stage" "$$pack"; then \
			rm -rf "$$backup"; \
		else \
			move_status=$$?; \
			rm -rf "$$pack"; \
			if [ -e "$$backup" ]; then \
				if mv "$$backup" "$$pack"; then \
					echo "assetc: restored the old pack" >&2; \
				else \
					echo "assetc: restore failed; backup kept at $$backup" >&2; \
				fi; \
			fi; \
			exit $$move_status; \
		fi \
	); done

check-assets: build-assetc
	./$(ASSETC_TOOL) check --pack $(ASSET_PACK) $(CHECK_ASSET_SOUNDFONT_FLAGS)
	./$(ASSETC_TOOL) check --pack $(GAME_TEST_ASSET_PACK) $(CHECK_ASSET_SOUNDFONT_FLAGS)

# Build both packs into temp dirs and fail when a committed pack differs.
check-assets-repro: build-assetc
	@if [ ! -f "$(SOUNDFONT)" ]; then \
		echo "soundfont missing: $(SOUNDFONT_HINT)" >&2; \
		exit 1; \
	fi
	@set -eu; \
	for pack_name in $(ASSET_PACKS); do ( \
		set -eu; \
		src="assets/$$pack_name/source"; \
		pack="assets/$$pack_name/pack"; \
		build_flags=(); \
		if [ "$$pack_name" = "examples" ]; then \
			build_flags=(--soundfont "$(SOUNDFONT)" --soundfont-license "$(SOUNDFONT_LICENSE)"); \
		fi; \
		tmp="$$(mktemp -d)"; \
		trap 'rm -rf "$$tmp"' EXIT; \
		./$(ASSETC_TOOL) build --source "$$src" --out "$$tmp" --root "$$pack" "$${build_flags[@]}" >/dev/null; \
		./$(ASSETC_TOOL) check --pack "$$tmp" --soundfont "$(SOUNDFONT)" >/dev/null; \
		diff -r -x README.md -x report.json "$$pack" "$$tmp" \
	); done
	@echo "check-assets-repro: both packs match the source"

# Write a sprite contact sheet, rig pose sheets, waveform/spectrogram views, and
# one waveform and piano roll per song. Remove old previews first so a deleted
# track leaves no stale image.
preview: build-assetc build-trackc
	@if [ -z "$(ASSET_PREVIEW_DIR)" ]; then \
		echo "preview: PREVIEW_DIR is empty" >&2; \
		exit 1; \
	fi
	@if [ -d "$(ASSET_PREVIEW_DIR)" ]; then \
		resolved="$$(cd "$(ASSET_PREVIEW_DIR)" && pwd -P)"; \
		if [ "$$resolved" = "/" ]; then \
			echo "preview: refusing to clean $$resolved" >&2; \
			exit 1; \
		fi; \
		rm -rf "$(ASSET_PREVIEW_DIR)/audio" "$(ASSET_PREVIEW_DIR)/tracks"; \
		find "$(ASSET_PREVIEW_DIR)" -mindepth 1 -maxdepth 1 -type f \
			\( -name '*_poses.png' -o -name '*_strip.png' \) -delete; \
	fi
	./$(ASSETC_TOOL) preview --pack $(ASSET_PACK) --out $(ASSET_PREVIEW_DIR)
	@mkdir -p $(ASSET_PREVIEW_DIR)/game_test
	./$(ASSETC_TOOL) preview --pack $(GAME_TEST_ASSET_PACK) --out $(ASSET_PREVIEW_DIR)/game_test
	@set -eu; \
	while IFS= read -r song; do \
		./$(TRACKC_TOOL) preview --song "$$song" --out "$(ASSET_PREVIEW_DIR)/tracks" \
			$(TRACK_SOUNDFONT_FLAGS); \
	done < <(find $(ASSET_SOURCE)/audio/music -maxdepth 1 -name '*.song.json' -print | LC_ALL=C sort)

# docs/reference/api_index.md is generated from the engine package. A public API change
# must regenerate it in the same commit. Build the tool into bin/ so the repo
# root stays clean.
API_INDEX_TOOL := bin/generate_api_index$(EXE)
GENERATE_GAME_TOOL := bin/generate_game$(EXE)
GENERATE_ENTITY_TOOL := bin/generate_entity$(EXE)

api-index: odin
	mkdir -p bin
	$(ODIN) build tools/generate_api_index.odin -out:$(API_INDEX_TOOL) -file
	./$(API_INDEX_TOOL) -out:docs/reference/api_index.md

check-api-index: odin
	mkdir -p bin
	$(ODIN) build tools/generate_api_index.odin -out:$(API_INDEX_TOOL) -file
	./$(API_INDEX_TOOL) -check

# Optional precompile pass. It compiles each assets/shaders/<name>.vert with a
# matching .frag into assets/shaders/compiled/<name>.k2shader. Rebuild after a
# karl2d tag change, because the file format follows the shader compiler.
shaders: odin
	@mkdir -p "$(SHADER_OUTPUT_DIR)"
	@set -eu; \
	found=0; \
	for vertex in "$(SHADER_SOURCE_DIR)"/*.vert; do \
		test -e "$$vertex" || continue; \
		fragment="$${vertex%.vert}.frag"; \
		if test ! -f "$$fragment"; then \
			echo "shaders: missing $$fragment"; \
			exit 1; \
		fi; \
		name="$$(basename "$${vertex%.vert}")"; \
		$(ODIN) run vendor/karl2d/shader_compiler -- \
			"$$vertex" "$$fragment" -out:"$(SHADER_OUTPUT_DIR)/$$name.k2shader"; \
		found=1; \
	done; \
	if test "$$found" = 0; then \
		echo "shaders: no $(SHADER_SOURCE_DIR)/*.vert files"; \
	fi

# The starter template must keep compiling, so a copy of it works.
check-template: odin
	$(ODIN) check game/_template \
		-define:KARL2D_RENDER_BACKEND=$(RENDER_BACKEND) \
		-define:KARL2D_AUDIO_BACKEND=$(AUDIO_BACKEND) \
		-no-threaded-checker -vet -strict-style -vet-tabs \
		-warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing \
		-vet-cast -vet-using-param $(ROBI2D_FLAGS) $(ODIN_FLAGS)
	$(ODIN) check game/_template/desktop \
		-define:KARL2D_RENDER_BACKEND=$(RENDER_BACKEND) \
		-define:KARL2D_AUDIO_BACKEND=$(AUDIO_BACKEND) \
		-no-threaded-checker -vet -strict-style -vet-tabs \
		-warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing \
		-vet-cast -vet-using-param $(ROBI2D_FLAGS) $(ODIN_FLAGS)

# Copies game/_template to game/$(GAME). With OUT, it creates a game
# repository outside this one from the current engine archive; see
# tools/new_game.sh. It refuses to replace an existing game.
new: odin
	@if [ "$(GAME)" = "game_test" ] || [ "$(GAME)" = "examples" ]; then \
		echo "usage: make new GAME=my_game [OUT=<dir>]"; \
		echo "game_test and examples are built-in, not new games."; \
		exit 1; \
	fi
	@if [ -n "$(OUT)" ]; then \
		./tools/new_game.sh "$(GAME)" "$(OUT)"; \
	else \
		mkdir -p bin; \
		$(ODIN) build tools/generate_game.odin -out:$(GENERATE_GAME_TOOL) -file; \
		./$(GENERATE_GAME_TOOL) "$(GAME)"; \
	fi

# Generators. Pass the scene name or entity spec with ARGS.
scene: odin
	mkdir -p bin
	$(ODIN) build tools/generate_scene.odin -out:bin/generate_scene$(EXE) -file
	./bin/generate_scene$(EXE) $(ARGS)

entity: odin
	mkdir -p bin
	$(ODIN) build tools/generate_entity.odin -out:$(GENERATE_ENTITY_TOOL) -file
	./$(GENERATE_ENTITY_TOOL) $(ARGS)

# The integration tests are a separate package, so `odin check` on the game does
# not see them. This target keeps them under the same vet flags.
check-tests: odin
	$(ODIN) check tests/integration -no-entry-point \
		-define:KARL2D_PLATFORM=nil \
		-define:KARL2D_RENDER_BACKEND=nil \
		-define:KARL2D_AUDIO_BACKEND=nil \
		-no-threaded-checker -vet -strict-style -vet-tabs \
		-warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing \
		-vet-cast -vet-using-param $(ODIN_FLAGS)
	$(ODIN) check tests/audio_stream -no-entry-point \
		-define:KARL2D_PLATFORM=nil \
		-define:KARL2D_RENDER_BACKEND=nil \
		-define:KARL2D_AUDIO_BACKEND=nil \
		-no-threaded-checker -vet -strict-style -vet-tabs \
		-warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing \
		-vet-cast -vet-using-param $(ODIN_FLAGS)

# Standalone tools are not in the game package, so check them on their own.
check-tools: odin
	$(ODIN) check tools/generate_api_index.odin -file \
		-no-threaded-checker -vet -strict-style -vet-tabs \
		-warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing \
		-vet-cast -vet-using-param $(ODIN_FLAGS)
	$(ODIN) check tools/generate_scene.odin -file \
		-no-threaded-checker -vet -strict-style -vet-tabs \
		-warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing \
		-vet-cast -vet-using-param $(ODIN_FLAGS)
	$(ODIN) check tools/generate_game.odin -file \
		-no-threaded-checker -vet -strict-style -vet-tabs \
		-warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing \
		-vet-cast -vet-using-param $(ODIN_FLAGS)
	$(ODIN) check tools/generate_entity.odin -file \
		-no-threaded-checker -vet -strict-style -vet-tabs \
		-warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing \
		-vet-cast -vet-using-param $(ODIN_FLAGS)
	$(ODIN) check tools/check_trace \
		-no-threaded-checker -vet -strict-style -vet-tabs \
		-warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing \
		-vet-cast -vet-using-param $(ODIN_FLAGS)
	$(ODIN) check tools/assetlib -no-entry-point \
		-no-threaded-checker -vet -strict-style -vet-tabs \
		-warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing \
		-vet-cast -vet-using-param $(ODIN_FLAGS)
	$(ODIN) check tools/assetc \
		-no-threaded-checker -vet -strict-style -vet-tabs \
		-warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing \
		-vet-cast -vet-using-param $(ODIN_FLAGS)
	$(ODIN) check tools/trackc \
		-no-threaded-checker -vet -strict-style -vet-tabs \
		-warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing \
		-vet-cast -vet-using-param $(ODIN_FLAGS)
	$(ODIN) check tools/smoke \
		-no-threaded-checker -vet -strict-style -vet-tabs \
		-warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing \
		-vet-cast -vet-using-param $(ODIN_FLAGS)
	$(ODIN) check tests/fake_ffmpeg.odin -file \
		-no-threaded-checker -vet -strict-style -vet-tabs \
		-warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing \
		-vet-cast -vet-using-param $(ODIN_FLAGS)
	$(ODIN) check tests/fake_adb.odin -file \
		-no-threaded-checker -vet -strict-style -vet-tabs \
		-warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing \
		-vet-cast -vet-using-param $(ODIN_FLAGS)

test: test-unit test-integration test-audio test-tools
ifeq ($(SDL3),1)
test: check test-sdl3
endif

test-sdl3: odin
	mkdir -p bin
	$(ODIN) test engine_sdl3 -out:bin/test_sdl3 $(ODIN_FLAGS) \
		$(if $(SDL3_LINK_FLAGS),-extra-linker-flags:"$(SDL3_LINK_FLAGS)")

test-unit: odin
	mkdir -p bin
	$(ODIN) test engine -out:bin/test_unit $(ODIN_FLAGS)

# Integration shares the k2_fake global state across tests, so it is pinned to a
# single test thread. Unit stays parallel.
test-integration: odin
	mkdir -p bin
	$(ODIN) test tests/integration -out:bin/test_integration \
		-define:KARL2D_PLATFORM=nil \
		-define:KARL2D_RENDER_BACKEND=nil \
		-define:KARL2D_AUDIO_BACKEND=nil \
		$(ODIN_FLAGS) -define:ODIN_TEST_THREADS=1

# The audio decode test initializes karl2d with the nil platform and the nil
# audio backend, so it needs no display and no sound device.
test-audio: odin
	mkdir -p bin
	$(ODIN) test tests/audio_stream -out:bin/test_audio_stream \
		-define:KARL2D_PLATFORM=nil \
		-define:KARL2D_RENDER_BACKEND=nil \
		-define:KARL2D_AUDIO_BACKEND=nil \
		$(ODIN_FLAGS)

# The standalone tool packages have tests. Keep them in the gate with the
# engine unit tests. Three trackc tests set the process-global
# ROBI2D_SOUNDFONT, so trackc runs on one test thread.
#
# The assetlib OGG tests call an external encoder. build-fake-ffmpeg supplies
# one binary per mode: copy a fixture, fail, or write junk. The tests run the
# binaries directly, so they keep the process boundary and run on every
# platform without copying an executable.
FAKE_FFMPEG_MODES := ok fail garbage

build-fake-ffmpeg: odin
	mkdir -p bin
	@for mode in $(FAKE_FFMPEG_MODES); do \
		$(ODIN) build tests/fake_ffmpeg.odin -out:bin/fake_ffmpeg_$$mode$(EXE) -file || exit 1; \
	done

build-fake-adb: odin
	mkdir -p bin
	$(ODIN) build tests/fake_adb.odin -out:bin/fake_adb$(EXE) -file

test-tools: odin build-fake-ffmpeg build-fake-adb
	mkdir -p bin
	ROBI2D_FAKE_FFMPEG_DIR="$(WIN_CURDIR)/bin" \
		$(ODIN) test tools/assetlib -out:bin/test_assetlib $(ODIN_FLAGS)
	$(ODIN) test tools/assetc -out:bin/test_assetc $(ODIN_FLAGS)
	$(ODIN) test tools/trackc -out:bin/test_trackc $(ODIN_FLAGS) -define:ODIN_TEST_THREADS=1
	$(ODIN) test tools/check_trace -out:bin/test_check_trace $(ODIN_FLAGS)
	ROBI2D_FAKE_ADB="$(WIN_CURDIR)/bin/fake_adb$(EXE)" \
		$(ODIN) test tools/smoke -out:bin/test_smoke $(ODIN_FLAGS) -define:ODIN_TEST_THREADS=1

# Runs @(test) procs in game/$(GAME). The game package may have a main proc;
# the Odin test runner supplies its own entry point.
test-game: odin
	mkdir -p bin
	$(ODIN) test game/$(GAME) -out:bin/test_$(GAME) $(ROBI2D_FLAGS) $(ODIN_FLAGS)

# Debug build, then SIGINT after 5 seconds so the normal shutdown path runs and
# reports leaks. Needs a display and an audio device, so `make check` leaves it
# out.
check-leaks:
	tools/check-leaks.sh

fmt: ols
	$(ODINFMT) -path:game/ -w
	$(ODINFMT) -path:engine/ -w
	$(ODINFMT) -path:engine_runtime/ -w
	$(ODINFMT) -path:engine_sdl3/ -w
	$(ODINFMT) -path:tests/ -w
	$(ODINFMT) -path:tools/ -w

# Formatting check without writing. odinfmt prints the formatted file, so cmp
# reports any file that would change.
check-fmt: ols
	@status=0; \
	for file in $$(find game engine engine_runtime engine_sdl3 tests tools -name '*.odin' -not -path '*/build/*' | sort); do \
		if ! $(ODINFMT) -path:$$file | cmp -s - $$file; then \
			echo "check-fmt: $$file needs formatting"; \
			status=1; \
		fi; \
	done; \
	exit $$status

# The fast local gate. Run it before you commit.
gate: check check-fmt test test-game check-assets check-tracks check-dist check-game

# CI runs the full gate plus the native and web smoke checks and the native
# examples build. Linux needs a display for check-native, for example under
# xvfb-run. Set CI_NATIVE_SMOKE=0 when the runner cannot open a GL context.
CI_NATIVE_SMOKE ?= 1
CI_TARGETS := gate headless check-web build
ifeq ($(CI_NATIVE_SMOKE),1)
  CI_TARGETS += check-native
else
  CI_TARGETS += build-smoke-native
endif

ci: $(CI_TARGETS)

# Build the shared probe for web and render it in a headless browser.
check-web: build-smoke
	$(MAKE) build TARGET=web GAME=smoke_probe ODIN="$(ODIN)"
	./$(SMOKE_TOOL) web --dir bin/web

# Build the shared probe for the host without opening a window.
build-smoke-native: odin
	$(MAKE) build GAME=smoke_probe TARGET=native ODIN="$(ODIN)"

# Build and run the shared probe through its real window, renderer, and audio
# path. This opens a window.
check-native: build-smoke build-smoke-native
	./$(SMOKE_TOOL) native --binary bin/smoke_probe$(EXE)

# Run the shared probe on a connected Android device or emulator. Build the
# APK first with `make android GAME=smoke_probe`.
check-android: build-smoke
	./$(SMOKE_TOOL) android --apk bin/android/smoke_probe.apk

clean:
	rm -rf bin/
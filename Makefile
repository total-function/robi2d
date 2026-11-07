SHELL := /bin/bash

GAME       ?= examples
TARGET     ?= native
ODIN_FLAGS ?=
ARGS       ?=
SDL3       ?= 0
HEADLESS_FRAMES ?= 120
SCREENSHOT_FRAME ?= 60
SHOT_PATH ?= shots/$(GAME).png

# Toolchain versions default to the pins in tools/setup-odin.sh; override to bump.
ODIN_VERSION ?=
OLS_VERSION  ?=

# Locally downloaded toolchains (see tools/setup-odin.sh)
TOOLS_DIR ?= $(CURDIR)/.tools
ODIN_HOME ?= $(TOOLS_DIR)/odin
OLS_HOME  ?= $(TOOLS_DIR)/ols

# Prefer an Odin/odinfmt already on PATH; otherwise fall back to the local copy.
ODIN    ?= $(shell command -v odin 2>/dev/null || echo $(ODIN_HOME)/odin)
ODINFMT ?= $(shell command -v odinfmt 2>/dev/null || echo $(OLS_HOME)/odinfmt)

GAME_DIR   := game/$(GAME)
GAME_BIN   := bin/$(GAME)

# SDL3=1 builds the desktop wrapper inside the game, which adds SDL3 gamepad
# and clipboard support. The default build and tests stay SDL3-free.
ifeq ($(SDL3),1)
  GAME_DIR        := game/$(GAME)/desktop
  GAME_BIN        := bin/$(GAME)_desktop
  SDL3_LINK_FLAGS := $(shell pkg-config --libs sdl3 2>/dev/null)
endif

UNAME_S := $(shell uname -s)
ifeq ($(UNAME_S),Linux)
  RENDER_native := gl
  AUDIO_native  := alsa
else ifeq ($(UNAME_S),Darwin)
  RENDER_native := gl
  AUDIO_native  := core_audio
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

.PHONY: all build run headless check check-tests check-tools check-api-index check-template test test-unit test-integration check-leaks test-sdl3 test-game screenshot fmt clean debug release odin ols api-index new assets check-assets check-assets-repro preview

all: run

debug: ODIN_FLAGS += -debug -o:none
debug: run

release: ODIN_FLAGS += -o:aggressive
release: run

# Download the local toolchains on first use; skipped when already available.
odin:
	@tools/setup-odin.sh --odin-only $(if $(ODIN_VERSION),--version "$(ODIN_VERSION)") --dir "$(TOOLS_DIR)"

ols:
	@tools/setup-odin.sh --ols-only $(if $(OLS_VERSION),--ols-version "$(OLS_VERSION)") --dir "$(TOOLS_DIR)"

TARGET_FLAGS   := $(ODIN_TARGET_$(TARGET))
RENDER_BACKEND := $(RENDER_$(TARGET))
AUDIO_BACKEND  := $(AUDIO_$(TARGET))

build: odin
ifeq ($(TARGET),web)
	@command -v wasm-ld >/dev/null 2>&1 || { \
		echo "web build needs wasm-ld (LLVM lld)."; \
		echo "Arch: sudo pacman -S lld   Debian: sudo apt install lld   macOS: brew install llvm"; \
		exit 1; \
	}
	# build_web spawns `odin` from PATH, so add the directory of $(ODIN).
	PATH="$(dir $(ODIN)):$$PATH" $(ODIN) run vendor/karl2d/build_web -- $(GAME_DIR) -o:size
	mkdir -p bin
	rm -rf bin/web
	cp -r $(GAME_DIR)/bin/web bin/web
else
	mkdir -p bin
	$(ODIN) build $(GAME_DIR) -out:$(GAME_BIN) $(TARGET_FLAGS) \
		-define:KARL2D_RENDER_BACKEND=$(RENDER_BACKEND) \
		-define:KARL2D_AUDIO_BACKEND=$(AUDIO_BACKEND) \
		$(if $(SDL3_LINK_FLAGS),-extra-linker-flags:"$(SDL3_LINK_FLAGS)") $(ODIN_FLAGS)
endif

run: build
ifeq ($(TARGET),web)
	python3 -m http.server -d bin/web
else
	./$(GAME_BIN) $(ARGS)
endif

# Captures the rendered window to a PNG after SCREENSHOT_FRAME frames. The
# window must be visible. The game reads --shot and --shot-frame.
screenshot: build
	@mkdir -p $(dir $(SHOT_PATH))
	./$(GAME_BIN) --shot "$(SHOT_PATH)" --shot-frame $(SCREENSHOT_FRAME) $(ARGS)
	@echo "Wrote $(SHOT_PATH)"

# Runs without a window, GPU, or audio device. The loop stops after
# HEADLESS_FRAMES frames. Pair the null platform with the nil backends.
headless: odin
	mkdir -p bin
	$(ODIN) build $(GAME_DIR) -out:$(GAME_BIN)_headless \
		-define:KARL2D_RENDER_BACKEND=nil \
		-define:KARL2D_AUDIO_BACKEND=nil \
		-define:KARL2D_PLATFORM=null \
		-define:ROBI2D_HEADLESS_FRAMES=$(HEADLESS_FRAMES) $(ODIN_FLAGS)
	./$(GAME_BIN)_headless $(ARGS)

# -disallow-do is left out because vendor/karl2d still uses `do`. The engine
# and game sources do not.
check: odin check-tests check-tools check-api-index check-template
	$(ODIN) check $(GAME_DIR) $(TARGET_FLAGS) \
		-define:KARL2D_RENDER_BACKEND=$(RENDER_BACKEND) \
		-define:KARL2D_AUDIO_BACKEND=$(AUDIO_BACKEND) \
		-no-threaded-checker -vet -strict-style -vet-tabs \
		-warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing \
		-vet-cast -vet-using-param $(ODIN_FLAGS)

# The examples asset pack is generated and validated by Python scripts. The
# validator needs ImageMagick and ffprobe, so it is a separate gate target.
# Preview images go to shots/, which is already ignored by git.
ASSET_GENERATE := tools/assets/generate_assets.py
ASSET_VALIDATE := tools/assets/validate_assets.py
PREVIEW_DIR ?= shots/assets

assets:
	python3 $(ASSET_GENERATE)
	python3 $(ASSET_VALIDATE)

check-assets:
	python3 $(ASSET_VALIDATE)

# Regenerate into a temp dir and fail when the committed pack differs.
check-assets-repro:
	@tmp="$$(mktemp -d)"; \
	python3 $(ASSET_GENERATE) --out "$$tmp" >/dev/null || { rm -rf "$$tmp"; exit 1; }; \
	diff -r -x README.md -x .DS_Store assets/examples "$$tmp" || { rm -rf "$$tmp"; exit 1; }; \
	rm -rf "$$tmp"
	@echo "check-assets-repro: pack matches the generator"

# Write a sprite contact sheet and waveform/spectrogram views for review.
preview:
	python3 $(ASSET_GENERATE) --preview $(PREVIEW_DIR)

# docs/reference/api_index.md is generated from the engine package. A public API change
# must regenerate it in the same commit. Build the tool into bin/ so the repo
# root stays clean.
API_INDEX_TOOL := bin/generate_api_index
GENERATE_GAME_TOOL := bin/generate_game
GENERATE_ENTITY_TOOL := bin/generate_entity

api-index: odin
	mkdir -p bin
	$(ODIN) build tools/generate_api_index.odin -out:$(API_INDEX_TOOL) -file
	./$(API_INDEX_TOOL) -out:docs/reference/api_index.md

check-api-index: odin
	mkdir -p bin
	$(ODIN) build tools/generate_api_index.odin -out:$(API_INDEX_TOOL) -file
	./$(API_INDEX_TOOL) -check

# The starter template must keep compiling, so a copy of it works.
check-template: odin
	$(ODIN) check game/_template \
		-define:KARL2D_RENDER_BACKEND=$(RENDER_BACKEND) \
		-define:KARL2D_AUDIO_BACKEND=$(AUDIO_BACKEND) \
		-no-threaded-checker -vet -strict-style -vet-tabs \
		-warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing \
		-vet-cast -vet-using-param $(ODIN_FLAGS)
	$(ODIN) check game/_template/desktop \
		-define:KARL2D_RENDER_BACKEND=$(RENDER_BACKEND) \
		-define:KARL2D_AUDIO_BACKEND=$(AUDIO_BACKEND) \
		-no-threaded-checker -vet -strict-style -vet-tabs \
		-warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing \
		-vet-cast -vet-using-param $(ODIN_FLAGS)

# Copies game/_template to game/$(GAME) with tools/generate_game.odin. It
# refuses to replace an existing game.
new: odin
	@if [ "$(GAME)" = "game_test" ] || [ "$(GAME)" = "examples" ]; then \
		echo "usage: make new GAME=my_game"; \
		echo "game_test and examples are built-in, not new games."; \
		exit 1; \
	fi
	mkdir -p bin
	$(ODIN) build tools/generate_game.odin -out:$(GENERATE_GAME_TOOL) -file
	./$(GENERATE_GAME_TOOL) "$(GAME)"

# The integration tests are a separate package, so `odin check` on the game does
# not see them. This target keeps them under the same vet flags.
check-tests: odin
	$(ODIN) check tests/integration -no-entry-point \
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

test: test-unit test-integration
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
	$(ODIN) test tests/integration -out:bin/test_integration $(ODIN_FLAGS) -define:ODIN_TEST_THREADS=1

# Runs @(test) procs in game/$(GAME). The game package may have a main proc;
# the Odin test runner supplies its own entry point.
test-game: odin
	mkdir -p bin
	$(ODIN) test game/$(GAME) -out:bin/test_$(GAME) $(ODIN_FLAGS)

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

clean:
	rm -rf bin/
# Shared build rules for a game that vendors Robi2D.
#
# The game Makefile sets ROBI2D_DIR and includes this file:
#
#   ROBI2D_DIR ?= vendor/robi2d
#   include $(ROBI2D_DIR)/tools/game.mk
#
# Every target that compiles game code passes -collection:robi2d, so the game
# source imports "robi2d:engine" in both this repository and in the engine
# repository.
#
# Targets:
#   vendor tools build run debug release test check headless web assets
#   check-assets screenshot update version doctor clean

SHELL := /bin/bash

.DEFAULT_GOAL := build

ROBI2D_DIR ?= vendor/robi2d
GAME_DIR   ?= .
GAME_NAME  ?= $(notdir $(CURDIR))
BIN_DIR    ?= bin
GAME_BIN   ?= $(BIN_DIR)/$(GAME_NAME)

LOCK        ?= robi2d.lock
LOCK_ODIN   := $(shell sed -n 's/^odin[[:space:]]*=[[:space:]]*//p' $(LOCK) 2>/dev/null)
LOCK_COMMIT := $(shell sed -n 's/^commit[[:space:]]*=[[:space:]]*//p' $(LOCK) 2>/dev/null)

ROBI2D_FLAGS := -collection:robi2d=$(abspath $(ROBI2D_DIR))

# Prefer the compiler downloaded for the lock, then one on PATH.
ODIN_LOCAL := $(CURDIR)/.tools/odin/odin
ODIN ?= $(shell if [ -x "$(ODIN_LOCAL)" ]; then echo "$(ODIN_LOCAL)"; elif command -v odin >/dev/null 2>&1; then command -v odin; else echo "$(ODIN_LOCAL)"; fi)

ODIN_FLAGS ?=
ARGS ?=
COMMIT ?= HEAD
HEADLESS_FRAMES ?= 120
SCREENSHOT_FRAME ?= 60
SHOT_PATH ?= shots/$(GAME_NAME).png
SDL3 ?= 0
TARGET ?= native

ASSET_SOURCE ?= assets/source
ASSET_PACK ?= assets/pack
ASSETC ?= $(BIN_DIR)/assetc
TRACKC ?= $(BIN_DIR)/trackc
ASSET_BUILD_FLAGS ?=
ASSET_CHECK_FLAGS ?=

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

TARGET_FLAGS   := $(ODIN_TARGET_$(TARGET))
RENDER_BACKEND := $(RENDER_$(TARGET))
AUDIO_BACKEND  := $(AUDIO_$(TARGET))

ifeq ($(SDL3),1)
  GAME_DIR        := $(GAME_DIR)/desktop
  GAME_BIN        := $(BIN_DIR)/$(GAME_NAME)_desktop
  SDL3_LINK_FLAGS := $(shell pkg-config --libs sdl3 2>/dev/null)
endif

SDL3_FLAGS := $(if $(SDL3_LINK_FLAGS),-extra-linker-flags:"$(SDL3_LINK_FLAGS)")

.PHONY: vendor odin tools build run debug release test check headless web assets check-assets screenshot update version doctor clean

# Fetch the engine archive named by the lock.
vendor:
	@./tools/robi2d.sh fetch

# Install the compiler pin from the lock unless one is already usable.
odin: vendor
	@if [ -x "$(ODIN)" ]; then \
		echo "robi2d: using $(ODIN)"; \
	else \
		"$(ROBI2D_DIR)/tools/setup-odin.sh" --odin-only \
			$(if $(LOCK_ODIN),--version "$(LOCK_ODIN)") --dir "$(CURDIR)/.tools"; \
	fi

# Build the asset and trace tools from the vendored engine.
tools: vendor odin
	@mkdir -p $(BIN_DIR)
	$(ODIN) build $(ROBI2D_DIR)/tools/assetc -out:$(ASSETC) $(ODIN_FLAGS)
	$(ODIN) build $(ROBI2D_DIR)/tools/trackc -out:$(TRACKC) $(ODIN_FLAGS)
	$(ODIN) build $(ROBI2D_DIR)/tools/check_trace -out:$(BIN_DIR)/check_trace $(ODIN_FLAGS)

ifeq ($(TARGET),web)
build: web
else
build: vendor odin
	@mkdir -p $(BIN_DIR)
	$(ODIN) build $(GAME_DIR) -out:$(GAME_BIN) $(TARGET_FLAGS) \
		-define:KARL2D_RENDER_BACKEND=$(RENDER_BACKEND) \
		-define:KARL2D_AUDIO_BACKEND=$(AUDIO_BACKEND) \
		$(SDL3_FLAGS) $(ROBI2D_FLAGS) $(ODIN_FLAGS)
endif

run: build
	./$(GAME_BIN) $(ARGS)

debug: ODIN_FLAGS += -debug -o:none
debug: build

release: ODIN_FLAGS += -o:speed
release: build

test: vendor odin
	@mkdir -p $(BIN_DIR)
	$(ODIN) test $(GAME_DIR) -out:$(BIN_DIR)/test_$(GAME_NAME) $(ROBI2D_FLAGS) $(ODIN_FLAGS)

check: vendor odin
	$(ODIN) check $(GAME_DIR) $(TARGET_FLAGS) \
		-define:KARL2D_RENDER_BACKEND=$(RENDER_BACKEND) \
		-define:KARL2D_AUDIO_BACKEND=$(AUDIO_BACKEND) \
		-no-threaded-checker -vet -strict-style -vet-tabs \
		-warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing \
		-vet-cast -vet-using-param $(ROBI2D_FLAGS) $(ODIN_FLAGS)

headless: vendor odin
	@mkdir -p $(BIN_DIR)
	$(ODIN) build $(GAME_DIR) -out:$(BIN_DIR)/$(GAME_NAME)_headless \
		-define:KARL2D_RENDER_BACKEND=nil \
		-define:KARL2D_AUDIO_BACKEND=nil \
		-define:KARL2D_PLATFORM=null \
		-define:ROBI2D_HEADLESS_FRAMES=$(HEADLESS_FRAMES) \
		$(ROBI2D_FLAGS) $(ODIN_FLAGS)
	./$(BIN_DIR)/$(GAME_NAME)_headless $(ARGS)

web: vendor odin
	@command -v wasm-ld >/dev/null 2>&1 || { \
		echo "web build needs wasm-ld (LLVM lld)."; \
		echo "Arch: sudo pacman -S lld   Debian: sudo apt install lld   macOS: brew install llvm"; \
		exit 1; \
	}
	@set -eu; \
	trap 'rm -rf build $(GAME_DIR)/bin/web' EXIT; \
	rm -rf web; \
	PATH="$(dir $(ODIN)):$$PATH" $(ODIN) run $(ROBI2D_DIR)/vendor/karl2d/build_web -- \
		$(GAME_DIR) $(ROBI2D_FLAGS) -o:size; \
	mkdir -p web; \
	cp -r $(GAME_DIR)/bin/web/. web/
	@echo "web: serve web/ with a static file server"

assets: tools
	$(ASSETC) build --source $(ASSET_SOURCE) --out $(ASSET_PACK) --root $(ASSET_PACK) $(ASSET_BUILD_FLAGS)
	$(ASSETC) check --pack $(ASSET_PACK) $(ASSET_CHECK_FLAGS)

check-assets: tools
	$(ASSETC) check --pack $(ASSET_PACK) $(ASSET_CHECK_FLAGS)

screenshot: build
	@mkdir -p $(dir $(SHOT_PATH))
	./$(GAME_BIN) --shot "$(SHOT_PATH)" --shot-frame $(SCREENSHOT_FRAME) $(ARGS)

update:
	@./tools/robi2d.sh update "$(COMMIT)"
	@$(MAKE) --no-print-directory tools
	@$(MAKE) --no-print-directory check

version:
	@./tools/robi2d.sh version

doctor: vendor
	@echo "robi2d: $$(cat $(ROBI2D_DIR)/COMMIT 2>/dev/null || echo unknown)"
	@./tools/robi2d.sh verify
	@if [ -x "$(ODIN)" ]; then \
		installed="$$($(ODIN) version 2>/dev/null)"; \
		echo "odin: $$installed"; \
		echo "odin lock: $(LOCK_ODIN)"; \
		installed_month="$$(printf '%s' "$$installed" | sed -n 's/.*\(dev-[0-9][0-9]*-[0-9][0-9]*\).*/\1/p')"; \
		lock_month="$$(printf '%s' "$(LOCK_ODIN)" | sed -n 's/.*\(dev-[0-9][0-9]*-[0-9][0-9]*\).*/\1/p')"; \
		if [ -n "$$lock_month" ] && [ "$$installed_month" != "$$lock_month" ]; then \
			echo "doctor: the compiler differs from the lock; run make odin"; \
		fi; \
	else \
		echo "odin: missing; run make odin"; \
	fi
	@command -v curl >/dev/null 2>&1 || echo "doctor: install curl"
	@command -v tar >/dev/null 2>&1 || echo "doctor: install tar"
	@command -v sha256sum >/dev/null 2>&1 || command -v shasum >/dev/null 2>&1 || \
		echo "doctor: install sha256sum or shasum"
	@command -v pkg-config >/dev/null 2>&1 || echo "doctor: pkg-config is optional, needed for SDL3"

clean:
	rm -rf $(BIN_DIR) build web

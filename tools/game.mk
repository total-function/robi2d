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
  ifneq ($(wildcard $(ROBI2D_DIR)),)
    ROBI2D_ABS := $(shell cd $(ROBI2D_DIR) && pwd -W)
  else
    ROBI2D_ABS := $(abspath $(ROBI2D_DIR))
  endif
else
  EXE :=
  ROBI2D_ABS := $(abspath $(ROBI2D_DIR))
endif

GAME_BIN   ?= $(BIN_DIR)/$(GAME_NAME)$(EXE)

LOCK        ?= robi2d.lock
LOCK_ODIN   := $(shell sed -n 's/^odin[[:space:]]*=[[:space:]]*//p' $(LOCK) 2>/dev/null)
LOCK_COMMIT := $(shell sed -n 's/^commit[[:space:]]*=[[:space:]]*//p' $(LOCK) 2>/dev/null)

ROBI2D_FLAGS := -collection:robi2d=$(ROBI2D_ABS)

# Prefer the compiler downloaded for the lock, then one on PATH.
ODIN_LOCAL := $(WIN_CURDIR)/.tools/odin/odin$(EXE)
ODIN ?= $(shell if [ -x "$(ODIN_LOCAL)" ]; then echo "$(ODIN_LOCAL)"; elif command -v odin >/dev/null 2>&1; then command -v odin; else echo "$(ODIN_LOCAL)"; fi)

ODIN_FLAGS ?=
ARGS ?=
COMMIT ?= HEAD
HEADLESS_FRAMES ?= 120
SCREENSHOT_FRAME ?= 60
SHOT_PATH ?= shots/$(GAME_NAME).png
SDL3 ?= 0
TARGET ?= native

ifeq ($(TARGET),android)
  $(error use `make android`, not TARGET=android)
endif

ASSET_SOURCE ?= assets/source
ASSET_PACK ?= assets/pack
ASSETC ?= $(BIN_DIR)/assetc$(EXE)
TRACKC ?= $(BIN_DIR)/trackc$(EXE)
ASSET_BUILD_FLAGS ?=
ASSET_CHECK_FLAGS ?=

# Android defaults to the arm64 ABI. Set ANDROID_ABIS=x86_64 for an x86_64
# emulator. ANDROID_ASSETS defaults to the checked-in pack; set it empty when
# the game has no pack. ANDROID_ARGS takes extra build flags; android-run adds
# -run to install on a connected device.
ANDROID_ABIS   ?=
ANDROID_ASSETS ?= -assets:$(ASSET_PACK)
ANDROID_ARGS   ?=
ANDROID_APK_NAME := $(notdir $(WIN_CURDIR))

ifeq ($(UNAME_S),Linux)
  RENDER_native := gl
  AUDIO_native  := alsa
else ifeq ($(UNAME_S),Darwin)
  RENDER_native := gl
  AUDIO_native  := core_audio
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

TARGET_FLAGS   := $(ODIN_TARGET_$(TARGET))
RENDER_BACKEND := $(RENDER_$(TARGET))
AUDIO_BACKEND  := $(AUDIO_$(TARGET))

ifeq ($(SDL3),1)
  GAME_DIR        := $(GAME_DIR)/desktop
  GAME_BIN        := $(BIN_DIR)/$(GAME_NAME)_desktop$(EXE)
  SDL3_LINK_FLAGS := $(shell pkg-config --libs sdl3 2>/dev/null)
endif

SDL3_FLAGS := $(if $(SDL3_LINK_FLAGS),-extra-linker-flags:"$(SDL3_LINK_FLAGS)")

.PHONY: vendor odin tools build run debug release test check headless web assets check-assets screenshot update version doctor clean android android-run

# Fetch the engine archive named by the lock.
vendor:
	@./tools/robi2d.sh fetch

# Install the compiler pin from the lock unless one is already usable.
odin: vendor
	@if [ -x "$(ODIN)" ]; then \
		echo "robi2d: using $(ODIN)"; \
	else \
		"$(ROBI2D_DIR)/tools/setup-odin.sh" --odin-only \
			$(if $(LOCK_ODIN),--version "$(LOCK_ODIN)") --dir "$(WIN_CURDIR)/.tools"; \
	fi

# Build the asset and trace tools from the vendored engine.
tools: vendor odin
	@mkdir -p $(BIN_DIR)
	$(ODIN) build $(ROBI2D_DIR)/tools/assetc -out:$(ASSETC) $(ODIN_FLAGS)
	$(ODIN) build $(ROBI2D_DIR)/tools/trackc -out:$(TRACKC) $(ODIN_FLAGS)
	$(ODIN) build $(ROBI2D_DIR)/tools/check_trace -out:$(BIN_DIR)/check_trace$(EXE) $(ODIN_FLAGS)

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
	$(ODIN) test $(GAME_DIR) -out:$(BIN_DIR)/test_$(GAME_NAME)$(EXE) $(ROBI2D_FLAGS) $(ODIN_FLAGS)

check: vendor odin
	$(ODIN) check $(GAME_DIR) $(TARGET_FLAGS) \
		-define:KARL2D_RENDER_BACKEND=$(RENDER_BACKEND) \
		-define:KARL2D_AUDIO_BACKEND=$(AUDIO_BACKEND) \
		-no-threaded-checker -vet -strict-style -vet-tabs \
		-warnings-as-errors -vet-style -vet-shadowing -vet-when-shadowing \
		-vet-cast -vet-using-param $(ROBI2D_FLAGS) $(ODIN_FLAGS)

headless: vendor odin
	@mkdir -p $(BIN_DIR)
	$(ODIN) build $(GAME_DIR) -out:$(BIN_DIR)/$(GAME_NAME)_headless$(EXE) \
		-define:KARL2D_RENDER_BACKEND=nil \
		-define:KARL2D_AUDIO_BACKEND=nil \
		-define:KARL2D_PLATFORM=nil \
		-define:ROBI2D_HEADLESS_FRAMES=$(HEADLESS_FRAMES) \
		$(ROBI2D_FLAGS) $(ODIN_FLAGS)
	./$(BIN_DIR)/$(GAME_NAME)_headless$(EXE) $(ARGS)

web: vendor odin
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
		echo "Arch: sudo pacman -S lld   Debian: sudo apt install lld   macOS: brew install llvm"; \
		exit 1; \
	}; \
	trap 'rm -rf build $(GAME_DIR)/bin/web' EXIT; \
	rm -rf web; \
	PATH="$$odin_dir:$$PATH" $(ODIN) run $(ROBI2D_DIR)/vendor/karl2d/build_web -- \
		$(GAME_DIR) $(ROBI2D_FLAGS) -o:size; \
	mkdir -p web; \
	cp -r $(GAME_DIR)/bin/web/. web/
	@echo "web: serve web/ with a static file server"

# Build an APK with the karl2d build tool. The absolute game root keeps the
# package and APK names, because the tool takes them from the directory name.
android: vendor odin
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
	trap 'rm -rf "$(WIN_CURDIR)/build/android"' EXIT; \
	PATH="$$odin_dir:$$PATH" $(ODIN) run $(ROBI2D_DIR)/vendor/karl2d/build_android -- \
		"$(WIN_CURDIR)" $(ROBI2D_FLAGS) \
		$(if $(ANDROID_ABIS),-abis:$(ANDROID_ABIS)) \
		$(ANDROID_ASSETS) $(ANDROID_ARGS); \
	if [ "$(BIN_DIR)" = "bin" ]; then \
		echo "Wrote bin/android/$(ANDROID_APK_NAME).apk"; \
	else \
		mkdir -p "$(BIN_DIR)/android"; \
		cp "bin/android/$(ANDROID_APK_NAME).apk" "$(BIN_DIR)/android/$(ANDROID_APK_NAME).apk"; \
		echo "Wrote $(BIN_DIR)/android/$(ANDROID_APK_NAME).apk"; \
	fi

android-run: ANDROID_ARGS += -run
android-run: android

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

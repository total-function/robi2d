# Robi2D game build. The engine rules live in the vendored tree.
ROBI2D_DIR ?= vendor/robi2d

ifeq ($(wildcard $(ROBI2D_DIR)/tools/game.mk),)
# First run: fetch the engine, then use its build rules.
vendor:
	@./tools/robi2d.sh fetch

.PHONY: vendor

.DEFAULT_GOAL := vendor
else
include $(ROBI2D_DIR)/tools/game.mk
endif

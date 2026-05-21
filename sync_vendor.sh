#!/bin/bash
rm -rf vendor/karl2d
mkdir -p vendor/karl2d
curl -L https://github.com/karl-zylinski/karl2d/archive/refs/tags/karl2d-jam-hotfix-1.tar.gz | tar -xz -C vendor/karl2d --strip-components=1
rm -rf vendor/karl2d/.git

rm -rf vendor/clay
mkdir -p vendor/clay
curl -L https://github.com/nicbarker/clay/archive/refs/tags/v0.14.tar.gz | tar -xz -C vendor/clay --strip-components=4 clay-0.14/bindings/odin/clay-odin


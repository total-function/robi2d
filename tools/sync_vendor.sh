#!/bin/bash
cd "$(git rev-parse --show-toplevel)"
rm -rf vendor/karl2d
mkdir -p vendor/karl2d
curl -L https://github.com/karl-zylinski/karl2d/archive/refs/tags/karl2d-jam-hotfix-1.tar.gz | tar -xz -C vendor/karl2d --strip-components=1
rm -rf vendor/karl2d/.git

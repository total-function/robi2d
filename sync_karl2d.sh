#!/bin/bash
rm -rf karl2d
mkdir -p karl2d
curl -L https://github.com/karl-zylinski/karl2d/archive/refs/tags/karl2d-jam-hotfix-1.tar.gz | tar -xz -C karl2d --strip-components=1
rm -rf karl2d/.git
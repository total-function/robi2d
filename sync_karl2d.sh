#!/bin/bash
rsync -avz ../karl2d/ ./karl2d
rm -rf karl2d/.git
rm -rf karl2d/examples/
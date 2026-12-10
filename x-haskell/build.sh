#!/bin/sh
# Build the xhaskell compiler with GHC (no Cabal packages needed beyond
# the boot libraries).  Usage: ./build.sh [ghc-path]
set -eu
cd "$(dirname "$0")"
GHC=${1:-${GHC:-ghc}}
exec "$GHC" -O2 -isrc src/Main.hs -o xhaskell \
    -package directory -package filepath -package process

#!/bin/sh
# Rebuilds the fixture of tests/morphshapes, morph.swf, from morph.xml with
# JPEXS (FFDec) 26.3.0, uncompressed (FWS) so that reading it does not need
# lime's zlib.
set -eu
cd "$(dirname "$0")"
ffdec.sh -xml2swf morph.xml morph.swf

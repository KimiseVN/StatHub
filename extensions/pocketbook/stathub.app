#!/bin/sh
# Newer firmware refuses some of its own libraries without this.
export GLIBC_TUNABLES="${GLIBC_TUNABLES}${GLIBC_TUNABLES:+:}glibc.rtld.execstack=2"
export LC_ALL="en_US.UTF-8"
DIR=/mnt/ext1/applications/stathub
"$DIR/stathub" >"$DIR/stathub.log" 2>&1
echo "ended with $?" >>"$DIR/stathub.log"

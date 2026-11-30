#!/bin/bash
# Type-checks the Mac sources on Linux against the AppKit stand-in (mac/shim). Platform.swift's Mac half is skipped here.
cd "$(dirname "$0")"
export PATH=/opt/sw/usr/bin:$PATH LD_LIBRARY_PATH=/opt/sw/usr/lib/x86_64-linux-gnu
swiftc -typecheck -swift-version 5 shim/AppKitShim.swift Sources/*.swift 2>&1 | grep -E "error|warning: (var|init|result)" | grep -v "^<unknown>" | head -${1:-40}

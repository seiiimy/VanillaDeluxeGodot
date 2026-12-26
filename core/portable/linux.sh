#!/usr/bin/env bash
# Build the Linux x86_64 extension after the portable object generation stage.
set -euo pipefail
cd "$(dirname "$0")/.."
base=build/portable/full104
out="$base/linux-x64"
sdk=build/portable/sdk
wabt="$sdk/wabt-1.0.42"
rt="$wabt/share/wabt/wasm2c"
mkdir -p "$out"
common=(-O2 -fPIC -fvisibility=hidden -fno-strict-aliasing -DWASM_RT_USE_MMAP=0
  -DWASM_RT_MEMCHECK_BOUNDS_CHECK=1 -DWASM_RT_STACK_DEPTH_COUNT=1
  "-I$base/native" "-I$wabt/include" "-I$rt" "-I$sdk/simde" -Iext -Iportable)
for src in "$base"/native/vd_*.c "$rt"/wasm-rt-{impl,mem-impl}.c portable/console.c ext/gd.cpp portable/bridge.cpp; do
  name=$(basename "$src")
  obj="$out/$(basename "$name" | cut -d. -f1).o"
  if [[ "$obj" -nt "$src" && "$obj" -nt "$base/native/vd.h" && "$obj" -nt "$base/native/vd-impl.h" ]]; then
    if [[ "$name" != console.c && "$name" != bridge.cpp ]] || [[ "$obj" -nt portable/console.h && "$obj" -nt portable/local.inc && "$obj" -nt coop/coop.h && "$obj" -nt hw/wide.h ]]; then continue; fi
  fi
  echo "$name"
  if [[ "$src" == *.cpp ]]; then
    g++ -std=c++17 -fno-rtti -fno-exceptions "${common[@]}" -c "$src" -o "$obj"
  else
    gcc "${common[@]}" -c "$src" -o "$obj"
  fi
done
g++ -shared -Wl,-z,defs -o "$out/libvd.so" "$out"/*.o -lm -pthread
echo "Native Linux extension ready"

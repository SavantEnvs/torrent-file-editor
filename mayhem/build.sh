#!/usr/bin/env bash
# mayhem/build.sh — build torrent-file-editor's fuzz harnesses and its functional oracle.
#
#  1) build/fuzz: the parser/model sources (bencode.cpp, jsonconverter.cpp, json-parser.c,
#     json-builder.c, bencodemodel.cpp + its moc) compiled with $SANITIZER_FLAGS $DEBUG_FLAGS and
#     linked into each libFuzzer harness and its -standalone reproducer. Qt itself is apt's,
#     uninstrumented.
#  2) build/test: upstream's own CMake build of the real `torrent-file-editor` binary with normal
#     flags; mayhem/test.sh runs its headless `--to-json` / `--from-json` CLI.
# Both build dirs live under /build, which upstream's .gitignore already ignores.
set -euo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${COVERAGE_FLAGS=}"
: "${SRC:=/mayhem}"
export SANITIZER_FLAGS DEBUG_FLAGS CC CXX LIB_FUZZING_ENGINE MAYHEM_JOBS COVERAGE_FLAGS

cd "$SRC"

# ---- 1) sanitized fuzz build ----------------------------------------------------------------
OUT="$SRC/build/fuzz"
mkdir -p "$OUT"
QT_CFLAGS="$(pkg-config --cflags Qt5Core Qt5Gui)"
QT_LIBS="$(pkg-config --libs Qt5Core Qt5Gui)"
MOC="$(pkg-config --variable=host_bins Qt5Core)/moc"
# -fsanitize=fuzzer-no-link puts SanCov into the upstream objects and the harness objects, so
# Mayhem/libFuzzer get coverage feedback. It is set unconditionally, even if SANITIZER_FLAGS is empty.
# QT_NO_DEBUG is deliberately NOT defined: upstream's CI builds Debug, and Q_ASSERT (upstream's and
# Qt's inline header checks such as QByteArray::operator[]'s bounds check) must stay live -> abort().
CFLAGS_ALL="$SANITIZER_FLAGS $DEBUG_FLAGS -fsanitize=fuzzer-no-link -O1 -fPIC -DQT_NO_CAST_FROM_ASCII"

"$MOC" "$SRC/bencodemodel.h" -o "$OUT/moc_bencodemodel.cpp"

objs=()
for f in bencode.cpp jsonconverter.cpp bencodemodel.cpp; do
  $CXX $CFLAGS_ALL -std=c++17 -I"$SRC" $QT_CFLAGS -c "$SRC/$f" -o "$OUT/${f%.cpp}.o"
  objs+=("$OUT/${f%.cpp}.o")
done
$CXX $CFLAGS_ALL -std=c++17 -I"$SRC" $QT_CFLAGS -c "$OUT/moc_bencodemodel.cpp" -o "$OUT/moc_bencodemodel.o"
objs+=("$OUT/moc_bencodemodel.o")
# json-parser.c's first pass counts object keys by advancing a NULL `char *` (line ~473,
# `chars[0] += string_length + 1`), which UBSan's pointer-overflow check reports on EVERY JSON
# object. Relax only that one check, only for that file; ASan and the rest of UBSan stay halting.
$CC $CFLAGS_ALL -fno-sanitize=pointer-overflow -I"$SRC" -c "$SRC/json-parser.c" -o "$OUT/json-parser.o"
$CC $CFLAGS_ALL -I"$SRC" -c "$SRC/json-builder.c" -o "$OUT/json-builder.o"
objs+=("$OUT/json-parser.o" "$OUT/json-builder.o")
$CXX $SANITIZER_FLAGS $DEBUG_FLAGS -fPIC -c "$SRC/mayhem/lsan_off.cc" -o "$OUT/lsan_off.o"
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -fPIC -c "$STANDALONE_FUZZ_MAIN" -o "$OUT/standalone_main.o"

for h in fuzz_to_json fuzz_from_json fuzz_model; do
  $CXX $CFLAGS_ALL -std=c++17 -I"$SRC" $QT_CFLAGS -c "$SRC/mayhem/harnesses/$h.cpp" -o "$OUT/$h.o"
  $CXX $SANITIZER_FLAGS $DEBUG_FLAGS $LIB_FUZZING_ENGINE "$OUT/$h.o" "${objs[@]}" "$OUT/lsan_off.o" \
      $QT_LIBS -o "$SRC/$h"
  $CXX $SANITIZER_FLAGS $DEBUG_FLAGS "$OUT/$h.o" "$OUT/standalone_main.o" "${objs[@]}" "$OUT/lsan_off.o" \
      $QT_LIBS -o "$SRC/$h-standalone"
done

# ---- 2) upstream CMake build with normal flags, for the CLI oracle -------------------------------
cmake -S "$SRC" -B "$SRC/build/test" -DQT5_BUILD=ON \
      -DCMAKE_C_FLAGS="$COVERAGE_FLAGS" -DCMAKE_CXX_FLAGS="$COVERAGE_FLAGS" \
      -DCMAKE_EXE_LINKER_FLAGS="$COVERAGE_FLAGS"
cmake --build "$SRC/build/test" -j"$MAYHEM_JOBS" --target torrent-file-editor
test -x "$SRC/build/test/torrent-file-editor"

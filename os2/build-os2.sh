#!/bin/sh
# ===========================================================================
#  mrustc (v0.12.0) voor OS/2 / ArcaOS  -  bouwscript, kit v012
#
#  Aanroepen vanuit de mrustc-bronmap (waar Makefile en minicargo.mk staan):
#      sh os2/build-os2.sh <stap>
#  of vanuit CMD.EXE:
#      os2\build-os2.cmd <stap>
#
#  Stappen (in deze volgorde):
#      check      controleer tools en kLIBC-functies
#      patch      pas os2/patches/mrustc-0.12.0-os2.patch toe
#      mrustc     bouw bin/mrustc.exe
#      minicargo  bouw bin/minicargo.exe
#      rustsrc    download + uitpakken rustc-1.90.0-src (alleen library/ en vendor/)
#                 en de patches os2/patches/rustc-<versie>-os2*.patch en
#                 libc-<versie>-os2.patch (vendor/libc) toepassen
#      core       bouw libcore voor target i686-pc-os2
#      hello      no_std-test: Rust-functies aanroepen vanuit een C-programma
#      alloc      bouw liballoc (+ compiler_builtins) en test Vec/String vanuit C
#      std        bouw libstd (+ libc-crate voor OS/2) en een gewoon Rust-programma
#      diag       diagnose: tijd/sleep en pthread-returncodes (na "std")
#      clean      verwijder de uitvoermap (output-os2-<versie>), bv. na een
#                 nieuwe mrustc.exe, zodat libcore opnieuw gegenereerd wordt
#      all        alles hierboven achter elkaar
#
#  Instelbaar via omgevingsvariabelen (optioneel):
#      RUSTC_VERSION   (standaard 1.90.0)
#      JOBS            parallelle jobs voor make/minicargo (standaard 1)
#      OS2_CXXFLAGS    extra C++-vlaggen voor mrustc/minicargo (standaard -g0)
#      OS2_LDFLAGS     extra linkvlaggen (standaard: -Zhigh-mem -Zstack 0x8000)
#      CC_OS2          C-compiler voor de door mrustc gegenereerde C (standaard gcc)
#      QUIET=1         build-uitvoer alleen naar de log, niet naar het scherm
# ===========================================================================

set -u

KIT_VERSION=v012
KIT_DIR=$(cd "$(dirname "$0")" && pwd)
ROOT=$(pwd)
LOGDIR=$KIT_DIR/logs
mkdir -p "$LOGDIR"

RUSTC_VERSION=${RUSTC_VERSION:-1.90.0}
# mrustc wil "1.90" (major.minor) in MRUSTC_TARGET_VER
MRUSTC_TARGET_VER=$(echo "$RUSTC_VERSION" | sed 's/^\([0-9]*\.[0-9]*\).*/\1/')
export MRUSTC_TARGET_VER
TARGET=i686-pc-os2
OUTDIR=${OUTDIR:-output-os2-$RUSTC_VERSION}
RUSTCSRC=rustc-$RUSTC_VERSION-src
TARBALL=$RUSTCSRC.tar.gz
JOBS=${JOBS:-1}
OS2_CXXFLAGS=${OS2_CXXFLAGS--g0}
OS2_LDFLAGS=${OS2_LDFLAGS--Zhigh-mem -Zstack 0x8000}
CC_OS2=${CC_OS2:-gcc}

MRUSTC_EXE=$ROOT/bin/mrustc.exe
MINICARGO_EXE=$ROOT/bin/minicargo.exe

# --- omgeving voor mrustc/minicargo ----------------------------------------
# minicargo voert de C-compilatie uit via $SHELL -c "...": dat moet sh zijn,
# niet CMD.EXE.
case "${SHELL:-}" in
    ""|*[Cc][Mm][Dd]*|*4[Oo][Ss]2*) SHELL=$(command -v sh) ;;
esac
export SHELL
# C-compiler voor het target (mrustc kijkt eerst naar CC_<triple>).
# Let op: alleen een programmanaam, geen extra argumenten.
CC_i686_pc_os2_emx=$CC_OS2
export CC_i686_pc_os2_emx
# minicargo: pad naar mrustc
MRUSTC_PATH=$MRUSTC_EXE
export MRUSTC_PATH

# --- hulpfuncties -----------------------------------------------------------
say()  { echo "==> $*"; }
warn() { echo "!!  $*"; }
die()  { echo "FOUT: $*"; exit 1; }

# run_logged <naam> <commando...> : output naar scherm EN log (tee)
# Zet QUIET=1 om alleen naar de log te schrijven.
run_logged() {
    _name=$1; shift
    _log=$LOGDIR/$_name.log
    _rcf=$LOGDIR/$_name.rc
    echo "    (log: $_log)"
    rm -f "$_rcf"
    if [ "${QUIET:-0}" = 1 ]; then
        "$@" > "$_log" 2>&1
        echo $? > "$_rcf"
    else
        # sh heeft geen pipefail: exitcode via een bestand doorgeven
        { "$@" 2>&1; echo $? > "$_rcf"; } | tee "$_log"
    fi
    _rc=$(cat "$_rcf" 2>/dev/null || echo 1)
    rm -f "$_rcf"
    [ "$_rc" = 0 ] && return 0
    if [ "${QUIET:-0}" = 1 ]; then
        echo "---- laatste regels van $_log ----"
        tail -n 40 "$_log"
        echo "----------------------------------"
    fi
    die "stap '$_name' mislukt (exitcode $_rc)"
}

# De door mrustc gegenereerde C gebruikt <stdatomic.h> (C11). Controleer dat
# de gevonden stdatomic.h ook echt van gcc is; anders gcc's eigen include-map
# vooraan zetten via C_INCLUDE_PATH.
fix_stdatomic() {
    _t=$LOGDIR/t_stdatomic.c
    printf '%s\n' '#include <stdatomic.h>' \
        'int main(void){ static _Atomic int v; atomic_store_explicit(&v, 1, memory_order_release);' \
        '  return atomic_load_explicit(&v, memory_order_relaxed) != 1; }' > "$_t"
    if $CC_OS2 -std=gnu11 -c "$_t" -o "$LOGDIR/t_stdatomic.o" > "$LOGDIR/t_stdatomic.log" 2>&1; then
        echo "    ok   stdatomic.h (C11 atomics)"
        return 0
    fi
    _found=$($CC_OS2 -H -fsyntax-only "$_t" 2>&1 | grep -i 'stdatomic' | head -n 1)
    _gccinc=$($CC_OS2 -print-file-name=include)
    warn "verkeerde/onvolledige stdatomic.h: $_found"
    echo "    gcc's eigen headers: $_gccinc"
    C_INCLUDE_PATH=$_gccinc${C_INCLUDE_PATH:+;$C_INCLUDE_PATH}
    export C_INCLUDE_PATH
    if $CC_OS2 -std=gnu11 -c "$_t" -o "$LOGDIR/t_stdatomic.o" > "$LOGDIR/t_stdatomic.log" 2>&1; then
        echo "    ok   met gcc's eigen headers vooraan (C_INCLUDE_PATH)"
        return 0
    fi
    cat "$LOGDIR/t_stdatomic.log"
    die "C11 atomics werken niet met $CC_OS2 - zie hierboven"
}

need_root() {
    [ -f "$ROOT/minicargo.mk" ] && [ -f "$ROOT/src/main.cpp" ] \
        || die "start dit script vanuit de mrustc-bronmap (waar minicargo.mk staat)"
}

# Compileer een klein C-testje; $1 = naam, $2 = code, rest = extra gcc-args
try_c() {
    _n=$1; _code=$2; shift 2
    _src=$LOGDIR/t_$_n.c
    printf '%s\n' "$_code" > "$_src"
    gcc "$_src" -o "$LOGDIR/t_$_n.exe" "$@" > "$LOGDIR/t_$_n.log" 2>&1
}

# --- stappen ----------------------------------------------------------------
step_check() {
    need_root
    say "Kit $KIT_VERSION - controle van de bouwomgeving"
    _ok=1
    for t in gcc g++ make patch tar gzip curl sed grep tail; do
        if command -v $t >/dev/null 2>&1; then
            echo "    ok   $t"
        else
            echo "    MIST $t"; _ok=0
        fi
    done
    echo "    SHELL=$SHELL"

    if try_c zlib '#include <zlib.h>
int main(void){ return zlibVersion() == 0; }' -lz; then
        echo "    ok   zlib (-lz)"
    else
        echo "    MIST zlib-devel (zlib.h / -lz)"; _ok=0
    fi
    if try_c spawn '#include <process.h>
#include <stddef.h>
int main(void){ char *a[] = { "cmd", "/c", "exit", NULL }; return spawnvpe(P_WAIT, "cmd", a, NULL) != 0; }'; then
        echo "    ok   spawnvpe (process.h)"
    else
        echo "    MIST spawnvpe - zie $LOGDIR/t_spawn.log"; _ok=0
    fi
    if try_c execname '#include <stdlib.h>
int main(void){ char b[260]; return _execname(b, sizeof b) != 0 || _chdir2(".") != 0; }'; then
        echo "    ok   _execname / _chdir2"
    else
        echo "    MIST _execname/_chdir2 - zie $LOGDIR/t_execname.log"; _ok=0
    fi
    if try_c pthread '#include <pthread.h>
static void* f(void* p){ return p; }
int main(void){ pthread_t t; pthread_create(&t, 0, f, 0); return pthread_join(t, 0); }' -lpthread; then
        echo "    ok   pthread (-lpthread, nodig voor minicargo)"
    else
        echo "    MIST pthread (-lpthread) - minicargo linkt hiermee"; _ok=0
    fi
    fix_stdatomic
    if try_c highmem 'int main(void){ return 0; }' -Zhigh-mem; then
        echo "    ok   -Zhigh-mem"
    else
        warn "gcc accepteert -Zhigh-mem niet: zet OS2_LDFLAGS zonder -Zhigh-mem"
    fi

    echo
    echo "    Geheugen: mrustc gebruikt voor libcore ca. 1 GB, gcc ca. 0,7 GB."
    echo "    Zorg voor VIRTUALADDRESSLIMIT=3072 in CONFIG.SYS (en herstart)."
    [ $_ok = 1 ] || die "er ontbreken onderdelen (zie hierboven)"
    say "omgeving ok"
}

step_patch() {
    need_root
    _p=$KIT_DIR/patches/mrustc-0.12.0-os2.patch
    if [ -f "$ROOT/tools/minicargo/os2_spawn.h" ]; then
        say "hoofdpatch is al toegepast (tools/minicargo/os2_spawn.h bestaat)"
    else
        say "patch controleren (dry-run)"
        patch -p1 -N --dry-run < "$_p" > "$LOGDIR/patch-dryrun.log" 2>&1 \
            || { cat "$LOGDIR/patch-dryrun.log"; die "patch past niet - is dit mrustc v0.12.0?"; }
        say "patch toepassen"
        patch -p1 -N < "$_p" || die "patch mislukt"
        say "hoofdpatch toegepast"
    fi
    # Losse fixes (voor wie een eerdere kit al had toegepast)
    for _f in "$KIT_DIR"/patches/fix-*.patch; do
        [ -f "$_f" ] || continue
        if patch -p1 -R -s -f --dry-run < "$_f" > /dev/null 2>&1; then
            echo "    al aanwezig: $(basename "$_f")"
        else
            patch -p1 -N < "$_f" || die "fix $(basename "$_f") mislukt"
            say "fix toegepast: $(basename "$_f")"
        fi
    done
}

step_mrustc() {
    need_root
    [ -f "$ROOT/tools/minicargo/os2_spawn.h" ] || die "eerst: patch"
    say "bin/mrustc.exe bouwen (dit duurt lang: ~300 C++-bestanden)"
    run_logged mrustc make -j "$JOBS" OS2_BUILD=1 EXESUF=.exe \
        CXXFLAGS_EXTRA="$OS2_CXXFLAGS" LINKFLAGS_EXTRA="$OS2_LDFLAGS" \
        bin/mrustc.exe
    [ -f "$MRUSTC_EXE" ] || die "bin/mrustc.exe niet gevonden na de build"
    say "bin/mrustc.exe klaar - target testen:"
    "$MRUSTC_EXE" --target $TARGET --dump-target-spec "$LOGDIR/i686-pc-os2.toml" > "$LOGDIR/target-dump.log" 2>&1 \
        || { tail -n 20 "$LOGDIR/target-dump.log"; die "mrustc start niet of kent target $TARGET niet"; }
    sed -n '1,12p' "$LOGDIR/i686-pc-os2.toml" | sed 's/^/    /'
}

step_minicargo() {
    need_root
    [ -f "$ROOT/tools/minicargo/os2_spawn.h" ] || die "eerst: patch"
    say "bin/minicargo.exe bouwen"
    run_logged minicargo make -j "$JOBS" -C tools/minicargo OS2_BUILD=1 EXESUF=.exe \
        CXXFLAGS_EXTRA="$OS2_CXXFLAGS" LINKFLAGS_EXTRA="$OS2_LDFLAGS"
    [ -f "$MINICARGO_EXE" ] || die "bin/minicargo.exe niet gevonden na de build"
    say "bin/minicargo.exe klaar"
}

# Een patch toepassen in map $1 (idempotent). Toegepaste patches worden
# bijgehouden in $1/.os2-patches-applied, omdat een latere fix-patch
# hetzelfde bestand kan wijzigen (dan werkt de omgekeerde test niet meer).
apply_patch_in() {
    _dir=$1; _pf=$2; _pn=$(basename "$2")
    _mark=$_dir/.os2-patches-applied
    if [ -f "$_mark" ] && grep -qx "$_pn" "$_mark"; then
        echo "    al aanwezig: $_pn"
    elif (cd "$_dir" && patch -p1 -R -s -f --dry-run < "$_pf" > /dev/null 2>&1); then
        echo "$_pn" >> "$_mark"
        echo "    al aanwezig: $_pn"
    else
        (cd "$_dir" && patch -p1 -N < "$_pf") || die "$_pn past niet in $_dir"
        echo "$_pn" >> "$_mark"
        say "toegepast: $_pn"
    fi
}

# De map van een vendored crate vinden (naam + versie uit Cargo.toml)
vendor_dir_of() {
    for _d in "$RUSTCSRC"/vendor/$1-$2 "$RUSTCSRC"/vendor/$1 "$RUSTCSRC"/vendor/$1-*; do
        [ -f "$_d/Cargo.toml" ] || continue
        if grep -q "^version = \"$2\"" "$_d/Cargo.toml"; then
            echo "$_d"; return 0
        fi
    done
    return 1
}

# OS/2-patches voor de Rust-bibliotheken en de libc-crate (idempotent)
patch_rustsrc() {
    for _rp in "$KIT_DIR"/patches/rustc-$RUSTC_VERSION-os2*.patch; do
        [ -f "$_rp" ] || continue
        apply_patch_in "$RUSTCSRC" "$_rp"
    done
    for _lp in "$KIT_DIR"/patches/libc-*-os2.patch "$KIT_DIR"/patches/libc-*-os2-*.patch; do
        [ -f "$_lp" ] || continue
        _lv=$(basename "$_lp" | sed 's/^libc-\([0-9.]*\)-os2.*\.patch$/\1/')
        _ld=$(vendor_dir_of libc "$_lv") || die "vendor/libc $_lv niet gevonden in $RUSTCSRC/vendor"
        apply_patch_in "$_ld" "$_lp"
    done
}

step_rustsrc() {
    need_root
    if [ -f "$RUSTCSRC/library/core/src/lib.rs" ]; then
        say "$RUSTCSRC/library staat er al"
        patch_rustsrc
        return 0
    fi
    if [ ! -f "$TARBALL" ]; then
        say "$TARBALL downloaden (groot bestand, enkele honderden MB)"
        curl -fL -o "$TARBALL.part" "https://static.rust-lang.org/dist/$TARBALL" \
            || die "download mislukt"
        mv "$TARBALL.part" "$TARBALL"
    fi
    # Alleen library/ en vendor/ zijn nodig (mrustc's rustc-patch raakt alleen compiler/).
    say "uitpakken: $RUSTCSRC/library en $RUSTCSRC/vendor"
    if ! tar -xzf "$TARBALL" "$RUSTCSRC/library" "$RUSTCSRC/vendor" > "$LOGDIR/rustsrc.log" 2>&1; then
        warn "tar meldde fouten (vaak symlinks in vendor/), zie $LOGDIR/rustsrc.log"
    fi
    [ -f "$RUSTCSRC/library/core/src/lib.rs" ] || die "library/core ontbreekt na uitpakken"
    patch_rustsrc
    say "broncode klaar"
}

step_core() {
    need_root
    [ -f "$MRUSTC_EXE" ] || die "eerst: mrustc"
    [ -f "$MINICARGO_EXE" ] || die "eerst: minicargo"
    [ -f "$RUSTCSRC/library/core/src/lib.rs" ] || die "eerst: rustsrc"
    mkdir -p "$OUTDIR"
    _j=""; [ "$JOBS" != 1 ] && _j="-j $JOBS"
    fix_stdatomic
    say "libcore bouwen voor $TARGET (Rust -> C ~36 MB -> gcc; reken op lange tijd)"
    run_logged core "$MINICARGO_EXE" $_j \
        --vendor-dir "$RUSTCSRC/vendor" \
        --script-overrides "script-overrides/stable-$RUSTC_VERSION-linux" \
        --manifest-overrides "rustc-$RUSTC_VERSION-overrides.toml" \
        --output-dir "$OUTDIR" \
        --target $TARGET \
        "$RUSTCSRC/library/core"
    [ -f "$OUTDIR/libcore.rlib.o" ] || die "$OUTDIR/libcore.rlib.o ontbreekt"
    say "libcore klaar: $OUTDIR/libcore.rlib(.o)"
}

step_hello() {
    need_root
    [ -f "$OUTDIR/libcore.rlib" ] || die "eerst: core"
    fix_stdatomic
    say "hello.rs -> C (mrustc)"
    run_logged hello-rust "$MRUSTC_EXE" "$KIT_DIR/test/hello.rs" \
        --target $TARGET --crate-type rlib --crate-name hello -O \
        -L "$OUTDIR" -o "$OUTDIR/libhello.rlib" \
        -C emit-build-command="$OUTDIR/hello_build.txt"
    say "C-code van hello compileren"
    run_logged hello-cc sh -c "$(cat "$OUTDIR/hello_build.txt")"
    say "linken met main.c"
    run_logged hello-link sh -c "gcc -c '$KIT_DIR/test/main.c' -o '$OUTDIR/main.o' && \
        g++ $OS2_LDFLAGS '$OUTDIR/main.o' '$OUTDIR/libhello.rlib.o' '$OUTDIR/libcore.rlib.o' -lm -o '$OUTDIR/hello.exe'"
    say "uitvoeren:"
    if "$OUTDIR/hello.exe"; then
        say "GELUKT - Rust-code (via mrustc) draait op OS/2"
    else
        die "hello.exe gaf een fout terug"
    fi
}

step_alloc() {
    need_root
    [ -f "$OUTDIR/libcore.rlib" ] || die "eerst: core"
    patch_rustsrc
    fix_stdatomic
    _j=""; [ "$JOBS" != 1 ] && _j="-j $JOBS"
    say "liballoc bouwen (incl. compiler_builtins)"
    run_logged alloc "$MINICARGO_EXE" $_j \
        --vendor-dir "$RUSTCSRC/vendor" \
        --script-overrides "script-overrides/stable-$RUSTC_VERSION-linux" \
        --manifest-overrides "rustc-$RUSTC_VERSION-overrides.toml" \
        --output-dir "$OUTDIR" \
        --target $TARGET \
        "$RUSTCSRC/library/alloc"
    [ -f "$OUTDIR/liballoc.rlib.o" ] || die "$OUTDIR/liballoc.rlib.o ontbreekt"
    _cb=$(ls "$OUTDIR"/libcompiler_builtins-*.rlib.o 2>/dev/null | head -n 1)
    [ -n "$_cb" ] || die "compiler_builtins-object ontbreekt in $OUTDIR"

    say "hello_alloc.rs -> C (mrustc)"
    run_logged alloc-rust "$MRUSTC_EXE" "$KIT_DIR/test/hello_alloc.rs" \
        --target $TARGET --crate-type rlib --crate-name hello_alloc -O \
        -L "$OUTDIR" -o "$OUTDIR/libhello_alloc.rlib" \
        -C emit-build-command="$OUTDIR/hello_alloc_build.txt"
    say "C-code van hello_alloc compileren"
    run_logged alloc-cc sh -c "$(cat "$OUTDIR/hello_alloc_build.txt")"
    say "linken met main_alloc.c + support/rust_c_shims.c"
    run_logged alloc-link sh -c "gcc -c '$KIT_DIR/test/main_alloc.c' -o '$OUTDIR/main_alloc.o' && \
        gcc -c '$KIT_DIR/support/rust_c_shims.c' -o '$OUTDIR/rust_c_shims.o' && \
        g++ $OS2_LDFLAGS '$OUTDIR/main_alloc.o' '$OUTDIR/rust_c_shims.o' \
            '$OUTDIR/libhello_alloc.rlib.o' '$OUTDIR/liballoc.rlib.o' '$_cb' \
            '$OUTDIR/libcore.rlib.o' -lm -o '$OUTDIR/hello_alloc.exe'"
    say "uitvoeren:"
    if "$OUTDIR/hello_alloc.exe"; then
        say "GELUKT - Vec, String en format! werken op OS/2"
    else
        die "hello_alloc.exe gaf een fout terug"
    fi
}

# Een std-programma uit os2/test/<naam>.rs bouwen tot $OUTDIR/<naam>.exe
build_std_prog() {
    _n=$1
    _libc=$(ls "$OUTDIR"/liblibc-*.rlib 2>/dev/null | head -n 1)
    [ -n "$_libc" ] || die "liblibc-*.rlib ontbreekt in $OUTDIR (eerst: std)"
    say "$_n.rs -> programma (mrustc)"
    run_logged "$_n-rust" "$MRUSTC_EXE" "$KIT_DIR/test/$_n.rs" \
        --target $TARGET --crate-type bin --crate-name "$_n" -O \
        -L "$OUTDIR" --extern libc="$_libc" -o "$OUTDIR/$_n.exe" \
        -C emit-build-command="$OUTDIR/${_n}_build.txt"
    say "compileren en linken (libstd + pthread + socket + cx + rust_os2)"
    run_logged "$_n-link" sh -c "$(cat "$OUTDIR/${_n}_build.txt")"
}

step_diag() {
    need_root
    [ -f "$OUTDIR/libstd.rlib.o" ] || die "eerst: std"
    fix_stdatomic
    build_std_prog diag_std
    say "uitvoeren (uitvoer ook in $LOGDIR/diag-run.log):"
    "$OUTDIR/diag_std.exe" 2>&1 | tee "$LOGDIR/diag-run.log"
}

step_std() {
    need_root
    [ -f "$MRUSTC_EXE" ] || die "eerst: mrustc"
    [ -f "$MINICARGO_EXE" ] || die "eerst: minicargo"
    [ -f "$RUSTCSRC/library/std/src/lib.rs" ] || die "eerst: rustsrc"
    patch_rustsrc
    fix_stdatomic
    mkdir -p "$OUTDIR"

    # librust_os2.a: functies die kLIBC mist (de libc-crate linkt ermee)
    say "librust_os2.a bouwen (support/rust_os2_compat.c)"
    run_logged std-compat sh -c "$CC_OS2 -O2 -c '$KIT_DIR/support/rust_os2_compat.c' -o '$OUTDIR/rust_os2_compat.o' && \
        rm -f '$OUTDIR/librust_os2.a' && ar rcs '$OUTDIR/librust_os2.a' '$OUTDIR/rust_os2_compat.o'"

    _j=""; [ "$JOBS" != 1 ] && _j="-j $JOBS"
    say "libstd bouwen (dit duurt lang: std is veel groter dan core)"
    STD_ENV_ARCH=x86; export STD_ENV_ARCH
    run_logged std "$MINICARGO_EXE" $_j \
        --vendor-dir "$RUSTCSRC/vendor" \
        --script-overrides "script-overrides/stable-$RUSTC_VERSION-linux" \
        --manifest-overrides "rustc-$RUSTC_VERSION-overrides.toml" \
        --output-dir "$OUTDIR" \
        --target $TARGET \
        "$RUSTCSRC/library/std"
    [ -f "$OUTDIR/libstd.rlib.o" ] || die "$OUTDIR/libstd.rlib.o ontbreekt"
    build_std_prog hello_std
    say "uitvoeren:"
    if "$OUTDIR/hello_std.exe" een twee; then
        say "GELUKT - Rust std draait op OS/2"
    else
        die "hello_std.exe gaf een fout terug"
    fi
}

# --- hoofdprogramma ---------------------------------------------------------
[ $# -ge 1 ] || { sed -n '2,30p' "$0"; exit 1; }
case "$1" in
    check)     step_check ;;
    patch)     step_patch ;;
    mrustc)    step_mrustc ;;
    minicargo) step_minicargo ;;
    rustsrc)   step_rustsrc ;;
    core)      step_core ;;
    hello)     step_hello ;;
    alloc)     step_alloc ;;
    std)       step_std ;;
    diag)      step_diag ;;
    clean)     say "verwijderen: $OUTDIR"; rm -rf "$OUTDIR"; say "klaar" ;;
    all)       step_check && step_patch && step_mrustc && step_minicargo \
                   && step_rustsrc && step_core && step_hello && step_alloc && step_std ;;
    *)         die "onbekende stap '$1' (zie: sh os2/build-os2.sh)" ;;
esac

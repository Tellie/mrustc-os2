#!/bin/sh
# ===========================================================================
#  mrustc (v0.12.0) voor OS/2 / ArcaOS  -  bouwscript, kit v048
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
#      clamav     ClamAV 1.4.7: download + patch, bouw het Rust-deel (libclamav_rust,
#                 ~100 crates) tot libclamav_rust.a en test het vanuit C (na "std")
#      clamav-c   ClamAV C-kant met CMake: clamscan, freshclam, clamd, sigtool, ...
#                 statisch gelinkt met libclamav_rust.a; test met EICAR (na "clamav")
#      clamav-db  installeren, echte virusdatabase met freshclam, scannen (na "clamav-c")
#      clamav-clamd  clamd starten, testen met clamdscan (ook --stream), stoppen
#      clamav-package  verspreidbaar zip-pakket clamav-<versie>-os2-r<N>.zip met
#                 install.cmd, README.txt en REQUIREMENTS.txt (DLL's -> RPM's)
#      calamity-package  apart pakket calamity-os2-r<N>.zip met de Qt-GUI
#                 Calamity (CALAMITY_EXE=pad naar calamity.exe), Qt-DLL's en
#                 platform-plugin, install.cmd die hem bij ClamAV zet
#      clamav-rpm RPM-bronnen klaarzetten: clamav.spec (os2/rpm) in SPECS, de
#                 ClamAV-tarball, patches, configs en het voorgebouwde Rust-deel
#                 (clamav-rust-os2-<versie>.zip) in SOURCES; met RPM_BUILD=1
#                 meteen rpmbuild -ba
#      clamav-all clamav t/m clamav-package achter elkaar
#      rebuild    na een nieuwe kit: mrustc opnieuw, uitvoermap wissen, core/alloc/
#                 std en daarna clamav-all (duurt lang)
#      clean      verwijder de uitvoermap (output-os2-<versie>), bv. na een
#                 nieuwe mrustc.exe, zodat libcore opnieuw gegenereerd wordt
#      all        alles hierboven achter elkaar
#
#  Instelbaar via omgevingsvariabelen (optioneel):
#      RUSTC_VERSION   (standaard 1.90.0)
#      JOBS            parallelle jobs voor make/minicargo (standaard 1)
#      OS2_CXXFLAGS    extra C++-vlaggen voor mrustc/minicargo (standaard -g0)
#      OS2_LDFLAGS     extra linkvlaggen (standaard: -Zhigh-mem -Zstack 0x8000 -static-libgcc)
#      CLAMAV_RT_LDFLAGS  extra linkvlaggen voor ClamAV (standaard -static-libgcc;
#                      bv. "-static-libgcc -static-libstdc++", of leeg)
#      CC_OS2          C-compiler voor de door mrustc gegenereerde C (standaard gcc)
#      QUIET=1         build-uitvoer alleen naar de log, niet naar het scherm
#      CLAMAV_VERSION  (standaard 1.4.7; er is alleen een patch voor 1.4.7)
#      CLAMAV_BUILD    bouwmap voor clamav-c (standaard <mrustc>/clamav-build)
#      CLAMAV_PREFIX   installatiemap (standaard <mrustc>/clamav-install)
#      CLAMAV_DBDIR    map voor de virusdatabase (standaard <prefix>/share/clamav)
#      CLAMAV_DLL      clamav-c: standaard 1 = libclamav (met Rust, unrar, mspack)
#                      en libfreshclam als DLL, de programma's worden klein
#                      (patch c-fix8); CLAMAV_DLL=0 = alles statisch (oude manier)
#      CLAMAV_HIGHMEM=0 clamav-c: de ClamAV-DLL's NIET met "highmem -c" markeren
#                      (standaard worden ze na het bouwen gemarkeerd: code hoog)
#      CLAMD_TCP_PORT  clamav-clamd: TCP-poort voor de test (standaard 3310)
#      PKG_REV         revisienummer van het pakket (standaard: automatisch,
#                      elke clamav-package +1, bijgehouden in <ROOT>/clamav-package.rev)
#      CALAMITY_EXE    calamity-package: pad naar calamity.exe
#      CALAMITY_SRC    calamity-package: broncode (LICENSE.md), standaard boven build-os2
#      CALAMITY_REV    calamity-package: revisienummer (standaard: automatisch,
#                      bijgehouden in <ROOT>/calamity-package.rev)
#      CALAMITY_BUNDLE_QT=1  calamity-package: eigen Qt-DLL's en plugins meeleveren
#                      (standaard niet: de gebruiker installeert Paul's Qt 6.8.5+)
#      QT_PLUGINS_DIR  calamity-package met CALAMITY_BUNDLE_QT=1: Qt-pluginmap
#      PKG_NORPM=1     clamav-package: rpm niet raadplegen (alles meeleveren)
#      CLAMAV_CMAKE_EXTRA  extra CMake-opties, bv. "-DOPENSSL_ROOT_DIR=..."
#      DEP_LIBDIRS     extra mappen waarin clamav-c bzip2/iconv/curl zoekt,
#                      bv. "c:/usr/lib" (naast de header-map en %UNIXROOT%/usr/lib)
# ===========================================================================

set -u

KIT_VERSION=v068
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
# -static-libgcc standaard voor alles wat de kit linkt (mrustc, minicargo,
# testprogramma's, ClamAV): geen afhankelijkheid van GCC1.DLL, dus geen
# problemen als gcc 15.2/15.3 en de GCC1.DLL van de gebruiker verschillen
OS2_LDFLAGS=${OS2_LDFLAGS--Zhigh-mem -Zstack 0x8000 -static-libgcc}
# DLL's (clamav12.dll, freshcl3.dll) ook met -Zhigh-mem: anders zet de C-
# runtime van de DLL de heap in het lage geheugen, ook als de exe -Zhigh-mem
# heeft (Rémy, Theseus: LIBCN0-heap groeide alleen onder 512 MB)
OS2_DLL_LDFLAGS=${OS2_DLL_LDFLAGS--Zhigh-mem}
# ClamAV-programma's en -DLL's: libgcc statisch, zodat ze niet afhangen van de
# versie van GCC1.DLL bij de gebruiker (die met een nieuwere gcc gebouwd zijn,
# kunnen anders functies missen: SYS2070 ... GCC1.___xxx, code 127)
CLAMAV_RT_LDFLAGS=${CLAMAV_RT_LDFLAGS--static-libgcc}
CC_OS2=${CC_OS2:-gcc}

CLAMAV_VERSION=${CLAMAV_VERSION:-1.4.7}
CLAMAVSRC=clamav-$CLAMAV_VERSION
CLAMAV_TARBALL=$CLAMAVSRC.tar.gz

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
    cd "$ROOT" || die "kan niet naar $ROOT"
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



# --- ClamAV: het Rust-deel (libclamav_rust) ---------------------------------
# minicargo draait hier ZONDER --target: op OS/2 zijn host en target gelijk
# (i686-pc-os2), en zo worden build-scripts en proc-macro's met dezelfde std
# in $OUTDIR gebouwd als de crates zelf.
step_clamav() {
    need_root
    [ -f "$MRUSTC_EXE" ] || die "eerst: mrustc"
    [ -f "$MINICARGO_EXE" ] || die "eerst: minicargo"
    [ -f "$OUTDIR/libstd.rlib.o" ] || die "eerst: std"
    [ -f "$OUTDIR/librust_os2.a" ] || die "eerst: std (librust_os2.a ontbreekt)"
    _cp=$KIT_DIR/patches/clamav-$CLAMAV_VERSION-os2-rust.patch
    [ -f "$_cp" ] || die "geen patch voor ClamAV $CLAMAV_VERSION ($_cp)"
    patch_rustsrc
    fix_stdatomic

    # 1. broncode
    if [ ! -f "$CLAMAVSRC/libclamav_rust/Cargo.toml" ]; then
        if [ ! -f "$CLAMAV_TARBALL" ]; then
            say "$CLAMAV_TARBALL downloaden"
            curl -fL -o "$CLAMAV_TARBALL.part" \
                "https://www.clamav.net/downloads/production/$CLAMAV_TARBALL" \
                || die "download mislukt - zet $CLAMAV_TARBALL zelf in $ROOT"
            mv "$CLAMAV_TARBALL.part" "$CLAMAV_TARBALL"
        fi
        say "uitpakken: $CLAMAVSRC"
        if ! tar -xzf "$CLAMAV_TARBALL" > "$LOGDIR/clamav-tar.log" 2>&1; then
            warn "tar meldde fouten, zie $LOGDIR/clamav-tar.log"
        fi
        [ -f "$CLAMAVSRC/libclamav_rust/Cargo.toml" ] || die "$CLAMAVSRC/libclamav_rust ontbreekt na uitpakken"
    fi

    # 2. libc-crate: ClamAV's eigen libc (0.2.155) kent OS/2 niet; vervang hem
    #    door de OS/2-gepatchte 0.2.174 uit $RUSTCSRC/vendor (zelfde als voor std)
    _vl=$CLAMAVSRC/.cargo/vendor/libc
    if ! grep -q '^version = "0.2.174"' "$_vl/Cargo.toml" 2>/dev/null; then
        _src=$(vendor_dir_of libc 0.2.174) || die "vendor/libc 0.2.174 niet gevonden in $RUSTCSRC/vendor"
        say "libc-crate vervangen: $_src -> $_vl"
        rm -rf "$_vl" && cp -r "$_src" "$_vl" || die "kopieren van libc mislukt"
        rm -f "$_vl/.os2-patches-applied"
    else
        echo "    libc 0.2.174 (OS/2) staat er al"
    fi

    # 3. OS/2-patch voor ClamAV's Rust-code en vendored crates
    #    Vendored bestanden met CRLF-regeleinden in de tarball worden
    #    in hun geheel vervangen (een patch faalt daar op OS/2).
    _rd=$KIT_DIR/clamav/replace
    for _f in $(cd "$_rd" && find . -type f | sed 's|^\./||'); do
        cp -f "$_rd/$_f" "$CLAMAVSRC/.cargo/vendor/$_f" \
            || die "vervangen van .cargo/vendor/$_f mislukt"
        echo "    vervangen: .cargo/vendor/$_f"
    done
    apply_patch_in "$CLAMAVSRC" "$_cp"
    for _fp in "$KIT_DIR"/patches/clamav-$CLAMAV_VERSION-os2-rust-fix*.patch; do
        [ -f "$_fp" ] && apply_patch_in "$CLAMAVSRC" "$_fp"
    done

    # 4. proc_macro-bibliotheek van mrustc (nodig voor thiserror, paste, ...)
    _j=""; [ "$JOBS" != 1 ] && _j="-j $JOBS"
    if [ ! -f "$OUTDIR/libproc_macro.rlib" ]; then
        say "libproc_macro bouwen (voor de proc-macro-crates)"
        run_logged clamav-procmacro "$MINICARGO_EXE" $_j --output-dir "$OUTDIR" lib/libproc_macro
    fi

    # 5. libclamav_rust en alle afhankelijkheden
    say "libclamav_rust bouwen (~100 crates; image/tiff/moxcms zijn groot - reken op uren)"
    # build-scripts die `rustc` willen starten krijgen een vaste uitvoer
    # (std kan op OS/2 nog geen processen starten); zie script-overrides\README.txt
    run_logged clamav-rust "$MINICARGO_EXE" $_j \
        --vendor-dir "$CLAMAVSRC/.cargo/vendor" \
        --script-overrides "$KIT_DIR/clamav/script-overrides" \
        --output-dir "$OUTDIR" \
        "$CLAMAVSRC/libclamav_rust"
    [ -f "$OUTDIR/libclamav_rust.rlib.o" ] || die "$OUTDIR/libclamav_rust.rlib.o ontbreekt"

    # 6. alles in een statische bibliotheek: alle crate-objecten (uit de .d-file),
    #    std en de shims voor een C-programma
    say "libclamav_rust.a samenstellen"
    $CC_OS2 -O2 -c "$KIT_DIR/support/rust_std_shims.c" -o "$OUTDIR/rust_std_shims.o" \
        || die "rust_std_shims.c compileren mislukt"
    _objs=$(tr -s ' \t\\\r' '\n\n\n\n' < "$OUTDIR/libclamav_rust.rlib.d" | sed -n '/\.rlib$/p' | sort -u | sed 's/$/.o/')
    _n=0
    for _o in $_objs; do
        [ -f "$_o" ] || die "object ontbreekt: $_o"
        _n=$((_n + 1))
    done
    # Korte member-namen (r001.o, ...): de a.out-linker van OS/2 kan niet met
    # lange namen zoals libclamav_rust.rlib.o in een archief.
    _ad=$OUTDIR/clamav-ar
    rm -rf "$_ad" && mkdir -p "$_ad" || die "kan $_ad niet maken"
    _i=0
    _members=""
    for _o in "$OUTDIR/libclamav_rust.rlib.o" $_objs "$OUTDIR/rust_std_shims.o" "$OUTDIR/rust_os2_compat.o"; do
        _i=$((_i + 1))
        _m=$(printf 'r%03d.o' $_i)
        cp "$_o" "$_ad/$_m" || die "kopieren van $_o mislukt"
        echo "$_m  $_o" >> "$_ad/members.txt"
        _members="$_members $_m"
    done
    rm -f "$OUTDIR/libclamav_rust.a"
    ( cd "$_ad" && ar rcs ../libclamav_rust.a $_members ) || die "ar mislukt"
    echo "    lijst van de members: $_ad/members.txt"
    cp "$KIT_DIR/clamav/clamav_rust.h" "$OUTDIR/clamav_rust.h"
    echo "    $OUTDIR/libclamav_rust.a ($_n crates + std + shims)"
    echo "    $OUTDIR/clamav_rust.h    (C-header, normaal door cbindgen gemaakt)"

    # 7. test vanuit C (zonder de rest van libclamav)
    say "clamav_rust_test.c linken met libclamav_rust.a"
    # eerst als C compileren (g++ zou een .c-bestand als C++ compileren),
    # dan met g++ linken (voor libgcc_eh / _Unwind_*)
    run_logged clamav-test-cc $CC_OS2 -O1 -I"$KIT_DIR/test" \
        -c "$KIT_DIR/test/clamav_rust_test.c" -o "$OUTDIR/clamav_rust_test.o"
    run_logged clamav-test-link g++ $OS2_LDFLAGS \
        "$OUTDIR/clamav_rust_test.o" "$OUTDIR/libclamav_rust.a" \
        -L"$OUTDIR" -lrust_os2 -lpthread -lsocket -lcx -lm \
        -o "$OUTDIR/clamav_rust_test.exe"
    say "uitvoeren (uitvoer ook in $LOGDIR/clamav-test-run.log):"
    if "$OUTDIR/clamav_rust_test.exe" 2>&1 | tee "$LOGDIR/clamav-test-run.log" | sed 's/^/    /'; then :; fi
    if grep -q "^GELUKT" "$LOGDIR/clamav-test-run.log"; then
        say "GELUKT - het Rust-deel van ClamAV $CLAMAV_VERSION werkt op OS/2"
    else
        die "clamav_rust_test.exe: niet alle tests geslaagd (zie hierboven)"
    fi
}


# --- ClamAV: de C-kant (libclamav, clamscan, freshclam, clamd, ...) -----------
# Na "clamav". CMake bouwt ClamAV met de kant-en-klare libclamav_rust.a
# (CLAMAV_RUST_PREBUILT) in plaats van cargo, statisch (geen DLL's).
CLAMAV_BUILD=${CLAMAV_BUILD:-$ROOT/clamav-build}
CLAMAV_PREFIX=${CLAMAV_PREFIX:-$ROOT/clamav-install}

# Map (zonder /include) van de header die gcc echt gebruikt, bv. h:/extras
dep_header_prefix() {
    printf '#include <%s>\n' "$1" | $CC_OS2 -E -x c - 2>/dev/null | tr '\\' '/' |
        sed -n "s|^# *[0-9]* \"\(.*\)/include/$1\".*|\1|p" | head -n 1
}

# Probeer bron $1 (die header $2 gebruikt) te linken met elke kandidaat.
# Volgorde van de mappen: eerst de RPM-map (%UNIXROOT%/usr/lib), dan de map
# naast de header die gcc standaard vindt, dan DEP_LIBDIRS. Bij elke
# bibliotheek in <x>/lib hoort de header uit <x>/include: die wordt naar een
# eigen map gekopieerd en met -I meegegeven, zodat bv. een header uit
# h:/extras (met _System) niet met een RPM-bibliotheek gemengd wordt.
# "-lxxx" en BUILTIN (geen extra bibliotheek) worden letterlijk geprobeerd.
# Met DEP_RUN=1 moet het programma ook starten en als laatste regel "OK..."
# printen (dan valt een bibliotheek af waarvan de DLL niet in LIBPATH staat).
# Print de gekozen kandidaat; de bijbehorende include-map staat daarna in
# <bron zonder .c>.inc (leeg = standaard).
dep_try_link() {
    _dt_src=$1; _dt_hdr=$2; shift 2
    _dt_pre=$(dep_header_prefix "$_dt_hdr")
    _dt_base=${_dt_src%.c}
    _dt_log=$_dt_base.log
    _dt_tried=""
    _dt_n=0
    : > "$_dt_base.inc"
    echo "standaard-header: ${_dt_pre:-?}/include/$_dt_hdr" > "$_dt_log"
    echo "mappen: ${UNIXROOT:+$UNIXROOT/usr/lib} /@unixroot/usr/lib $_dt_pre/lib ${DEP_LIBDIRS:-}" >> "$_dt_log"
    for _dt_c in "$@"; do
        case $_dt_c in
            BUILTIN) _dt_try="" ;;
            -l*)     _dt_try=$_dt_c ;;
            *)       _dt_try="" ;;
        esac
        if [ "$_dt_c" = BUILTIN ] || [ -n "$_dt_try" ]; then
            echo "== $_dt_c" >> "$_dt_log"
            if $CC_OS2 ${CFLAGS:-} ${LDFLAGS:-} -o "$_dt_base.exe" "$_dt_src" $_dt_try >> "$_dt_log" 2>&1 \
               && dep_run_ok; then
                echo "$_dt_c"; return 0
            fi
            continue
        fi
        for _dt_d in ${UNIXROOT:+"$UNIXROOT/usr/lib"} /@unixroot/usr/lib "$_dt_pre/lib" ${DEP_LIBDIRS:-}; do
          # kandidaat mag jokertekens bevatten, bv. *curl*_dll.a
          for _dt_f in $_dt_d/$_dt_c; do
            [ -f "$_dt_f" ] || continue
            case " $_dt_tried " in *" $_dt_f "*) continue ;; esac
            _dt_tried="$_dt_tried $_dt_f"
            # bijbehorende header?
            _dt_inc=
            _dt_hroot=${_dt_d%/lib}/include
            if [ "$_dt_hroot" != "$_dt_d/include" ] && [ -f "$_dt_hroot/$_dt_hdr" ]; then
                _dt_n=$((_dt_n + 1))
                _dt_inc=$_dt_base-inc$_dt_n
                rm -rf "$_dt_inc"; mkdir -p "$_dt_inc"
                case $_dt_hdr in
                    */*) cp -r "$_dt_hroot/${_dt_hdr%%/*}" "$_dt_inc/" ;;
                    *)   cp "$_dt_hroot/$_dt_hdr" "$_dt_inc/" ;;
                esac
                _dt_inc=$(cd "$_dt_inc" && pwd)
            fi
            if [ -n "$_dt_inc" ]; then _dt_hs="$_dt_hroot/$_dt_hdr"; else _dt_hs=standaard; fi
            echo "== $_dt_f (header: $_dt_hs)" >> "$_dt_log"
            if $CC_OS2 ${CFLAGS:-} ${_dt_inc:+-I$_dt_inc} ${LDFLAGS:-} -o "$_dt_base.exe" "$_dt_src" "$_dt_f" ${DEP_LIBS:-} >> "$_dt_log" 2>&1 \
               && dep_run_ok; then
                echo "$_dt_inc" > "$_dt_base.inc"
                echo "$_dt_f"; return 0
            fi
          done
        done
    done
    return 0
}

# hulp voor dep_try_link: met DEP_RUN=1 het testprogramma starten
dep_run_ok() {
    [ "${DEP_RUN:-0}" = 1 ] || return 0
    _dr_out=$("$_dt_base.exe" 2>&1)
    echo "   uitvoer: $_dr_out" >> "$_dt_log"
    case $(printf '%s\n' "$_dr_out" | tail -n 1) in
        OK*) return 0 ;;
    esac
    return 1
}

# include-map voor CMake: de gekopieerde header of anders de standaard
dep_inc_dir() {
    _di=$(cat "$1.inc" 2>/dev/null)
    if [ -n "$_di" ]; then echo "$_di"; return; fi
    _di=$(dep_header_prefix "$2")
    [ -n "$_di" ] && echo "$_di/include"
}

step_clamav_c() {
    need_root
    [ -f "$OUTDIR/libclamav_rust.a" ] || die "eerst: clamav (libclamav_rust.a ontbreekt)"
    [ -f "$CLAMAVSRC/CMakeLists.txt" ] || die "eerst: clamav ($CLAMAVSRC ontbreekt)"
    command -v cmake >/dev/null 2>&1 || die "cmake niet gevonden (yum install cmake)"
    _cp=$KIT_DIR/patches/clamav-$CLAMAV_VERSION-os2-c.patch
    [ -f "$_cp" ] || die "geen C-patch voor ClamAV $CLAMAV_VERSION ($_cp)"
    fix_stdatomic

    apply_patch_in "$CLAMAVSRC" "$_cp"
    # in numerieke volgorde (fix2 voor fix10; fix10 bouwt voort op fix9)
    for _fp in $(ls "$KIT_DIR"/patches/clamav-$CLAMAV_VERSION-os2-c-fix*.patch 2>/dev/null \
            | sed 's/.*-c-fix\([0-9]*\)\.patch$/\1 &/' | sort -n | cut -d' ' -f2-); do
        [ -f "$_fp" ] && apply_patch_in "$CLAMAVSRC" "$_fp"
    done

    _gen="Unix Makefiles"; _mk=make
    if command -v ninja >/dev/null 2>&1; then _gen=Ninja; _mk=ninja; fi
    _abs_out=$(cd "$OUTDIR" && pwd)

    # Header en bibliotheek moeten bij elkaar passen (bv. een eigen build in
    # h:/extras naast de RPM's in /@unixroot/usr). Probeer per kandidaat echt
    # een klein programma te linken en neem de eerste die werkt.
    _deps=""
    _t=$CLAMAV_BUILD/os2-deptest
    mkdir -p "$_t"
    say "bibliotheken voor bzip2, iconv en curl zoeken (testlink)"
    printf '#include <stdio.h>\n#include <bzlib.h>\nint main(void){bz_stream s; s.bzalloc=0; s.bzfree=0; s.opaque=0;\nif (BZ2_bzDecompressInit(&s,0,0) != BZ_OK) return 1; BZ2_bzDecompressEnd(&s);\nprintf("OK %%s\\n", BZ2_bzlibVersion()); return 0;}\n' > "$_t/bz.c"
    _lib=$(DEP_RUN=1 dep_try_link "$_t/bz.c" bzlib.h \
        libbz2_dll.a bz2_dll.a libbz2.a bz2.a bz2.lib libbz2.lib bz2.dll -lbz2)
    if [ -n "$_lib" ]; then
        echo "    bzip2: $_lib"
        _deps="$_deps -DBZIP2_LIBRARY_RELEASE=$_lib"
        _pre=$(dep_inc_dir "$_t/bz" bzlib.h)
        [ -n "$_pre" ] && _deps="$_deps -DBZIP2_INCLUDE_DIR=$_pre"
    else
        warn "bzip2: geen bibliotheek gevonden die start (zie $_t/bz.log)"
    fi
    printf '#include <stdio.h>\n#include <iconv.h>\nint main(void){iconv_t c=iconv_open("UTF-8","ISO-8859-1");\nif (c == (iconv_t)-1) return 1; iconv_close(c); printf("OK\\n"); return 0;}\n' > "$_t/ic.c"
    _lib=$(DEP_RUN=1 dep_try_link "$_t/ic.c" iconv.h \
        iconv_dll.a libiconv_dll.a iconv.a libiconv.a libiconv.lib iconv.lib -liconv BUILTIN)
    if [ "$_lib" = BUILTIN ]; then
        echo "    iconv: in de C-bibliotheek"
        _deps="$_deps -DIconv_IS_BUILT_IN=TRUE"
    elif [ -n "$_lib" ]; then
        echo "    iconv: $_lib"
        _deps="$_deps -DIconv_IS_BUILT_IN=FALSE -DIconv_LIBRARY=$_lib"
        _pre=$(dep_inc_dir "$_t/ic" iconv.h)
        [ -n "$_pre" ] && _deps="$_deps -DIconv_INCLUDE_DIR=$_pre"
    else
        warn "iconv: geen bibliotheek gevonden die start (zie $_t/ic.log)"
    fi

    # curl: niet alleen linken maar ook echt een (file://) download doen.
    # Een curl 8.x-build waarvan de interne wachtlus op OS/2 niet werkt, geeft
    # bij elke download fout 43 ("bad argument"); die wordt zo overgeslagen.
    # Meerdere URL-vormen (curl 7.x en 8.x lezen file:///E:/... verschillend)
    # plus een verbinding naar 127.0.0.1:1. Die laatste loopt door dezelfde
    # wachtlus als een echte download; "connection refused" (7) is dan goed.
    _abs_t=$(cd "$_t" && pwd)
    echo "curl-test" > "$_abs_t/cu.txt"
    case $_abs_t in
        /*) _cu_u1="file://$_abs_t/cu.txt"; _cu_u2="file://localhost$_abs_t/cu.txt"
            _cu_u3="$_cu_u1" ;;
        *)  _cu_u1="file:///$_abs_t/cu.txt"; _cu_u2="file://localhost/$_abs_t/cu.txt"
            _cu_u3="file://${_abs_t#?:}/cu.txt" ;;   # zonder stationsletter
    esac
    cat > "$_t/cu.c" <<EOF_CU
#include <stdio.h>
#include <curl/curl.h>
static size_t wr(char *p, size_t s, size_t n, void *u) { (void)p; (void)u; return s * n; }
static int probeer(const char *url, int netwerk)
{
    CURL *c; CURLcode r; int ok;
    c = curl_easy_init();
    if (!c) { printf("FOUT init\n"); return 0; }
    curl_easy_setopt(c, CURLOPT_URL, url);
    curl_easy_setopt(c, CURLOPT_WRITEFUNCTION, wr);
    curl_easy_setopt(c, CURLOPT_NOPROXY, "*");
    curl_easy_setopt(c, CURLOPT_CONNECTTIMEOUT, 10L);
    r = curl_easy_perform(c);
    ok = (r == CURLE_OK) || (netwerk && r == CURLE_COULDNT_CONNECT);
    printf("    %s: %d %s\n", url, (int)r, curl_easy_strerror(r));
    curl_easy_cleanup(c);
    return ok;
}
int main(void)
{
    int bestand, netwerk;
    curl_global_init(CURL_GLOBAL_ALL);
    bestand = probeer("$_cu_u1", 0) || probeer("$_cu_u2", 0) || probeer("$_cu_u3", 0);
    netwerk = probeer("http://127.0.0.1:1/", 1);
    printf("%s bestand=%d netwerk=%d (%s)\n", (bestand && netwerk) ? "OK" : "FOUT",
           bestand, netwerk, curl_version());
    return !(bestand && netwerk);
}
EOF_CU
    _lib=$(DEP_RUN=1 dep_try_link "$_t/cu.c" curl/curl.h \
        libcurl_dll.a curl_dll.a '*curl*_dll.a' libcurl.lib curl.lib '*curl*.lib' libcurl.a curl.a)
    if [ -n "$_lib" ]; then
        echo "    curl: $_lib ($(tail -n 1 "$_t/cu.log" | sed 's/^ *uitvoer: //'))"
        _deps="$_deps -DCURL_NO_CURL_CMAKE=ON -DCURL_LIBRARY=$_lib -DCURL_LIBRARY_RELEASE=$_lib"
        _pre=$(dep_inc_dir "$_t/cu" curl/curl.h)
        [ -n "$_pre" ] && _deps="$_deps -DCURL_INCLUDE_DIR=$_pre"
    else
        warn "curl: geen bibliotheek gevonden die een download doet (zie $_t/cu.log)"
    fi

    if [ "${CLAMAV_DLL:-1}" = 1 ]; then
        # libclamav (met unrar, mspack en het Rust-deel) en libfreshclam als
        # DLL; emxexp exporteert alle functies (patch c-fix8)
        _libmode="-DENABLE_SHARED_LIB=ON -DENABLE_STATIC_LIB=ON -DOS2_USE_C_EMXEXP=ON -DOS2_USE_CXX_EMXEXP=ON"
        say "ClamAV wordt als DLL gebouwd (CLAMAV_DLL=1)"
        clamav_check_dot_libpath
        # de C-functies van het Rust-deel ook uit de libclamav-DLL
        # exporteren (patch c-fix10): dan hoeven libfreshclam, sigtool en
        # clambc geen eigen kopie van libclamav_rust.a mee te linken
        _rexp=$_abs_out/clamav_rust.exports
        clamav_rust_exports "$_abs_out" > "$_rexp"
        if [ -s "$_rexp" ]; then
            echo "    Rust-functies die libclamav exporteert: $(wc -l < "$_rexp" | tr -d ' \r')"
            _libmode="$_libmode -DCLAMAV_RUST_EXPORTS=$_rexp"
        else
            warn "geen Rust-functies gevonden in $_abs_out/clamav_rust.h (oude manier: eigen kopie)"
        fi
    else
        _libmode="-DENABLE_SHARED_LIB=OFF -DENABLE_STATIC_LIB=ON"
        say "ClamAV wordt statisch gebouwd (CLAMAV_DLL=0)"
    fi
    say "CMake configureren ($_gen) in $CLAMAV_BUILD"
    mkdir -p "$CLAMAV_BUILD"
    run_logged clamav-c-cmake cmake -S "$CLAMAVSRC" -B "$CLAMAV_BUILD" -G "$_gen" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="$CLAMAV_PREFIX" \
        -DCMAKE_C_FLAGS="-O2 -msse2 -mfpmath=sse" \
        -DCMAKE_CXX_FLAGS="-O2 -msse2 -mfpmath=sse" \
        -DCMAKE_EXE_LINKER_FLAGS="$OS2_LDFLAGS $CLAMAV_RT_LDFLAGS -L$_abs_out" \
        -DCMAKE_SHARED_LINKER_FLAGS="$OS2_DLL_LDFLAGS $CLAMAV_RT_LDFLAGS -L$_abs_out" \
        -DCLAMAV_RUST_PREBUILT="$_abs_out" \
        "-DCLAMAV_RUST_LINK_LIBS=rust_os2;pthread;socket;cx;m" \
        $_libmode \
        -DENABLE_TESTS=OFF -DENABLE_MILTER=OFF -DENABLE_CLAMONACC=OFF \
        -DENABLE_SYSTEMD=OFF -DENABLE_MAN_PAGES=OFF -DENABLE_DOXYGEN=OFF \
        -DENABLE_UNRAR=ON -DBYTECODE_RUNTIME=interpreter \
        $_deps ${CLAMAV_CMAKE_EXTRA:-}

    say "bouwen (ClamAV C/C++, een paar honderd bestanden)"
    _j=""; [ "$JOBS" != 1 ] && _j="-j $JOBS"
    run_logged clamav-c-build $_mk -C "$CLAMAV_BUILD" $_j
    for _p in clamscan/clamscan freshclam/freshclam sigtool/sigtool clamd/clamd clamdscan/clamdscan clamconf/clamconf; do
        if [ -f "$CLAMAV_BUILD/$_p.exe" ]; then
            echo "    ok   $_p.exe"
        else
            warn "ontbreekt: $_p.exe"
        fi
    done
    [ -f "$CLAMAV_BUILD/clamscan/clamscan.exe" ] || die "clamscan.exe niet gebouwd"
    # welke DLL's gebruikt clamscan.exe? (met -static-libgcc hoort GCC1 er niet bij)
    if $CC_OS2 -O2 -o "$CLAMAV_BUILD/os2-lximports.exe" "$KIT_DIR/support/lximports.c" > /dev/null 2>&1; then
        echo "    clamscan.exe gebruikt: $("$CLAMAV_BUILD/os2-lximports.exe" "$CLAMAV_BUILD/clamscan/clamscan.exe" \
            | tr -d '\r' | cut -f2 | sort -u | tr '\r\n' '  ')"
        # controle: geen enkel ClamAV-programma of -DLL mag GCC1.DLL importeren
        _gcc1=
        for _x in $(find "$CLAMAV_BUILD" \( -iname '*.exe' -o -iname '*.dll' \) ! -name 'os2-*' 2>/dev/null); do
            if "$CLAMAV_BUILD/os2-lximports.exe" "$_x" 2>/dev/null | cut -f2 | tr -d '\r' | grep -qiw '^GCC1'; then
                _gcc1="$_gcc1 ${_x#$CLAMAV_BUILD/}"
            fi
        done
        if [ -n "$_gcc1" ]; then
            warn "importeert nog GCC1.DLL (CLAMAV_RT_LDFLAGS='$CLAMAV_RT_LDFLAGS'):$_gcc1"
        else
            echo "    ok   geen GCC1.DLL-import (libgcc statisch)"
        fi
    fi
    _dlls=
    if [ "${CLAMAV_DLL:-1}" = 1 ]; then
        _dlls=$(clamav_list_dlls "$CLAMAV_BUILD")
        [ -n "$_dlls" ] || die "geen DLL's gevonden in $CLAMAV_BUILD (CLAMAV_DLL=1)"
        clamav_highmem $_dlls
        for _d in $_dlls; do
            echo "    DLL  ${_d#$CLAMAV_BUILD/} ($(du -k "$_d" | cut -f1) KB)"
            cp "$_d" "$CLAMAV_BUILD/clamscan/"
        done
        echo "    clamscan.exe: $(du -k "$CLAMAV_BUILD/clamscan/clamscan.exe" | cut -f1) KB"
    fi

    # test: EICAR (md5-handtekening) en de PNG (fuzzy hash, via de Rust-code)
    say "test: clamscan op EICAR en een PNG (fuzzy_img via Rust)"
    _t=$CLAMAV_BUILD/os2-test
    rm -rf "$_t" && mkdir -p "$_t/db" "$_t/files" || die "kan $_t niet maken"
    printf 'X5O!P%%@AP[4\\PZX54(P^)7CC)7}$EICAR-STANDARD-ANTIVIRUS-TEST-FILE!$H+H*' > "$_t/files/eicar.com"
    cp "$KIT_DIR/test/clamav/test.png" "$_t/files/plaatje.png"
    cp "$KIT_DIR/test/clamav/test.bmp" "$_t/files/plaatje.bmp"
    echo "schoon bestand" > "$_t/files/schoon.txt"
    echo "44d88612fea8a8f36de82e1278abb02f:68:Os2.Test.Eicar" > "$_t/db/os2test.hdb"
    echo "Os2.Test.FuzzyPng;Engine:150-255,Target:0;0;fuzzy_img#a2251515f24c7e5f" > "$_t/db/os2test.ldb"
    # vanuit de map van clamscan.exe (daar staan bij CLAMAV_DLL=1 de DLL's)
    ( cd "$CLAMAV_BUILD/clamscan" && ./clamscan.exe -d "$_t/db" "$_t/files" ) 2>&1 \
        | tee "$LOGDIR/clamav-c-test.log" | sed 's/^/    /'
    if grep -q "eicar.com: Os2.Test.Eicar.UNOFFICIAL FOUND" "$LOGDIR/clamav-c-test.log" &&
       grep -q "plaatje.png: Os2.Test.FuzzyPng.UNOFFICIAL FOUND" "$LOGDIR/clamav-c-test.log" &&
       grep -q "plaatje.bmp: OK" "$LOGDIR/clamav-c-test.log" &&
       grep -q "schoon.txt: OK" "$LOGDIR/clamav-c-test.log"; then
        say "GELUKT - clamscan (ClamAV $CLAMAV_VERSION) werkt op OS/2"
        echo "    installeren kan met: $_mk -C $CLAMAV_BUILD install  (naar $CLAMAV_PREFIX)"
    else
        die "clamscan-test niet zoals verwacht (zie $LOGDIR/clamav-c-test.log)"
    fi
}


# --- ClamAV als DLL (CLAMAV_DLL=1) ---------------------------------------------
# De DLL's van ClamAV zelf (libclamav met het Rust-deel, libfreshclam) staan
# niet in LIBPATH. Het script kopieert ze naast de programma's en start de
# programma's vanuit die map: dat werkt als LIBPATH in CONFIG.SYS "." bevat
# (standaard in ArcaOS).
clamav_check_dot_libpath() {
    _boot=
    for _v in "${OS2_SHELL:-}" "${COMSPEC:-}"; do
        case $_v in [A-Za-z]:*) _boot=$(echo "$_v" | cut -c1-2); break ;; esac
    done
    [ -n "$_boot" ] && [ -f "$_boot/CONFIG.SYS" ] || return 0
    tr -d '\r' < "$_boot/CONFIG.SYS" | grep -i '^ *LIBPATH *=' | tail -n 1 \
        | sed 's/^[^=]*=//' | tr ';' '\n' | grep -qx ' *\. *' \
        || warn "LIBPATH in $_boot/CONFIG.SYS bevat geen \".\": de ClamAV-DLL's worden dan niet gevonden"
}

# alle ClamAV-DLL's in een map (build- of installatiemap), een per regel
clamav_list_dlls() {
    find "$1" -maxdepth 3 -iname '*.dll' 2>/dev/null \
        | grep -iv '/os2-deptest/\|/clamscan/\|/os2-test/' | sort
}

# DLL's "code hoog" markeren zodra ze gebouwd zijn (standaard aan bij
# CLAMAV_DLL=1; uitzetten met CLAMAV_HIGHMEM=0). Alleen de code, nooit de data.
# namen van de C-functies van het Rust-deel (clamav_rust.h), alleen die ook
# echt in libclamav_rust.a staan (nm, als dat er is). $1 = map met beide.
clamav_rust_exports() {
    [ -f "$1/clamav_rust.h" ] || return 0
    _re_h=$(tr -d '\r' < "$1/clamav_rust.h" \
        | grep -E '^[A-Za-z_][A-Za-z0-9_ *]*[ *][A-Za-z_][A-Za-z0-9_]*\(' \
        | grep -Ev '^(extern|typedef|static|#)' \
        | sed -E 's/^[^(]*[ *]([A-Za-z_][A-Za-z0-9_]*)\(.*/\1/' | sort -u)
    _re_nm=
    if command -v nm >/dev/null 2>&1 && [ -f "$1/libclamav_rust.a" ]; then
        _re_nm=$(nm -g "$1/libclamav_rust.a" 2>/dev/null | tr -d '\r' \
            | awk '$2 ~ /^[TD]$/ { print $3 }' | sed 's/^_//' | sort -u)
    fi
    for _re_n in $_re_h; do
        if [ -n "$_re_nm" ]; then
            printf '%s\n' "$_re_nm" | grep -qx "$_re_n" || continue
        fi
        echo "$_re_n"
    done
}

clamav_highmem() {
    [ "${CLAMAV_HIGHMEM:-1}" = 1 ] || return 0
    command -v highmem >/dev/null 2>&1 || { warn "highmem niet gevonden (yum install highmem)"; return 0; }
    for _hd in "$@"; do
        highmem -c "$_hd" > /dev/null 2>&1 && echo "    highmem -c: ${_hd##*/}" \
            || warn "highmem -c $_hd mislukt"
    done
}

# --- ClamAV: installeren + echte database (freshclam) + scannen ---------------
CLAMAV_DBDIR=${CLAMAV_DBDIR:-$CLAMAV_PREFIX/share/clamav}

clamav_write_testfiles() {
    rm -rf "$1" && mkdir -p "$1" || die "kan $1 niet maken"
    printf 'X5O!P%%@AP[4\\PZX54(P^)7CC)7}$EICAR-STANDARD-ANTIVIRUS-TEST-FILE!$H+H*' > "$1/eicar.com"
    cp "$KIT_DIR/test/clamav/test.png" "$1/plaatje.png"
    echo "schoon bestand" > "$1/schoon.txt"
}

step_clamav_db() {
    need_root
    [ -f "$CLAMAV_BUILD/clamscan/clamscan.exe" ] || die "eerst: clamav-c"
    _mk=make; command -v ninja >/dev/null 2>&1 && [ -f "$CLAMAV_BUILD/build.ninja" ] && _mk=ninja

    say "installeren naar $CLAMAV_PREFIX"
    run_logged clamav-install $_mk -C "$CLAMAV_BUILD" install
    _bin=$CLAMAV_PREFIX/bin
    # DLL-build: CMake installeert de DLL's in lib/; de programma's vinden ze
    # naast zich (bin/, en "." in LIBPATH)
    _idlls=$(ls "$CLAMAV_PREFIX"/lib/*.[dD][lL][lL] 2>/dev/null)
    if [ -n "$_idlls" ]; then
        # (de DLL's zijn bij clamav-c al met highmem -c gemarkeerd)
        for _d in $_idlls; do
            cp "$_d" "$_bin/" && echo "    DLL ${_d##*/} -> bin/"
        done
    fi
    cd "$_bin" || die "kan niet naar $_bin"
    mkdir -p "$CLAMAV_PREFIX/etc" "$CLAMAV_DBDIR" || die "kan mappen niet maken"

    _fc=$CLAMAV_PREFIX/etc/freshclam.conf
    if [ ! -f "$_fc" ]; then
        say "freshclam.conf schrijven"
        cat > "$_fc" <<EOF_FC
# freshclam.conf voor OS/2 (gemaakt door build-os2.sh)
DatabaseDirectory $CLAMAV_DBDIR
DatabaseMirror database.clamav.net
UpdateLogFile $CLAMAV_PREFIX/freshclam.log
LogTime yes
EOF_FC
    else
        echo "    $_fc bestaat al (niet overschreven)"
    fi

    say "virusdatabase downloaden met freshclam (eerste keer ~250 MB)"
    run_logged clamav-freshclam "$_bin/freshclam.exe" --config-file="$_fc" --stdout
    ls -l "$CLAMAV_DBDIR" | sed 's/^/    /'
    ls "$CLAMAV_DBDIR" | grep -q '^main\.c[lv]d$' || die "main.cvd/main.cld ontbreekt na freshclam"
    ls "$CLAMAV_DBDIR" | grep -q '^daily\.c[lv]d$' || die "daily.cvd/daily.cld ontbreekt na freshclam"

    say "scannen met de echte database (laden kost even tijd en geheugen)"
    _t=$CLAMAV_PREFIX/os2-scantest
    clamav_write_testfiles "$_t"
    _s0=$(date +%s)
    "$_bin/clamscan.exe" -d "$CLAMAV_DBDIR" "$_t" 2>&1 | tee "$LOGDIR/clamav-db-scan.log" | sed 's/^/    /'
    _s1=$(date +%s)
    echo "    tijd: $((_s1 - _s0)) s"
    if grep -q "eicar.com: .*FOUND" "$LOGDIR/clamav-db-scan.log" &&
       grep -q "schoon.txt: OK" "$LOGDIR/clamav-db-scan.log"; then
        say "GELUKT - freshclam en clamscan werken met de echte database"
        echo "    voortaan bijwerken: $_bin/freshclam.exe --config-file=$_fc"
    else
        die "scan met de echte database niet zoals verwacht (zie $LOGDIR/clamav-db-scan.log)"
    fi
}

# --- ClamAV: clamd starten en testen met clamdscan ----------------------------
step_clamav_clamd() {
    need_root
    _bin=$CLAMAV_PREFIX/bin
    # clamd wordt door ClamAV in sbin/ geinstalleerd, clamdscan in bin/
    _clamd=
    for _f in "$CLAMAV_PREFIX/sbin/clamd.exe" "$_bin/clamd.exe"; do
        [ -f "$_f" ] && { _clamd=$_f; break; }
    done
    [ -n "$_clamd" ] || die "clamd.exe niet gevonden in $CLAMAV_PREFIX/sbin of bin (eerst: clamav-db)"
    [ -f "$_bin/clamdscan.exe" ] || die "clamdscan.exe niet gevonden in $_bin (eerst: clamav-db)"
    ls "$CLAMAV_DBDIR" 2>/dev/null | grep -q '^daily\.c[lv]d$' || die "eerst: clamav-db (database ontbreekt)"
    # DLL-build: vanuit bin/ starten, daar staan de ClamAV-DLL's
    ls "$_bin"/*.[dD][lL][lL] >/dev/null 2>&1 && { cd "$_bin" || die "kan niet naar $_bin"; }

    _cc=$CLAMAV_PREFIX/etc/clamd-os2test.conf
    say "clamd-os2test.conf schrijven"
    cat > "$_cc" <<EOF_CC
# clamd-configuratie voor de test op OS/2 (gemaakt door build-os2.sh)
# LocalSocket wordt op OS/2 \\socket\\tmp\\clamd.sock (geen bestand)
LocalSocket /tmp/clamd.sock
# ook TCP (zoals mailplugins gebruiken); poort: CLAMD_TCP_PORT
TCPSocket ${CLAMD_TCP_PORT:-3310}
TCPAddr 127.0.0.1
DatabaseDirectory $CLAMAV_DBDIR
Foreground yes
LogFile $LOGDIR/clamd.log
LogTime yes
LogVerbose yes
EOF_CC
    # clamdscan-configuratie die alleen TCP kent (om TCP apart te testen)
    _ct=$CLAMAV_PREFIX/etc/clamd-os2test-tcp.conf
    cat > "$_ct" <<EOF_CT
# alleen TCP, voor de clamdscan-test (gemaakt door build-os2.sh)
TCPSocket ${CLAMD_TCP_PORT:-3310}
TCPAddr 127.0.0.1
EOF_CT

    say "clamd starten (database laden duurt even)"
    rm -f "$LOGDIR/clamd.log"
    "$_clamd" --config-file="$_cc" > "$LOGDIR/clamd-stdout.log" 2>&1 &
    _pid=$!
    echo "    clamd pid $_pid"

    if ! "$_bin/clamdscan.exe" --config-file="$_cc" --ping 120:2 2>&1 | sed 's/^/    /'; then
        kill $_pid 2>/dev/null
        tail -n 20 "$LOGDIR/clamd.log" 2>/dev/null | sed 's/^/    clamd.log: /'
        die "clamd antwoordt niet op PING (zie $LOGDIR/clamd.log en clamd-stdout.log)"
    fi

    _t=$CLAMAV_PREFIX/os2-scantest
    clamav_write_testfiles "$_t"
    _ok=1
    say "clamdscan (clamd opent de bestanden zelf)"
    "$_bin/clamdscan.exe" --config-file="$_cc" "$_t" 2>&1 | tee "$LOGDIR/clamdscan.log" | sed 's/^/    /'
    grep -q "eicar.com: .*FOUND" "$LOGDIR/clamdscan.log" || _ok=0
    say "clamdscan --stream (bestanden via de socket naar clamd)"
    "$_bin/clamdscan.exe" --config-file="$_cc" --stream "$_t" 2>&1 | tee "$LOGDIR/clamdscan-stream.log" | sed 's/^/    /'
    grep -q "eicar.com: .*FOUND" "$LOGDIR/clamdscan-stream.log" || _ok=0

    say "clamdscan via TCP 127.0.0.1:${CLAMD_TCP_PORT:-3310} (SCAN en INSTREAM)"
    "$_bin/clamdscan.exe" --config-file="$_ct" "$_t" 2>&1 | tee "$LOGDIR/clamdscan-tcp.log" | sed 's/^/    /'
    grep -q "eicar.com: .*FOUND" "$LOGDIR/clamdscan-tcp.log" || _ok=0
    "$_bin/clamdscan.exe" --config-file="$_ct" --stream "$_t" 2>&1 | tee "$LOGDIR/clamdscan-tcp-stream.log" | sed 's/^/    /'
    grep -q "eicar.com: .*FOUND" "$LOGDIR/clamdscan-tcp-stream.log" || _ok=0

    # ruwe clamd-antwoorden via REXX/RXSOCK (zoals een mailplugin praat)
    if [ -n "${COMSPEC:-}" ] && [ -f "$KIT_DIR/clamav/tools/clamdtest.cmd" ]; then
        say "clamdtest.cmd (REXX): ruwe antwoorden van clamd via TCP"
        _rx=$(echo "$KIT_DIR/clamav/tools/clamdtest.cmd" | tr '/' '\\')
        _ef=$(echo "$_t/eicar.com" | tr '/' '\\')
        "$COMSPEC" /c "$_rx $_ef 127.0.0.1 ${CLAMD_TCP_PORT:-3310}" 2>&1 | tr -d '\r' \
            | tee "$LOGDIR/clamdtest.log" | sed 's/^/    /'
    fi

    say "clamd stoppen"
    kill $_pid 2>/dev/null
    sleep 2
    tail -n 5 "$LOGDIR/clamd.log" 2>/dev/null | sed 's/^/    clamd.log: /'

    if [ $_ok = 1 ]; then
        say "GELUKT - clamd en clamdscan werken op OS/2 (lokale socket en TCP)"
    else
        die "clamdscan vond EICAR niet (zie $LOGDIR/clamdscan*.log en clamd.log)"
    fi
}

# --- clamav-package: verspreidbaar zip-pakket met install.cmd ----------------
# zoek een DLL (naam zonder .DLL) in de LIBPATH-mappen; print het pad met de
# echte schrijfwijze van de bestandsnaam (OS/2 vindt ook LIBCN0.DLL als het
# bestand libcn0.dll heet, maar rpm -qf vergelijkt hoofdlettergevoelig)
pkg_find_dll() {
    _fd_old=$IFS; IFS=';'
    for _fd_d in $PKG_LIBPATH; do
        IFS=$_fd_old
        # [ -f ] is op OS/2 niet hoofdlettergevoelig: eerst zonder fork
        # testen, pas daarna de echte schrijfwijze opzoeken (voor rpm)
        if [ -n "$_fd_d" ] && [ -f "$_fd_d/$1.dll" ]; then
            _fd_n=$(ls "$_fd_d" 2>/dev/null | tr -d '\r' | grep -ix "$1\.dll" | head -n 1)
            if [ -n "$_fd_n" ] && [ -f "$_fd_d/$_fd_n" ]; then
                echo "$_fd_d/$_fd_n"; return 0
            fi
        fi
        IFS=';'
    done
    IFS=$_fd_old
    return 1
}

# naam van het RPM-pakket waar een bestand bij hoort (leeg als geen).
# Alle schrijfwijzen (zoals gevonden, kleine letters, /@unixroot-pad) gaan in
# EEN rpm-aanroep: rpm opent zijn database per aanroep en dat is traag.
pkg_rpm_owner() {
    [ -n "$PKG_RPM" ] || return 0
    _ro_p=$(echo "$1" | tr '\\' '/')
    _ro_dir=${_ro_p%/*}; _ro_f=${_ro_p##*/}
    _ro_lc=$_ro_dir/$(echo "$_ro_f" | tr 'A-Z' 'a-z')
    set --
    for _ro_try in "$_ro_p" "$_ro_lc"; do
        set -- "$@" "$_ro_try" \
            "$(echo "$_ro_try" | sed "s|^[A-Za-z]:/usr/|/@unixroot/usr/|")" \
            "$(echo "$_ro_try" | sed "s|^${UNIXROOT:-@@@}/|/@unixroot/|I")"
    done
    _ro_out=$("$PKG_RPM" -qf --qf '%{NAME}\n' "$@" 2>&1 | tr -d '\r')
    printf '%s\n' "$_ro_out" | sort -u | sed "s|^|      rpm -qf $_ro_lc: |" >> "$PKG_LOG"
    printf '%s\n' "$_ro_out" | grep -v '[ :]' | grep -v '^$' | head -n 1
    return 0
}

# Gedeelde voorbereiding voor de pakket-stappen: lximports bouwen, het
# DLL-zoekpad (BEGINLIBPATH, LIBPATH uit CONFIG.SYS, ENDLIBPATH, unixroot)
# en rpm. $1 = werkmap, $2 = logbestand.
pkg_setup() {
    PKG_LOG=$2
    PKG_LXI=$1/lximports.exe
    $CC_OS2 -O2 -o "$PKG_LXI" "$KIT_DIR/support/lximports.c" > "$LOGDIR/lximports.log" 2>&1 \
        || { cat "$LOGDIR/lximports.log"; die "lximports bouwen mislukt"; }
    _boot=
    for _v in "${OS2_SHELL:-}" "${COMSPEC:-}" "${SYSTEM_INI:-}"; do
        case $_v in [A-Za-z]:*) _boot=$(echo "$_v" | cut -c1-2); break ;; esac
    done
    _lp=
    if [ -n "$_boot" ] && [ -f "$_boot/CONFIG.SYS" ]; then
        _lp=$(tr -d '\r' < "$_boot/CONFIG.SYS" | sed -n 's/^[Ll][Ii][Bb][Pp][Aa][Tt][Hh][ ]*=[ ]*//p' | tail -n 1)
    fi
    PKG_LIBPATH=$(echo "$CLAMAV_PREFIX/bin;$CLAMAV_PREFIX/lib;${BEGINLIBPATH:-};$_lp;${ENDLIBPATH:-};${UNIXROOT:+$UNIXROOT/usr/lib};/@unixroot/usr/lib;${DEP_LIBDIRS:-}" \
        | tr '\\' '/' | tr ' ' ';')
    echo "    zoekpad: $PKG_LIBPATH" > "$PKG_LOG"
    PKG_RPM=$(command -v rpm 2>/dev/null)
    [ "${PKG_NORPM:-0}" = 1 ] && PKG_RPM=
    if [ -n "$PKG_RPM" ]; then
        echo "    rpm: $PKG_RPM" >> "$PKG_LOG"
    else
        warn "rpm niet gevonden: alle DLL's zouden meegeleverd worden"
    fi
}

# Qt-plugins naast een Qt-programma zetten ($1 = bin-map, $2 = programma).
# Qt laadt platforms\*.dll pas tijdens het draaien, lximports ziet ze dus
# niet; Qt zoekt ze ook naast het programma. Map: QT_PLUGINS_DIR of
# <Qt>\plugins naast de map met de Qt Core-DLL.
pkg_qt_plugins() {
    _qtplug=${QT_PLUGINS_DIR:-}
    if [ -z "$_qtplug" ]; then
        _qtcore=$("$PKG_LXI" "$2" 2>/dev/null | tr -d '\r' | cut -f2 | grep -i '^QT[56]C' | head -n 1)
        if [ -n "$_qtcore" ]; then
            _qtp=$(pkg_find_dll "$_qtcore")
            if [ -n "$_qtp" ]; then
                _qtprefix=${_qtp%/*}; _qtprefix=${_qtprefix%/*}
                _qtplug=$_qtprefix/plugins
            fi
        fi
    fi
    _qtplug=$(echo "$_qtplug" | tr '\\' '/')
    if [ -n "$_qtplug" ] && [ -d "$_qtplug/platforms" ]; then
        for _sub in platforms styles; do
            if ls "$_qtplug/$_sub"/*.[dD][lL][lL] >/dev/null 2>&1; then
                mkdir -p "$1/$_sub"
                cp "$_qtplug/$_sub"/*.[dD][lL][lL] "$1/$_sub/"
            fi
        done
        echo "    Qt-plugins: $_qtplug (platforms, styles)"
    else
        die "Qt-plugins niet gevonden (zonder platform-plugin start het programma niet): set QT_PLUGINS_DIR=h:/usr/qt6-683/plugins"
    fi
}

# DLL-afhankelijkheden van de bestanden $3... bepalen. DLL's uit een RPM
# komen in $2 (rpm.txt-lijst), andere gaan mee naar $1 (bin-map).
# Zet PKG_YUM, PKG_BUNDLED en schrijft $1/../REQUIREMENTS.txt niet zelf.
pkg_dlls() {
    _bindir=$1; _rpmlist=$2; shift 2
    : > "$_rpmlist"
    # cache van de rpm-uitkomsten; opnieuw na yum (rpm-database nieuwer) of
    # met set PKG_RECHECK=1
    PKG_CACHE=$ROOT/pkg-rpm.cache
    _rpmdb=${UNIXROOT:+$UNIXROOT/var/lib/rpm}
    [ -d "$_rpmdb" ] || _rpmdb=/@unixroot/var/lib/rpm
    if [ "${PKG_RECHECK:-0}" = 1 ]; then
        rm -f "$PKG_CACHE"
    elif [ -f "$PKG_CACHE" ] && [ -d "$_rpmdb" ] \
            && [ -n "$(find "$_rpmdb" -type f -newer "$PKG_CACHE" 2>/dev/null | head -n 1)" ]; then
        echo "    rpm-database veranderd: DLL-controle opnieuw"
        rm -f "$PKG_CACHE"
    fi
    _tab=$(printf '\t'); _cr=$(printf '\r'); _nl='
'
    _cache=$_nl
    if [ -f "$PKG_CACHE" ]; then
        echo "    rpm-uitkomsten uit $PKG_CACHE (opnieuw: set PKG_RECHECK=1)"
        _cache="$_nl$(tr -d '\r' < "$PKG_CACHE")$_nl"
    fi
    _todo=$("$PKG_LXI" "$@" 2>>"$PKG_LOG" | tr -d '\r' | cut -f2 | sort -u)
    _seen=" "; PKG_BUNDLED=; PKG_OWN=; PKG_EXTERNAL=; _missing=
    while [ -n "$_todo" ]; do
        _next=
        for _d in $_todo; do
            # kLIBC-tools schrijven in tekstmodus CRLF; een CR mag nooit in
            # de naam blijven (anders: "LIBCN0<CR>: NIET GEVONDEN")
            _d=${_d%"$_cr"}
            [ -n "$_d" ] || continue
            case "$_seen" in *" $_d "*) continue ;; esac
            _seen="$_seen$_d "
            printf '    %s ...\r' "$_d"
            case $_d in
                DOSCALLS|DOSCALL1|KBDCALLS|VIOCALLS|MOUCALLS|MSG|NLS|SESMGR|QUECALLS|PMWIN|PMGPI|PMSHAPI|PMSPL|PMCTLS|SO32DLL|TCP32DLL|TCPIP32)
                    echo "    $_d: systeem" >> "$PKG_LOG"; continue ;;
            esac
            # DLL's die de gebruiker zelf installeert (bv. Paul's Qt 6): niet
            # meeleveren en hun afhankelijkheden niet volgen
            if [ -n "${PKG_EXTERNAL_RE:-}" ] && echo "$_d" | grep -Eq "$PKG_EXTERNAL_RE"; then
                echo "    $_d: extern (niet meegeleverd)" >> "$PKG_LOG"
                PKG_EXTERNAL="$PKG_EXTERNAL $_d"
                continue
            fi
            _p=$(pkg_find_dll "$_d")
            if [ -z "$_p" ]; then
                echo "    $_d: NIET GEVONDEN" >> "$PKG_LOG"
                _missing="$_missing $_d"; continue
            fi
            case $(echo "$_p" | tr 'a-z' 'A-Z') in
                */OS2/DLL/*|*/OS2/*|*/MPTN/DLL/*|*/IBMCOM/*|*/ECS/DLL/*|*/TCPIP/DLL/*)
                    echo "    $_d: systeem ($_p)" >> "$PKG_LOG"; continue ;;
            esac
            # eigen DLL van ClamAV (DLL-build): altijd mee, geen RPM
            case $_p in
                "$CLAMAV_PREFIX"/*)
                    echo "    $_d: ClamAV ($_p)" >> "$PKG_LOG"
                    cp "$_p" "$_bindir/" || die "kopieren van $_p mislukt"
                    PKG_OWN="$PKG_OWN ${_p##*/}"
                    _next="$_next $("$PKG_LXI" "$_p" 2>/dev/null | tr -d '\r' | cut -f2 | tr '\r\n' '  ')"
                    continue ;;
            esac
            # rpm is traag: uitkomst per DLL-pad bewaren in PKG_CACHE
            # (opzoeken zonder fork: kLIBC-sh houdt niet van honderden forks)
            case "$_cache" in
                *"$_nl$_p$_tab"*)
                    _cl=${_cache#*"$_nl$_p$_tab"}; _cl=${_cl%%"$_nl"*}
                    _rpm=${_cl%%"$_tab"*}; _rv=${_cl#*"$_tab"} ;;
                *) _cl= ;;
            esac
            if [ -n "$_cl" ]; then
                :
            else
                _rpm=$(pkg_rpm_owner "$_p"); _rv=
                if [ -n "$_rpm" ]; then
                    _rv=$("$PKG_RPM" -q --qf '%{VERSION}-%{RELEASE}' "$_rpm" 2>/dev/null | tr -d '\r' | head -n 1)
                    case $_rv in ""|*" "*) _rv=? ;; esac
                fi
                [ -n "$PKG_RPM" ] && printf '%s\t%s\t%s\n' "$_p" "$_rpm" "$_rv" >> "$PKG_CACHE"
            fi
            if [ -n "$_rpm" ]; then
                echo "    $_d: RPM $_rpm $_rv ($_p)" >> "$PKG_LOG"
                echo "$_d $_rpm $_rv" >> "$_rpmlist"
            else
                echo "    $_d: meegeleverd ($_p)" >> "$PKG_LOG"
                cp "$_p" "$_bindir/" || die "kopieren van $_p mislukt"
                PKG_BUNDLED="$PKG_BUNDLED $_d"
                _next="$_next $("$PKG_LXI" "$_p" 2>/dev/null | tr -d '\r' | cut -f2 | tr '\r\n' '  ')"
            fi
        done
        _todo=$_next
    done
    printf '%40s\r' ''
    sed 's/^/  /' "$PKG_LOG" | grep -v "zoekpad\|rpm -qf\|    rpm:"
    _pkgs=$(cut -d' ' -f2 "$_rpmlist" | sort -u | tr '\r\n' '  ' | tr -s ' ' | sed 's/ *$//')
    PKG_YUM="yum install $_pkgs"
    [ -n "$_pkgs" ] || PKG_YUM="(no extra packages needed)"
    [ -n "$PKG_BUNDLED" ] && warn "meegeleverd in bin\\ (geen RPM gevonden):$PKG_BUNDLED"
    [ -n "$_missing" ] && warn "niet gevonden (controleer zelf):$_missing"
    return 0
}

# REQUIREMENTS.txt schrijven: $1 = bestand, $2 = titel, $3 = rpm-lijst
pkg_requirements() {
    {
        echo "$2 - required packages"
        echo "$2 - required packages" | sed 's/./=/g'
        echo ""
        echo "Install with:"
        echo "    $PKG_YUM"
        echo ""
        echo "DLL            RPM package          built with version"
        sort -u "$3" | awk '{ printf "%-14s %-20s %s\n", $1, $2, $3 }'
        echo ""
        echo "If a program does not start (SYS2070 or SYS1804), one of these packages"
        echo "is probably older than the version it was built with. Update them with:"
        echo "    $(echo "$PKG_YUM" | sed 's/yum install/yum upgrade/')"
        if [ -n "$PKG_EXTERNAL" ]; then
            echo ""
            echo "${PKG_EXTERNAL_TEXT:-Not included, install separately:}"
            echo "   $PKG_EXTERNAL"
        fi
        if [ -n "$PKG_BUNDLED" ]; then
            echo ""
            echo "Included in bin\\ (no RPM package found on the build system):"
            for _d in $PKG_BUNDLED; do echo "    $_d.DLL"; done
        fi
    } > "$1"
}

# teksten uit de kit invullen ($1 = bronmap, $2 = doelmap, $3... = bestanden)
# en als OS/2-tekst (CRLF) wegschrijven
pkg_texts() {
    _src=$1; _dst=$2; shift 2
    _date=$(date +%Y-%m-%d)
    for _f in "$@"; do
        sed -e "s|@CLAMAV_VERSION@|$CLAMAV_VERSION|g" -e "s|@PKG_NAME@|$PKG_NAME|g" \
            -e "s|@KIT_VERSION@|$KIT_VERSION|g" -e "s|@BUILD_DATE@|$_date|g" \
            -e "s|@PKG_REV@|r${PKG_REV:-}|g" \
            -e "s|@YUM_LINE@|$PKG_YUM|g" -e "s|@OWN_DLLS@|$(echo ${PKG_OWN:-} | sed 's/^ *//')|g" \
            "$_src/$_f" | tr -d '\r' | sed 's/$/\r/' > "$_dst/$_f" \
            || die "$_f ontbreekt in de kit"
    done
    for _f in "$_dst"/*.txt; do
        [ -f "$_f" ] || continue
        tr -d '\r' < "$_f" | sed 's/$/\r/' > "$_f.tmp" && mv "$_f.tmp" "$_f"
    done
}

# lxlite op programma's en DLL's in het pakket: haalt de debug-informatie
# weg en comprimeert de pagina's (clamscan.exe 4,5 MB -> 1 MB). Daarna
# opnieuw "highmem -c" op de eigen DLL's (lxlite schrijft het bestand
# opnieuw). Uitzetten: set PKG_LXLITE=0; opties: LXLITE_OPTS.
# $1 = map, rest = bestandsnamen in die map
pkg_lxlite() {
    _lx_dir=$1; shift
    [ "${PKG_LXLITE:-1}" = 1 ] || return 0
    if ! command -v lxlite >/dev/null 2>&1; then
        warn "lxlite niet gevonden: pakket zonder lxlite (yum install lxlite)"
        return 0
    fi
    for _lx_f in "$@"; do
        [ -f "$_lx_dir/$_lx_f" ] || continue
        _lx_before=$(du -k "$_lx_dir/$_lx_f" | cut -f1)
        if ( cd "$_lx_dir" && lxlite ${LXLITE_OPTS:-/B- /L- /CS} "$_lx_f" ) >> "$LOGDIR/lxlite.log" 2>&1; then
            echo "    lxlite: $_lx_f ($_lx_before KB -> $(du -k "$_lx_dir/$_lx_f" | cut -f1) KB)"
        else
            warn "lxlite $_lx_f mislukt (zie $LOGDIR/lxlite.log)"
        fi
    done
}

# volgend revisienummer voor een pakket: hoogste van het tellerbestand en
# de zips die al in ROOT staan, plus 1, minstens $3. $1 = tellerbestand,
# $2 = naam van de zip voor "-r<n>.zip"
pkg_next_rev() {
    _nr_max=0
    [ -f "$1" ] && _nr_max=$(tr -dc '0-9' < "$1")
    [ -n "$_nr_max" ] || _nr_max=0
    for _nr_z in "$ROOT/$2"-r*.zip; do
        [ -f "$_nr_z" ] || continue
        _nr_n=${_nr_z##*-r}; _nr_n=${_nr_n%.zip}
        case "$_nr_n" in *[!0-9]*|'') continue ;; esac
        [ "$_nr_n" -gt "$_nr_max" ] && _nr_max=$_nr_n
    done
    _nr_max=$((_nr_max + 1))
    [ "$_nr_max" -lt "$3" ] && _nr_max=$3
    echo "$_nr_max"
}

step_clamav_package() {
    need_root
    _bin=$CLAMAV_PREFIX/bin
    [ -f "$_bin/clamscan.exe" ] || die "eerst: clamav-db (installeert ClamAV)"
    command -v zip >/dev/null 2>&1 || die "zip niet gevonden (yum install zip)"

    _revfile=$ROOT/clamav-package.rev
    PKG_REV=${PKG_REV:-$(pkg_next_rev "$_revfile" "clamav-$CLAMAV_VERSION-os2" 3)}
    PKG_NAME=clamav-$CLAMAV_VERSION-os2-r$PKG_REV
    _pkgdir=$ROOT/clamav-package
    _stage=$_pkgdir/$PKG_NAME
    say "pakket $PKG_NAME samenstellen in $_stage"
    rm -rf "$_pkgdir"
    mkdir -p "$_stage/bin" "$_stage/sbin" "$_stage/etc" "$_stage/doc" \
        || die "kan $_stage niet maken"

    # alleen de ClamAV-programma's (geen calamity.exe of andere extra's)
    for _e in "$_bin"/*.exe; do
        case $(basename "$_e" | tr 'A-Z' 'a-z') in
            clam*.exe|freshclam.exe|sigtool.exe) cp "$_e" "$_stage/bin/" || die "kopieren van $_e mislukt" ;;
        esac
    done
    if ls "$CLAMAV_PREFIX"/sbin/*.exe >/dev/null 2>&1; then
        cp "$CLAMAV_PREFIX"/sbin/*.exe "$_stage/sbin/"
    else
        mv "$_stage/bin/clamd.exe" "$_stage/sbin/" 2>/dev/null
    fi
    cp "$CLAMAV_PREFIX"/etc/*.sample "$_stage/etc/" 2>/dev/null \
        || cp "$CLAMAVSRC"/etc/*.conf.sample "$_stage/etc/" 2>/dev/null
    cp "$CLAMAVSRC/COPYING.txt" "$CLAMAVSRC"/COPYING/* "$_stage/doc/" 2>/dev/null
    cp "$CLAMAVSRC/NEWS.md" "$_stage/doc/" 2>/dev/null
    mkdir -p "$_stage/tools" && cp "$KIT_DIR/clamav/tools/clamdtest.cmd" "$_stage/tools/"
    ls "$_stage/bin" "$_stage/sbin" | sed 's/^/    /'

    say "DLL-afhankelijkheden bepalen"
    pkg_setup "$_pkgdir" "$LOGDIR/clamav-package-dlls.log"
    pkg_dlls "$_stage/bin" "$_pkgdir/rpm.txt" "$_stage"/bin/*.exe "$_stage"/sbin/*.exe
    say "lxlite (debug-informatie weg, comprimeren)"
    : > "$LOGDIR/lxlite.log"
    pkg_lxlite "$_stage/bin" $(cd "$_stage/bin" && ls *.exe 2>/dev/null) $PKG_OWN
    pkg_lxlite "$_stage/sbin" $(cd "$_stage/sbin" && ls *.exe 2>/dev/null)
    if [ -n "$PKG_OWN" ]; then
        _hm=; for _o in $PKG_OWN; do _hm="$_hm $_stage/bin/$_o"; done
        clamav_highmem $_hm
    fi
    pkg_requirements "$_stage/REQUIREMENTS.txt" "ClamAV $CLAMAV_VERSION for OS/2" "$_pkgdir/rpm.txt"
    pkg_texts "$KIT_DIR/clamav/package" "$_stage" install.cmd README.txt LEESMIJ.txt

    _zip=$ROOT/$PKG_NAME.zip
    rm -f "$_zip"
    ( cd "$_pkgdir" && zip -r -9 -q "$_zip" "$PKG_NAME" ) || die "zip maken mislukt"
    echo "$PKG_REV" > "$_revfile"
    say "GELUKT - pakket: $_zip ($(du -k "$_zip" | cut -f1) KB)"
    echo "    revisie r$PKG_REV (volgende keer r$((PKG_REV + 1)); vast nummer: set PKG_REV=n / CALAMITY_REV=n)"
    echo "    testen: pak het uit in een lege map en start install.cmd"
}

# --- calamity-package: Calamity (Qt GUI) als apart pakket -------------------
step_calamity_package() {
    need_root
    command -v zip >/dev/null 2>&1 || die "zip niet gevonden (yum install zip)"
    _cal=${CALAMITY_EXE:-}
    [ -z "$_cal" ] && [ -f "$ROOT/calamity.exe" ] && _cal=$ROOT/calamity.exe
    [ -n "$_cal" ] || die "geef calamity.exe op: set CALAMITY_EXE=F:/calamity-os2/build-os2/calamity.exe"
    _cal=$(echo "$_cal" | tr '\\' '/')
    [ -f "$_cal" ] || die "CALAMITY_EXE=$_cal bestaat niet"
    # broncode (LICENSE.md, README-OS2.md): CALAMITY_SRC of de map boven build-os2
    _csrc=${CALAMITY_SRC:-}
    if [ -z "$_csrc" ]; then
        _csrc=${_cal%/*}
        [ -f "$_csrc/LICENSE.md" ] || _csrc=${_csrc%/*}
    fi
    _csrc=$(echo "$_csrc" | tr '\\' '/')

    _revfile=$ROOT/calamity-package.rev
    PKG_REV=${CALAMITY_REV:-$(pkg_next_rev "$_revfile" calamity-os2 3)}
    PKG_NAME=calamity-os2-r$PKG_REV
    _pkgdir=$ROOT/calamity-package
    _stage=$_pkgdir/$PKG_NAME
    say "pakket $PKG_NAME samenstellen in $_stage"
    rm -rf "$_pkgdir"
    mkdir -p "$_stage/bin" "$_stage/doc" || die "kan $_stage niet maken"
    cp "$_cal" "$_stage/bin/calamity.exe" || die "kopieren van $_cal mislukt"
    : > "$LOGDIR/lxlite.log"
    pkg_lxlite "$_stage/bin" calamity.exe
    for _f in LICENSE.md README.md README-OS2.md; do
        [ -f "$_csrc/$_f" ] && cp "$_csrc/$_f" "$_stage/doc/"
    done
    [ -f "$_stage/doc/LICENSE.md" ] || warn "LICENSE.md van Calamity niet gevonden (set CALAMITY_SRC=F:/calamity-os2)"

    say "DLL-afhankelijkheden bepalen"
    pkg_setup "$_pkgdir" "$LOGDIR/calamity-package-dlls.log"
    if [ "${CALAMITY_BUNDLE_QT:-0}" = 1 ]; then
        # oude manier: eigen Qt-DLL's en platform-plugin meeleveren
        pkg_qt_plugins "$_stage/bin" "$_stage/bin/calamity.exe"
        PKG_EXTERNAL_RE=
    else
        # Qt 6 installeert de gebruiker zelf (Paul Smedley's Qt 6.8.5 of nieuwer);
        # install.cmd vraagt waar het staat
        PKG_EXTERNAL_RE='^QT[56]'
        PKG_EXTERNAL_TEXT="Qt 6 is not included: install Paul Smedley's Qt ${CALAMITY_QT_MIN:-6.8.5} or newer for OS/2 (qt6-${CALAMITY_QT_MIN:-6.8.5}-os2-*.zip; Calamity is built against it, an older Qt 6 gives SYS2070); install.cmd asks for its directory. Qt DLLs used:"
    fi
    pkg_dlls "$_stage/bin" "$_pkgdir/rpm.txt" "$_stage/bin/calamity.exe" \
        $(find "$_stage/bin" -mindepth 2 -iname '*.dll' 2>/dev/null)
    pkg_requirements "$_stage/REQUIREMENTS.txt" "Calamity for OS/2" "$_pkgdir/rpm.txt"
    pkg_texts "$KIT_DIR/calamity/package" "$_stage" install.cmd README.txt LEESMIJ.txt
    PKG_EXTERNAL_RE=; PKG_EXTERNAL_TEXT=

    _zip=$ROOT/$PKG_NAME.zip
    rm -f "$_zip"
    ( cd "$_pkgdir" && zip -r -9 -q "$_zip" "$PKG_NAME" ) || die "zip maken mislukt"
    echo "$PKG_REV" > "$_revfile"
    say "GELUKT - pakket: $_zip ($(du -k "$_zip" | cut -f1) KB)"
    echo "    revisie r$PKG_REV (volgende keer r$((PKG_REV + 1)); vast nummer: set PKG_REV=n / CALAMITY_REV=n)"
    echo "    testen: pak het uit en start install.cmd (ClamAV moet al geinstalleerd zijn)"
}

# RPM: alle bronnen en de spec in de rpmbuild-boom zetten (SOURCES/SPECS).
# Het Rust-deel gaat voorgebouwd mee als clamav-rust-os2-<versie>.zip.
# Met RPM_BUILD=1 meteen "rpmbuild -ba" draaien.
step_clamav_rpm() {
    need_root
    for _f in libclamav_rust.a librust_os2.a clamav_rust.h; do
        [ -f "$OUTDIR/$_f" ] || die "eerst: clamav (ontbreekt: $OUTDIR/$_f)"
    done
    [ -f "$CLAMAV_TARBALL" ] || die "$CLAMAV_TARBALL ontbreekt in $ROOT (eerst: clamav)"
    command -v rpm >/dev/null 2>&1 || die "rpm niet gevonden"
    _top=$(rpm --eval '%_topdir' 2>/dev/null | tr -d '\r' | tr '\\' '/')
    case $_top in ""|*%*) _top=${HOME:-$ROOT}/rpmbuild ;; esac
    mkdir -p "$_top/SOURCES" "$_top/SPECS" || die "kan $_top niet maken"
    say "RPM-bronnen klaarzetten in $_top"

    _rb=clamav-rust-os2-$CLAMAV_VERSION
    _st=$ROOT/rpm-staging
    rm -rf "$_st"; mkdir -p "$_st/$_rb"
    cp "$OUTDIR/libclamav_rust.a" "$OUTDIR/librust_os2.a" "$OUTDIR/clamav_rust.h" "$_st/$_rb/" \
        || die "kopieren van het Rust-deel mislukt"
    clamav_rust_exports "$OUTDIR" > "$_st/$_rb/clamav_rust.exports"
    [ -s "$_st/$_rb/clamav_rust.exports" ] || die "geen Rust-functies gevonden in clamav_rust.h"
    {
        echo "Prebuilt Rust part of ClamAV $CLAMAV_VERSION for OS/2"
        echo "Built with the mrustc OS/2 kit $KIT_VERSION (github.com/tellie/mrustc-os2)"
        echo "Date: $(date '+%Y-%m-%d')"
    } > "$_st/$_rb/README.txt"
    rm -f "$_top/SOURCES/$_rb.zip"
    ( cd "$_st" && zip -r -9 -q "$_top/SOURCES/$_rb.zip" "$_rb" ) || die "zip van het Rust-deel mislukt"
    echo "    $_rb.zip ($(du -k "$_top/SOURCES/$_rb.zip" | cut -f1) KB)"

    cp "$CLAMAV_TARBALL" "$_top/SOURCES/" || die "kopieren van $CLAMAV_TARBALL mislukt"
    cp "$KIT_DIR/patches/clamav-$CLAMAV_VERSION-os2-c.patch" "$KIT_DIR"/patches/clamav-$CLAMAV_VERSION-os2-c-fix*.patch \
        "$KIT_DIR/rpm/clamav-os2-freshclam.conf" "$KIT_DIR/rpm/clamav-os2-clamd.conf" "$_top/SOURCES/" \
        || die "kopieren van patches/configs mislukt"
    cp "$KIT_DIR/rpm/clamav.spec" "$_top/SPECS/" || die "kopieren van clamav.spec mislukt"
    # elke fix-patch moet ook in de spec staan
    for _fp in "$KIT_DIR"/patches/clamav-$CLAMAV_VERSION-os2-c-fix*.patch; do
        grep -q "${_fp##*/}" "$_top/SPECS/clamav.spec" || warn "${_fp##*/} staat niet in clamav.spec"
    done
    rm -rf "$_st"
    say "klaar: $_top/SPECS/clamav.spec"
    echo "    bouwen: rpmbuild -ba $_top/SPECS/clamav.spec"
    if [ "${RPM_BUILD:-0}" = 1 ]; then
        run_logged clamav-rpmbuild rpmbuild -ba "$_top/SPECS/clamav.spec"
        say "GELUKT - RPM's in $_top/RPMS (log: $LOGDIR/clamav-rpmbuild.log)"
    fi
}

# --- hoofdprogramma ---------------------------------------------------------
[ $# -ge 1 ] || { sed -n '2,50p' "$0"; exit 1; }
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
    clamav)    step_clamav ;;
    clamav-c)  step_clamav_c ;;
    clamav-db) step_clamav_db ;;
    clamav-clamd) step_clamav_clamd ;;
    clamav-package) step_clamav_package ;;
    calamity-package) step_calamity_package ;;
    clamav-rpm) step_clamav_rpm ;;
    clamav-all) step_clamav && step_clamav_c && step_clamav_db && step_clamav_clamd \
                   && step_clamav_package ;;
    rebuild)   say "alles opnieuw: mrustc, std (SSE2) en ClamAV"
               step_patch && step_mrustc && step_minicargo \
                   && { say "verwijderen: $OUTDIR"; rm -rf "$OUTDIR"; } \
                   && step_core && step_alloc && step_std \
                   && step_clamav && step_clamav_c && step_clamav_db \
                   && step_clamav_clamd && step_clamav_package ;;
    clean)     say "verwijderen: $OUTDIR"; rm -rf "$OUTDIR"; say "klaar" ;;
    all)       step_check && step_patch && step_mrustc && step_minicargo \
                   && step_rustsrc && step_core && step_hello && step_alloc && step_std ;;
    *)         die "onbekende stap '$1' (zie: sh os2/build-os2.sh)" ;;
esac

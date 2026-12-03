mrustc voor OS/2 / ArcaOS - bouwkit v014
=========================================

Doel: mrustc (Rust -> C compiler, v0.12.0, Rust 1.90.0) op OS/2 laten
draaien, als eerste stap naar Rust-code (zoals in ClamAV 1.x) op OS/2.

Wat is al getest (op Linux, niet op OS/2)
-----------------------------------------
- De patch past schoon op mrustc v0.12.0, en mrustc/minicargo bouwen ermee.
- Alle gepatchte bronbestanden compileren in een gesimuleerde OS/2-modus
  (__OS2__ gedefinieerd, kLIBC-functies nagebootst).
- Nieuw target "i686-pc-os2": libcore van Rust 1.90.0 gaat er volledig
  doorheen (Rust -> 36 MB C -> 32-bit object).
- De test (Rust-functies aangeroepen vanuit C) werkt van begin tot eind.
NIET getest: alles wat echt OS/2 is (kLIBC, spawnvpe, linker, geheugen).


Wat zit erin
------------
os2\patches\mrustc-0.12.0-os2.patch   de broncode-aanpassingen (zie onder)
os2\build-os2.sh                      bouwscript (sh), stap voor stap
os2\build-os2.cmd                     starter voor CMD.EXE
os2\test\hello.rs, main.c             no_std-test: Rust vanuit C aanroepen
os2\test\hello_alloc.rs, main_alloc.c alloc-test: Vec/String/format! vanuit C
os2\support\rust_c_shims.c           C-kant voor Rust in een C-programma:
                                      panic_impl + __rust_alloc & co
                                      (herbruikbaar, ook voor ClamAV)
os2\test\hello_std.rs                std-test: gewoon Rust-programma (fs, tijd,
                                      threads, HashMap, env)
os2\test\diag_std.rs                 diagnose: tijd/sleep en pthread-returncodes
os2\support\rust_os2_compat.c        functies die kLIBC mist (sched_yield,
                                      futimens, getentropy, ...) -> librust_os2.a
os2\patches\rustc-1.90.0-os2*.patch   patches op de Rust-bibliotheken (std,
                                      unwind, backtrace, compiler_builtins)
os2\patches\libc-0.2.174-os2.patch    OS/2-module voor de libc-crate (vendor/)
os2\tools\libc-gen\                   generator voor die libc-module (Linux)


Voorbereiding
-------------
1. CONFIG.SYS: VIRTUALADDRESSLIMIT=3072, daarna herstarten.
   (mrustc gebruikt voor libcore ca. 1 GB, gcc ca. 0,7 GB.)
2. Nodig (RPM): gcc/g++, make, patch, tar, gzip, curl, sed, grep,
   coreutils, zlib-devel, pthread. Stap "check" controleert dit.
3. Download de mrustc-broncode, versie v0.12.0:
     https://github.com/thepowersgang/mrustc/archive/refs/tags/v0.12.0.tar.gz
   en pak uit, bijvoorbeeld naar G:\mrustc-0.12.0
4. Pak deze zip uit IN die map, zodat je krijgt:
     G:\mrustc-0.12.0\os2\build-os2.cmd


Bouwen (CMD.EXE)
----------------
   cd /d G:\mrustc-0.12.0
   os2\build-os2.cmd check
   os2\build-os2.cmd patch
   os2\build-os2.cmd mrustc
   os2\build-os2.cmd minicargo
   os2\build-os2.cmd rustsrc
   os2\build-os2.cmd core
   os2\build-os2.cmd hello
   os2\build-os2.cmd alloc
   os2\build-os2.cmd std
   os2\build-os2.cmd diag          (diagnose, optioneel)

of alles in een keer:   os2\build-os2.cmd all

Na een nieuwe bin\mrustc.exe eerst "os2\build-os2.cmd clean", anders
hergebruikt minicargo de oude libcore.

Elke stap toont de uitvoer op het scherm en schrijft die ook naar een log
in os2\logs\ (bijv. os2\logs\core.log). Met "set QUIET=1" gaat alles
alleen naar de log; bij een fout zie je dan de laatste 40 regels.

Instellingen (optioneel, met SET voor je het script start):
   set JOBS=2                      parallel bouwen
   set OS2_LDFLAGS=-Zhigh-mem -Zstack 0x8000   (standaard; leeg = geen)
   set OS2_CXXFLAGS=-g0            (standaard: geen debug-info, scheelt
                                    honderden MB; zet leeg voor -g)
   set QUIET=1                     uitvoer alleen naar de log
   set CC_OS2=gcc                  C-compiler voor de gegenereerde C-code
                                    (alleen een programmanaam, geen opties)

"rustsrc" downloadt rustc-1.90.0-src.tar.gz (enkele honderden MB) en pakt
alleen library\ en vendor\ uit. Heb je de tarball al, zet hem dan in de
mrustc-map; hij wordt dan niet opnieuw gedownload.


Wat de patch verandert
----------------------
src/trans/target.cpp         nieuw ingebouwd target i686-pc-os2
                             (family "unix", os "os2", x86 32-bit, geen
                             -ffunction-sections/--gc-sections/-pthread)
src/trans/codegen_c.cpp      geen -fPIC voor OS/2; C-symbolen krijgen een
                             underscore (_strlen), net als op macOS (v007)
src/main.cpp                 .exe-extensie voor OS/2
tools/common/target_detect.h standaardtarget op OS/2 = i686-pc-os2
tools/common/path.h/.cpp     "X:/..." telt als absoluut pad
tools/minicargo/os.cpp       - processen starten via spawnvpe (os2_spawn.h)
                             - werkmap opslaan met getcwd + _chdir2
                               (geen O_DIRECTORY/fchdir nodig)
                             - eigen pad via _execname, zoekt mrustc.exe
tools/minicargo/os2_spawn.h  NIEUW: posix_spawn-vervanger voor kLIBC
tools/minicargo/build.cpp    .exe/.dll; valt terug op "sh" als SHELL
                             niet gezet is (CMD.EXE-gebruikers)
tools/minicargo/jobs.cpp     waitpid(-1) i.p.v. waitpid(0)
src/expand/proc_macro.cpp    "extern char **environ" ook voor OS/2 (v002)
tools/common/jobserver.cpp   geen O_CLOEXEC/mkfifo op OS/2: FD_CLOEXEC
                             via fcntl, jobserver via pipe (v003)
tools/minicargo/manifest.h   #undef major/minor (kLIBC-macro's) (v004)
tools/minicargo/os.cpp       eigen declaratie _execname/_chdir2, want
                             -std=c++14 verbergt ze in stdlib.h (v005)
tools/minicargo/manifest.cpp target-naam i686-pc-os2
Makefile, tools/minicargo/Makefile
                             met OS2_BUILD=1: geen --whole-archive,
                             geen objcopy/strip


Bekende aandachtspunten
-----------------------
- stdatomic.h: de gegenereerde C gebruikt C11-atomics. Vindt gcc een
  andere stdatomic.h dan die van gcc zelf, dan zet het script gcc's eigen
  include-map vooraan (C_INCLUDE_PATH) en meldt dat (v006).
- Geheugen: lukt "core" niet (crash of "out of memory"), controleer
  VIRTUALADDRESSLIMIT en of gcc/cc1 high memory gebruikt.
- De Rust-objecten verwachten van de C-kant: memcpy/memset/memcmp/strlen,
  abort, remainder/remainderf (-lm), en uit libgcc: __divdi3, __udivdi3,
  __moddi3, __umoddi3, __popcountdi2 en _Unwind_Resume. Daarom linkt de
  test met g++.
- panic_impl: bij Rust-code die in een C-programma wordt gelinkt, moet de
  C-kant "panic_impl" leveren (zie os2\test\main.c). Dat geldt later ook
  voor ClamAV.
- Rust-bibliotheken (v008): compiler_builtins slaat probestack over op
  OS/2 (gcc doet zelf stack probing; de OS/2-assembler kent geen .cfi_*).
- std (v009): OS/2 volgt in std grotendeels de paden van NuttX (een kleine
  POSIX-omgeving). Niet beschikbaar: processen starten (std::process::
  Command), backtraces, IPv6 en f128-wiskunde. Bestanden, mappen, tijd,
  threads, Mutex, env en (IPv4-)sockets wel.
- Bestanden opent std op OS/2 binair (O_BINARY); anders vertaalt kLIBC
  \n naar \r\n (v010).
- Tijd (v011): CLOCK_MONOTONIC van kLIBC (DosTmrQueryTime) liep op een
  HP Victus ~10000x te langzaam. Instant gebruikt daarom de OS/2-
  millisecondeteller (QSV_MS_COUNT, via rust_os2_compat.c); resolutie is
  een timer-tick.
- Threads (v012): pthread-os2 geeft EINVAL bij pthread_mutex_destroy van
  een nooit gebruikte mutex (PTHREAD_MUTEX_INITIALIZER); std accepteert
  dat nu op OS/2 (zoals op AIX/DragonFly), en slaat het vernietigen van
  een nooit gebruikte condvar over.
- Diagnose (v013): mrustc geeft bij een panic geen bestand/regel mee. De
  pthread-controles in std hebben daarom een eigen label ("key/unix.rs:37"
  en zo) gekregen, zodat een mislukte controle te herleiden is.
- Let op (mrustc): een tijdelijke MutexGuard leeft onder mrustc langer dan
  onder rustc (tot het einde van de hele expressie). Twee keer lock() op
  dezelfde Mutex in een expressie geeft dan "fmutex deadlock: Recursive
  mutex!". Haal de waarde eerst op in een eigen let-regel.
- Patches worden bijgehouden in .os2-patches-applied (in de broncodemap
  en in vendor/libc-*), zodat fix-patches op hetzelfde bestand kunnen.
- De libc-crate linkt op OS/2 met: rust_os2 (uit deze kit), pthread,
  socket en cx (libcx). Die moeten dus aanwezig zijn (RPM: pthread-devel,
  libcx-devel).

Stuur bij problemen de betreffende log uit os2\logs\ mee.

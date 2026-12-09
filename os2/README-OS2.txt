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
os2\patches\fix-007-clamav.patch      mrustc-fixes die ClamAV nodig had (v015)
os2\patches\clamav-1.4.7-os2-rust.patch  ClamAV 1.4.7: Rust-deel + vendored
                                      crates aangepast voor OS/2/mrustc
os2\clamav\script-overrides\        vaste uitvoer voor build-scripts (v018)
os2\clamav\clamav_rust.h              C-header van libclamav_rust (cbindgen,
                                      vooraf op Linux gemaakt)
os2\support\rust_std_shims.c          C-kant voor Rust+std in een C-programma
os2\test\clamav_rust_test.c           test: ClamAV's Rust-functies vanuit C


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
   os2\build-os2.cmd clamav        (ClamAV 1.4.7, Rust-deel; zie onder)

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


ClamAV 1.4.7 - het Rust-deel (kit v015-v023)
--------------------------------------
Komend van v014 (std werkt al): pak de zip uit over de oude kit en doe

   os2\build-os2.cmd patch         (past fix-007-clamav.patch toe)
   os2\build-os2.cmd mrustc        (nieuwe bin\mrustc.exe)
   os2\build-os2.cmd minicargo     (nieuwe bin\minicargo.exe)
   os2\build-os2.cmd clamav

Hier GEEN "clean": de bestaande libcore/liballoc/libstd blijven bruikbaar,
en dat scheelt uren.

"clamav" downloadt clamav-1.4.7.tar.gz (of zet hem zelf in de mrustc-map),
pakt uit naar clamav-1.4.7\, vervangt de libc-crate door de OS/2-versie,
past os2\patches\clamav-1.4.7-os2-rust.patch toe, bouwt libproc_macro en
daarna libclamav_rust met ca. 100 crates. Resultaat in output-os2-1.90.0\:
   libclamav_rust.a    alle Rust-code incl. std + shims (statisch)
   clamav_rust.h       de C-header die ClamAV's C-code verwacht
Tot slot wordt os2\test\clamav_rust_test.c ermee gelinkt en gedraaid:
evidence-API, foutmeldingen, en een fuzzy hash van een PNG en een BMP via
de image-crate (vergeleken met een rustc-build op Linux).
Linken van eigen C-code: libclamav_rust.a -lrust_os2 -lpthread -lsocket
-lcx -lm (met g++ of met -lgcc_eh).

Build-scripts (v018): std kan op OS/2 nog geen processen starten. Scripts
die `rustc --version` of een testcompilatie draaien (libc, num-traits,
proc-macro2, thiserror, paste, syn, generic-array, crc32fast) krijgen
daarom een vaste uitvoer uit os2\clamav\script-overrides\. Daarvoor
gebruikt minicargo een override nu per crate (fix-008); andere scripts
(typenum, rustfft, clamav_rust) draaien gewoon.
Komend van v017: os2\build-os2.cmd patch, dan minicargo, dan clamav.
#[export_name] (v021): mrustc kende #[export_name = "..."] niet, waardoor
o.a. evidence_num_alerts en fuzzy_hash_calculate_image een interne naam
kregen (fix-009). Komend van v020: patch, mrustc, clamav.
v022: (1) bug in mrustc zelf: de opzoektabel voor reverse_bits miste een
waarde, waardoor Huffman-decoders (PNG/deflate) foute codes maakten en met
"entered unreachable code" stopten (fix-010). (2) Crates die tijdens het
draaien SIMD kiezen (AVX2/SSE, via is_x86_feature_detected!) gebruiken
instructies die mrustc niet kent; in crc32fast, half, memchr, moxcms, pxfm,
rustfft, simd-adler32 en zune-core staat die detectie nu op false
(clamav-1.4.7-os2-rust-fix1.patch + replace\rustfft\...).
Getest: met mrustc voor Linux gebouwd slaagt clamav_rust_test helemaal,
met dezelfde hashes als rustc. Komend van v021: patch, mrustc, clamav.
v023: gcc rekende voor i686 met de x87-FPU (80 bits tussenresultaten);
Rust verwacht exacte f32/f64 zoals SSE2. Daardoor week de PNG-hash af.
mrustc compileert de C-code voor OS/2 nu met -msse2 -mfpmath=sse
(fix-011; vereist een CPU met SSE2, net als rustc voor i686).
Komend van v022: patch, mrustc, clamav. libstd is nog met x87 gebouwd;
voor ClamAV maakt dat niet uit, later eens "clean" + std opnieuw doen.

Let op:
- De C-code van sommige crates is groot (image ~78 MB, moxcms ~52 MB,
  tegen libcore ~37 MB). gcc heeft daarvoor veel geheugen nodig. Gaat
  het mis met "out of memory" of een crash van cc1, stuur dan de log.
- Getest op Linux (cross): alle 102 crates compileren voor i686-pc-os2
  en alle Rust-symbolen lossen op. Proc-macro's draaien op OS/2 voor het
  eerst in deze stap (thiserror, paste, fax_derive, enum-primitive-derive).
- Wat er in ClamAV's crates is aangepast (patch):
  bytemuck (types expliciet), bytes (Bytes::from_owner uitgeschakeld),
  hex (geen 2 GB-array op 32-bit), image-webp (closure -> lus),
  onenote_parser (GUID's als string), rustfft (geen rustc-versiecheck),
  tempfile (geen rustix; std::fs::rename), libclamav_rust (Cargo.toml:
  path-dependency, rlib, zonder bindgen/cbindgen; build-os2.rs).
- mrustc-fixes (fix-007): `**/` aan het eind van een doc-comment,
  float-functies in const fn (f64::abs, ...), haakjes om een trait-bound,
  DynMetadata bij MakeDst, "lifted" statics altijd uitgeven, minicargo
  OUT_DIR bij cross-builds, en lifetime-controles van mrustc als
  waarschuwing (rustc heeft die code al gecontroleerd).


ClamAV 1.4.7 - de C-kant (kit v024): stap "clamav-c"
---------------------------------------------------
Na "clamav". Nodig (yum): cmake, ninja (of make), en de -devel-pakketten
van openssl, zlib, bzip2, libxml2, pcre2, json-c, libcurl en ncurses.

   os2\build-os2.cmd clamav-c

Past os2\patches\clamav-1.4.7-os2-c.patch toe en bouwt met CMake in
clamav-build\ (statisch, geen DLL's) met de kant-en-klare
libclamav_rust.a (-DCLAMAV_RUST_PREBUILT). Daarna scant clamscan een
EICAR-bestand en een PNG met een fuzzy-hash-handtekening (die loopt via
de Rust-code). Installeren: ninja -C clamav-build install.

libcurl (kit v034): het script kiest alleen een libcurl die echt werkt.
Een testprogramma leest een lokaal bestand via file:// (drie URL-vormen)
en maakt een verbinding naar 127.0.0.1:1 ("connection refused" is goed).
curl 8.7.1 uit h:\extras geeft daar fout 43 en wordt overgeslagen. Zie
clamav-build\os2-deptest\cu.log. Andere map: set DEP_LIBDIRS=c:/usr/lib
Vindt CMake een bibliotheek niet: zet CLAMAV_CMAKE_EXTRA, bv.
   set CLAMAV_CMAKE_EXTRA=-DJSONC_INCLUDE_DIR=h:/usr/include/json-c

Daarna (kit v031):
   os2\build-os2.cmd clamav-db      installeren naar clamav-install\,
                                   freshclam.conf maken, de echte
                                   virusdatabase downloaden, scannen
   os2\build-os2.cmd clamav-clamd   clamd starten (LocalSocket
                                   \socket\tmp\clamd.sock), testen met
                                   clamdscan en clamdscan --stream, stoppen
Logs: os2\logs\clamav-freshclam.log, clamav-db-scan.log, clamd.log,
clamdscan.log, clamdscan-stream.log.

Pakket voor anderen (kit v036): stap "clamav-package"
   os2\build-os2.cmd clamav-package
Maakt clamav-1.4.7-os2-r1.zip (revisie: set PKG_REV=2) met bin\, sbin\,
etc\*.sample, doc\ (licenties), install.cmd (REXX), README.txt (Engels),
LEESMIJ.txt en REQUIREMENTS.txt. Het script leest met lximports (in
os2\support\) welke DLL's de programma's gebruiken, zoekt ze in LIBPATH
(uit CONFIG.SYS), BEGINLIBPATH en \usr\lib, en vraagt met "rpm -qf" bij
welk RPM-pakket ze horen. Daaruit komt de yum-regel in REQUIREMENTS.txt.
DLL's zonder RPM (bv. uit h:\extras) gaan mee in dll\ (met een
waarschuwing); install.cmd zet dan BEGINLIBPATH in clamav-env.cmd.
Log: os2\logs\clamav-package-dlls.log.

Sinds kit v036 zoekt ClamAV op OS/2 zijn mappen vanaf het programma:
<map>\bin\clamscan.exe -> <map>\etc en <map>\share\clamav (sbin\ telt
ook). CLAMAV_CONFDIR / CLAMAV_DATADIR gaan voor. Zo werkt het pakket in
elke map (patch clamav-1.4.7-os2-c-fix5.patch, die ook de melding
"cli_rmdirs: Can't locate ..." na freshclam weghaalt).

Alles opnieuw met de nieuwe mrustc (fix-012: {:#06x} gaf "0000x1") en
libstd met SSE2 (fix-011), daarna clamav t/m clamav-package:
   os2\build-os2.cmd rebuild
Alleen de ClamAV-stappen achter elkaar: os2\build-os2.cmd clamav-all

Calamity-pakket r2 (kit v048): zonder Qt. De gebruiker installeert Paul's
Qt 6.8.x (qt6-6.8.x-os2-*.zip); install.cmd vraagt die map en schrijft
calamity.cmd (BEGINLIBPATH + QT_PLUGIN_PATH, start calamity.exe); het
bureaubladicoon start calamity.cmd. Reden: een eigen Qt-build (gcc 15) gaf
bij een tester SYS2070 QT6GUI->GCC1.___extendhfsf2 (oudere GCC1.DLL).
Oude manier (Qt meeleveren): set CALAMITY_BUNDLE_QT=1.
REQUIREMENTS.txt noemt nu per RPM-pakket de versie waarmee gebouwd is.
ClamAV linkt met -static-libgcc (CLAMAV_RT_LDFLAGS), dus zonder GCC1.DLL.

ClamAV als DLL (kit v045, standaard sinds kit v050):
   os2\build-os2.cmd clamav-all
libclamav (met het Rust-deel, unrar en mspack) en libfreshclam worden DLL's
(patch c-fix8: unrar/mspack geen eigen DLL maar statisch in de libclamav-DLL,
UNRAR_LINKED; CMake kiest de korte DLL-namen; emxexp exporteert alles via
OS2_USE_C_EMXEXP/OS2_USE_CXX_EMXEXP). De programma's worden klein; alleen
sigtool linkt het Rust-deel nog statisch (fuzzy-hash-functies).
De DLL's staan niet in LIBPATH: het script kopieert ze naast de programma's
en start die vanuit hun map ("." moet in LIBPATH staan, standaard ArcaOS).
Na het bouwen worden de DLL's met "highmem -c" gemarkeerd (code hoog, nooit
de data); uitzetten met set CLAMAV_HIGHMEM=0.
Patch c-fix9 (kit v051): libfreshclam, sigtool en clambc roepen zelf het
Rust-deel aan en linken libclamav_rust.a statisch; de import-library van de
libclamav-DLL staat daarna nog een keer op de linkregel, zodat cli_errmsg,
cli_getdsig enz. uit de DLL komen (ld leest elke bibliotheek maar een keer).
Statisch bouwen (oude manier, grote programma's): set CLAMAV_DLL=0 en
clamav-all opnieuw, liefst met een eigen CLAMAV_BUILD en CLAMAV_PREFIX.

Pakketten (kit v043): ClamAV en Calamity apart
   os2\build-os2.cmd clamav-package     -> clamav-1.4.7-os2-r2.zip (zonder Qt)
   set CALAMITY_EXE=F:/calamity-os2/build-os2/calamity.exe
   os2\build-os2.cmd calamity-package   -> calamity-os2-r1.zip
Calamity-pakket: calamity.exe, Qt-DLL's die niet uit een RPM komen en de
Qt-platformplugin (bin\platforms\; Qt laadt die pas tijdens het draaien,
lximports ziet hem niet). install.cmd zet alles naast clamscan.exe en maakt
desgewenst een bureaubladicoon. Andere Qt-pluginmap: set QT_PLUGINS_DIR=...
LICENSE.md uit de broncode: set CALAMITY_SRC=F:/calamity-os2 (standaard de
map boven build-os2). Revisie: set CALAMITY_REV=2.

Wat de C-patch doet (gebaseerd op Paul Smedley's port van 0.103.10):
- CMake: optie CLAMAV_RUST_PREBUILT (geen cargo nodig), C_OS2.
- mpool: DosAllocMem met OBJ_ANY (hoog geheugen) i.p.v. mmap.
- fmap: geen "aging"; paden hoofdletterongevoelig; TEMP/TMP;
  stationsletters als absoluut pad; cli_rmdirs zoals op Windows.
- common/actions_os2.c: eenvoudige --move/--copy/--remove (kLIBC
  heeft geen openat/renameat/unlinkat); sluit het bestand eerst.
- Netwerk: getaddrinfo via <libcx/net.h>; IPv6 alleen als AF_INET6 er is.
- clamd: lokale sockets als \socket\naam (ook clamdscan/clamdtop),
  socketpair i.p.v. pipe (select werkt alleen op sockets), fork i.p.v.
  vfork, grotere threadstack, geen chmod/chown, EFAULT bij send(0).
- freshclam/clamd: geen gebruikerswissel of chown; freshclam-acties via
  system(); res_init() maar een keer.
Getest op Linux (met de door mrustc gebouwde libclamav_rust): bouwt,
en clamscan vindt EICAR en de PNG; --move/--copy/--remove werken.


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

lxlite (kit v053): clamav-package en calamity-package draaien lxlite op de
programma's en de eigen DLL's in het pakket (debug-informatie weg, pagina's
gecomprimeerd; clamscan.exe 4,5 MB -> 1 MB) en daarna opnieuw highmem -c op
de eigen DLL's. Opties: LXLITE_OPTS (standaard "/B- /L- /CS"); uitzetten
met set PKG_LXLITE=0. De bestanden in de bouw- en installatiemap blijven
ongewijzigd. Log: os2\logs\lxlite.log.

Rust-functies uit de libclamav-DLL (kit v054, patch c-fix10): build-os2.sh
maakt output-os2-*/clamav_rust.exports (de functies uit clamav_rust.h die
nm in libclamav_rust.a vindt) en geeft die aan CMake. libclamav zet ze extra
in zijn .def (EXPORTS, na de emxexp-lijst) en linkt libclamav_rust.a nu
PRIVATE; libfreshclam, sigtool en clambc halen de Rust-functies dan uit
clamav12.dll in plaats van een eigen kopie (freshcl3.dll 18 MB, sigtool en
clambc 16 MB werden zo klein als de andere). Zonder de lijst (geen
clamav_rust.h) blijft de oude manier van c-fix9.
Patch c-fix11 (kit v055): de systeembibliotheken uit CLAMAV_RUST_LINK_LIBS
(pthread, socket, cx, m) blijven PUBLIC aan libclamav hangen; zonder -lcx
miste clamdscan getaddrinfo/freeaddrinfo/gai_strerror.
Patch c-fix12 (kit v057): fmap (de buffer waarin ClamAV elk gescand bestand
leest, tot MaxFileSize) komt op OS/2 rechtstreeks van DosAllocMem (OBJ_ANY)
en gaat terug met DosFreeMem, in plaats van malloc/free. ClamAV vond op OS/2
geen mmap() (dat zit in libcx), dus alle bestandsbuffers kwamen uit de
C-heap; bij clamd met veel bestanden groeide die heap tot >1,3 GB en viel
kLIBC terug op het lage geheugen (Rémy: Theseus, LIBCN0-heapblokken van
80 MB onder 512 MB, "Can't allocate memory" in clamd.log).
Kit v058: de ClamAV-DLL's worden ook met -Zhigh-mem gelinkt
(OS2_DLL_LDFLAGS). Zonder die vlag kwam de C-heap van clamd in de DLL-build
in het lage geheugen (Theseus: LIBCN0-heapblokken alleen onder 512 MB,
hoge heap bleef 16 MB), en na twee bestanden gaf clamd "Can't allocate
memory".
Kit v059: patch c-fix13 laat clamd na een scan (als de laatste thread klaar
is) en na een database-reload _heapmin() aanroepen, zodat kLIBC vrije
heapsegmenten aan het eind teruggeeft. install.cmd zet in een nieuwe
clamd.conf "MaxThreads 3" en "ConcurrentDatabaseReload no" (metingen van
Rémy: 4 threads gebruiken tot ~1 GB heap, twee databases passen niet).
Kit v060: de clamd.conf van install.cmd bevat uitgecommentarieerde
voorbeelden (TCP 127.0.0.1:3310, timeouts voor lange scans, limieten,
ExcludePath als reguliere expressie, LogFile), naar Rémy's instellingen.
Kit v061: install.cmd kan clamav12.dll en freshcl3.dll naar een map in
LIBPATH verplaatsen (voorstel %UNIXROOT%\usr\local\lib als die in LIBPATH
van CONFIG.SYS staat); dan is BEGINLIBPATH niet meer nodig (Rémy's widget).
Kit v062: revisienummers van de pakketten gaan automatisch omhoog (elke
clamav-package / calamity-package +1, minstens r3; teller in
<ROOT>/clamav-package.rev en calamity-package.rev, en hoger als er al een
zip met een hoger nummer in <ROOT> staat). Vast nummer: set PKG_REV=n of
set CALAMITY_REV=n. README/LEESMIJ: "Nieuw in deze update (@PKG_REV@)".
Kit v065: de pakket-stappen bewaren de rpm-uitkomsten per DLL in
<ROOT>/pkg-rpm.cache; volgende keren is de DLL-controle direct klaar.
Opnieuw controleren gebeurt vanzelf als de rpm-database veranderd is (na
yum install/upgrade), of met set PKG_RECHECK=1.

RPM (kit v068): os2/rpm/clamav.spec volgt Fedora's opbouw (clamav,
clamav-lib, clamav-devel, clamav-update, clamd; geen milter/systemd/
clamonacc). Paden als Fedora: /@unixroot/etc/freshclam.conf en clamd.conf,
database /@unixroot/var/lib/clamav (patch c-fix14: -DOS2_FIXED_PATHS=ON,
het zip-pakket blijft relatief aan de exe). Het Rust-deel gaat voorgebouwd
mee als Source1 (clamav-rust-os2-<versie>.zip). Klaarzetten:
    os2\build-os2.cmd clamav-rpm          (daarna rpmbuild -ba clamav.spec)
    set RPM_BUILD=1 & os2\build-os2.cmd clamav-rpm   (meteen bouwen)

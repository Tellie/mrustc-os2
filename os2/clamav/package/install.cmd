/* install.cmd - install ClamAV for OS/2 (ArcaOS)                          */
/*                                                                         */
/* Usage (from CMD.EXE):  install.cmd [target-directory]                   */
/*                                                                         */
/* Without a target directory the script asks for one; pressing Enter      */
/* keeps the files where they were unpacked. ClamAV finds its etc\ and     */
/* share\clamav\ directories relative to bin\, so it can live anywhere.    */
'@echo off'
call RxFuncAdd 'SysLoadFuncs', 'RexxUtil', 'SysLoadFuncs'
call SysLoadFuncs

parse source . . me
src = filespec('drive', me) || filespec('path', me)
src = strip(src, 'T', '\')

say ''
say 'ClamAV @CLAMAV_VERSION@ for OS/2 - installation (package @PKG_NAME@)'
say '==================================================================='
say ''

parse arg target
target = strip(strip(target), 'B', '"')
if target = '' then do
    say 'Install ClamAV to which directory?'
    say '(press Enter to use the files where they are now: 'src')'
    call charout , '> '
    parse pull target
    target = strip(strip(target), 'B', '"')
    if target = '' then target = src
end
target = strip(target, 'T', '\')
if substr(target, 2, 1) \= ':' then target = directory()'\'target
if pos(' ', target) > 0 then do
    say 'Please choose a directory without spaces in its name.'
    exit 1
end

/* --- copy the files ---------------------------------------------------- */
if translate(target) \= translate(src) then do
    say 'Copying files to 'target' ...'
    if \MakePath(target) then exit 1
    call SysFileTree src'\*', 'f.', 'FSO'
    do i = 1 to f.0
        rel  = substr(f.i, length(src) + 2)
        dest = target'\'rel
        call MakePath filespec('drive', dest) || strip(filespec('path', dest), 'T', '\')
        'copy "'f.i'" "'dest'" >nul'
        if rc \= 0 then do
            say 'ERROR: could not copy 'f.i
            exit 1
        end
    end
    say '  'f.0' files copied.'
end

call MakePath target'\share\clamav'
call MakePath target'\etc'
call MakePath target'\tmp'
fwd = translate(target, '/', '\')

/* --- configuration (existing files are kept) --------------------------- */
fc = target'\etc\freshclam.conf'
if stream(fc, 'c', 'query exists') = '' then do
    call lineout fc, '# freshclam.conf for ClamAV on OS/2 (written by install.cmd)'
    call lineout fc, '# The database directory defaults to <ClamAV>\share\clamav.'
    call lineout fc, '# All options: etc\freshclam.conf.sample'
    call lineout fc, 'DatabaseMirror database.clamav.net'
    call lineout fc, 'LogTime yes'
    call lineout fc
    say 'Written: 'fc
end
else say 'Kept existing: 'fc

cc = target'\etc\clamd.conf'
if stream(cc, 'c', 'query exists') = '' then do
    call lineout cc, '# clamd.conf for ClamAV on OS/2 (written by install.cmd)'
    call lineout cc, '# The database directory defaults to <ClamAV>\share\clamav.'
    call lineout cc, '# On OS/2 the local socket is \socket\tmp\clamd.sock (not a file).'
    call lineout cc, '# All options: etc\clamd.conf.sample'
    call lineout cc, 'LocalSocket /tmp/clamd.sock'
    call lineout cc, 'TemporaryDirectory 'fwd'/tmp'
    call lineout cc, 'Foreground yes'
    call lineout cc, 'LogTime yes'
    call lineout cc, '# Memory on OS/2: the database takes ~0.7 GB, every scanning thread'
    call lineout cc, '# can use up to a few hundred MB more. 3 threads is safe with'
    call lineout cc, '# VIRTUALADDRESSLIMIT=2944 or more; use 2 with less high memory.'
    call lineout cc, 'MaxThreads 3'
    call lineout cc, '# Reload a new database after unloading the old one (two copies'
    call lineout cc, '# do not fit in 32-bit OS/2); scans wait during the reload.'
    call lineout cc, 'ConcurrentDatabaseReload no'
    call lineout cc, '# Tip: after a large scan, the command RELOAD (clamdscan --reload)'
    call lineout cc, '# gives the memory back without stopping clamd.'
    call lineout cc
    call lineout cc, '# --- Examples: remove the # to use them ---------------------------------'
    call lineout cc, '# TCP socket on this machine only (mail plug-ins such as clamdrib):'
    call lineout cc, '#TCPSocket 3310'
    call lineout cc, '#TCPAddr 127.0.0.1'
    call lineout cc, '# Long scans over a socket (seconds; values tested on OS/2 with'
    call lineout cc, '# MaxRecursion 8 and MaxDirectoryRecursion 6):'
    call lineout cc, '#ReadTimeout 500'
    call lineout cc, '#CommandReadTimeout 35'
    call lineout cc, '#IdleTimeout 95'
    call lineout cc, '#MaxConnectionQueueLength 150'
    call lineout cc, '# Limits (defaults: MaxScanSize 400M, MaxFileSize 100M, MaxRecursion 17,'
    call lineout cc, '# MaxDirectoryRecursion 15). Lower = faster and'
    call lineout cc, '# less memory, but nested archives / bigger files are not scanned.'
    call lineout cc, '#MaxScanSize 100M'
    call lineout cc, '#MaxFileSize 15M'
    call lineout cc, '#MaxRecursion 8'
    call lineout cc, '#MaxDirectoryRecursion 6'
    call lineout cc, '#AlertExceedsMax yes'
    call lineout cc, '# ExcludePath is a regular expression (case-sensitive, matches anywhere):'
    call lineout cc, '#ExcludePath (^|/|\\)swapper\.dat$'
    call lineout cc, '#ExcludePath \.[Ii][Nn][Ii]$'
    call lineout cc, '# Log what clamd does:'
    call lineout cc, '#LogFile 'fwd'/tmp/clamd.log'
    call lineout cc, '#LogVerbose yes'
    call lineout cc
    say 'Written: 'cc
end
else say 'Kept existing: 'cc

/* --- ClamAV's own DLLs: optionally into a LIBPATH directory ------------- */
/* Then every program (also a GUI or desktop widget that starts clamd or   */
/* freshclam itself) finds them without BEGINLIBPATH.                      */
own = ''
do w = 1 to 2
    f = word('clamav12.dll freshcl3.dll', w)
    if stream(target'\bin\'f, 'c', 'query exists') \= '' then own = own f
end
if own \= '' then do
    lp = LibPath()
    ur = value('UNIXROOT', , 'OS2ENVIRONMENT')
    if ur = '' then ur = 'C:'
    sugg = ur'\usr\local\lib'
    say ''
    say 'ClamAV uses its own DLLs:'own
    say 'They can stay in 'target'\bin (the helper scripts set BEGINLIBPATH),'
    say 'or be moved to a directory in LIBPATH, so that every program finds'
    say 'them without BEGINLIBPATH (for example a GUI or desktop widget).'
    if InList(sugg, lp) then say 'Suggestion: 'sugg' (it is in LIBPATH).'
    else sugg = ''
    say 'Directory in LIBPATH (Enter = keep them in bin\):'
    call charout , '> '
    parse pull libdir
    libdir = strip(strip(strip(libdir), 'B', '"'), 'T', '\')
    if libdir \= '' & translate(libdir) \= translate(target'\bin') then do
        if \InList(libdir, lp) then do
            say 'Note: 'libdir' is not in LIBPATH in CONFIG.SYS. Add it there'
            say '(and reboot), or the programs will not start.'
        end
        if MakePath(libdir) then do
            ok = 1
            do w = 1 to words(own)
                f = word(own, w)
                '@copy 'target'\bin\'f' 'libdir'\'f' >nul'
                if rc \= 0 then do
                    say 'ERROR: could not copy 'f' to 'libdir' (is clamd or another'
                    say 'ClamAV program still running? Stop it and run install.cmd again).'
                    ok = 0
                end
            end
            if ok then do
                do w = 1 to words(own)
                    call SysFileDelete target'\bin\'word(own, w)
                end
                say 'Moved'own' to 'libdir'.'
            end
        end
    end
end

/* --- helper scripts ---------------------------------------------------- */
/* DLLs without an RPM package (and ClamAV's own) are shipped in bin\ */
call SysFileTree target'\bin\*.dll', 'd.', 'FO'
hasdll = (d.0 > 0)
call SysFileTree target'\bin\calamity.exe', 'g.', 'FO'
hasgui = (g.0 > 0)

env = target'\clamav-env.cmd'
call SysFileDelete env
call lineout env, '@echo off'
call lineout env, 'rem ClamAV environment (written by install.cmd)'
call lineout env, 'SET PATH='target'\bin;'target'\sbin;%PATH%'
if hasdll then call lineout env, 'SET BEGINLIBPATH='target'\bin;%BEGINLIBPATH%'
call lineout env, 'if "%TMPDIR%"=="" SET TMPDIR='target'\tmp'
call lineout env
say 'Written: 'env

cs = target'\clamd-start.cmd'
call SysFileDelete cs
call lineout cs, '@echo off'
call lineout cs, 'rem Start the ClamAV daemon in its own (minimized) session'
call lineout cs, 'call 'target'\clamav-env.cmd'
call lineout cs, 'start "ClamAV clamd" /MIN 'target'\sbin\clamd.exe'
call lineout cs
say 'Written: 'cs

/* --- do the programs start? ---------------------------------------------- */
say ''
say 'Checking that clamscan starts ...'
if hasdll then 'SET BEGINLIBPATH='target'\bin'
'SET TMPDIR='target'\tmp'
target'\bin\clamscan.exe --version'
if rc \= 0 then do
    say ''
    say 'ERROR: clamscan.exe does not start (return code 'rc').'
    say 'Most likely a required DLL is missing. Install the packages listed in'
    say target'\REQUIREMENTS.txt, for example with:'
    say ''
    'type 'target'\REQUIREMENTS.txt'
    say ''
    say 'and run install.cmd again.'
    exit 1
end

/* --- virus database ---------------------------------------------------- */
say ''
call charout , 'Download the virus database now with freshclam (about 110 MB)? (Y/n) '
parse pull answer
if translate(left(strip(answer), 1)) \= 'N' then do
    target'\bin\freshclam.exe'
    if rc \= 0 then say 'freshclam reported an error (return code 'rc'); you can run it again later.'
end

/* --- Calamity (GUI) ------------------------------------------------------ */
if hasgui then do
    say ''
    call charout , 'Create a "Calamity" (ClamAV GUI) icon on the desktop? (Y/n) '
    parse pull answer
    if translate(left(strip(answer), 1)) \= 'N' then do
        setup = 'EXENAME='target'\bin\calamity.exe;STARTUPDIR='target'\bin;OBJECTID=<CLAMAV_CALAMITY>'
        if SysCreateObject('WPProgram', 'Calamity', '<WP_DESKTOP>', setup, 'R') then
            say 'Desktop icon created.'
        else
            say 'Could not create the desktop icon; start 'target'\bin\calamity.exe yourself.'
    end
end

say ''
say 'ClamAV is installed in 'target'.'
say ''
if hasgui then do
    say 'Graphical interface: Calamity ('target'\bin\calamity.exe)'
    say ''
end
say 'In a CMD.EXE window, first run:   'target'\clamav-env.cmd'
say 'then for example:'
say '    freshclam                    update the virus database'
say '    clamscan -r C:\HOME          scan a directory'
say '    clamd-start                  start the daemon (in 'target')'
say '    clamdscan C:\HOME            scan via the daemon'
say ''
say 'See 'target'\README.txt for more information.'
exit 0

/* LIBPATH from CONFIG.SYS on the boot drive (upper case, ";"-separated) */
LibPath: procedure
    bd = ''
    if RxFuncQuery('SysBootDrive') = 0 then bd = SysBootDrive()
    if bd = '' then bd = left(value('COMSPEC', , 'OS2ENVIRONMENT'), 2)
    cfg = bd'\CONFIG.SYS'
    lp = ''
    do while lines(cfg) > 0
        l = strip(linein(cfg))
        if translate(left(l, 8)) = 'LIBPATH=' then lp = translate(substr(l, 9))
    end
    call stream cfg, 'c', 'close'
    return lp

/* is directory d in the ";"-list lp? (case-insensitive, "\" at the end ignored) */
InList: procedure
    parse arg d, lp
    d = translate(strip(d, 'T', '\'))
    do while lp \= ''
        parse var lp e ';' lp
        if strip(strip(e), 'T', '\') = d then return 1
    end
    return 0

/* create a directory and all its parents; returns 1 on success */
MakePath: procedure
    parse arg p
    p = strip(p, 'T', '\')
    if p = '' | (length(p) = 2 & right(p, 1) = ':') then return 1
    if SysFileTree(p, 'x.', 'DO') = 0 then if x.0 > 0 then return 1
    parent = filespec('drive', p) || strip(filespec('path', p), 'T', '\')
    if parent \= '' & parent \= p then call MakePath parent
    call SysMkDir p
    call SysFileTree p, 'x.', 'DO'
    if x.0 = 0 then do
        say 'ERROR: could not create directory 'p
        return 0
    end
    return 1

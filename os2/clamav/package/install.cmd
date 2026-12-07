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
    call lineout cc
    say 'Written: 'cc
end
else say 'Kept existing: 'cc

/* --- helper scripts ---------------------------------------------------- */
/* DLLs without an RPM package are shipped in bin\ */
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

/* --- load the code of ClamAV's own DLLs high (ArcaOS) ------------------ */
owndlls = '@OWN_DLLS@'
if owndlls \= '' then do
    say ''
    say 'The code of ClamAV''s own DLLs ('owndlls') can be loaded above'
    say '512 MB. This saves low shared memory, but only do it on ArcaOS'
    say '(it uses "highmem -c", which marks the code, never the data).'
    call charout , 'Mark the code of these DLLs to load high? (y/N) '
    parse pull answer
    if translate(left(strip(answer), 1)) = 'Y' then do
        if SysSearchPath('PATH', 'highmem.exe') = '' then
            say 'highmem.exe not found; install it with: yum install highmem'
        else do w = 1 to words(owndlls)
            'highmem -c 'target'\bin\'word(owndlls, w)
        end
    end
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

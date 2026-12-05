/* install.cmd - install Calamity, a graphical interface for ClamAV, on   */
/* OS/2 / ArcaOS                                                           */
/*                                                                         */
/* Usage (from CMD.EXE):  install.cmd [directory of clamscan.exe]          */
/*                                                                         */
/* Calamity is put next to clamscan.exe and freshclam.exe (the bin\        */
/* directory of ClamAV), together with the Qt DLLs and plugins it needs.   */
'@echo off'
call RxFuncAdd 'SysLoadFuncs', 'RexxUtil', 'SysLoadFuncs'
call SysLoadFuncs

parse source . . me
src = filespec('drive', me) || filespec('path', me)
src = strip(src, 'T', '\')

say ''
say 'Calamity for OS/2 - installation (package @PKG_NAME@)'
say '====================================================='
say ''
say 'Calamity is installed in the bin directory of ClamAV, next to'
say 'clamscan.exe. Install ClamAV for OS/2 first.'
say ''

parse arg target
target = strip(strip(target), 'B', '"')
if target = '' then do
    guess = SysSearchPath('PATH', 'clamscan.exe')
    if guess \= '' then guess = strip(filespec('drive', guess) || filespec('path', guess), 'T', '\')
    if guess \= '' then say 'clamscan.exe found in: 'guess
    say 'Directory of clamscan.exe (the bin directory of ClamAV)?'
    if guess \= '' then say '(press Enter to use 'guess')'
    call charout , '> '
    parse pull target
    target = strip(strip(target), 'B', '"')
    if target = '' then target = guess
end
target = strip(target, 'T', '\')
if target = '' then do
    say 'No directory given.'
    exit 1
end
/* also accept the ClamAV directory itself (with bin\ below it) */
if stream(target'\clamscan.exe', 'c', 'query exists') = '' then do
    if stream(target'\bin\clamscan.exe', 'c', 'query exists') \= '' then target = target'\bin'
end
if stream(target'\clamscan.exe', 'c', 'query exists') = '' then do
    say 'ERROR: 'target'\clamscan.exe not found.'
    say 'Install ClamAV for OS/2 first, or give the directory of clamscan.exe.'
    exit 1
end

/* --- copy bin\ (calamity.exe, Qt DLLs, platforms\, styles\) ------------ */
say 'Copying Calamity to 'target' ...'
call SysFileTree src'\bin\*', 'f.', 'FSO'
do i = 1 to f.0
    rel  = substr(f.i, length(src'\bin') + 2)
    dest = target'\'rel
    call MakePath filespec('drive', dest) || strip(filespec('path', dest), 'T', '\')
    'copy "'f.i'" "'dest'" >nul'
    if rc \= 0 then do
        say 'ERROR: could not copy 'f.i
        exit 1
    end
end
say '  'f.0' files copied.'

/* documentation next to ClamAV's own (<ClamAV>\doc\calamity) */
docdir = filespec('drive', target) || strip(filespec('path', target), 'T', '\')'\doc\calamity'
call SysFileTree src'\doc\*', 'd.', 'FO'
if d.0 > 0 then do
    call MakePath docdir
    do i = 1 to d.0
        'copy "'d.i'" "'docdir'\" >nul'
    end
end

/* --- does it start? -------------------------------------------------------- */
/* (only checks that all DLLs are found; Calamity itself is not started)      */
call SysFileTree target'\*.dll', 'q.', 'FO'
if q.0 > 0 then 'SET BEGINLIBPATH='target

/* --- desktop icon -------------------------------------------------------- */
say ''
call charout , 'Create a "Calamity" icon on the desktop? (Y/n) '
parse pull answer
if translate(left(strip(answer), 1)) \= 'N' then do
    setup = 'EXENAME='target'\calamity.exe;STARTUPDIR='target';OBJECTID=<CLAMAV_CALAMITY>'
    if SysCreateObject('WPProgram', 'Calamity', '<WP_DESKTOP>', setup, 'R') then
        say 'Desktop icon created.'
    else
        say 'Could not create the desktop icon.'
end

say ''
say 'Calamity is installed: 'target'\calamity.exe'
say ''
say 'Start it with the desktop icon, or from CMD.EXE in that directory:'
say '    cd /d 'target
say '    calamity'
say 'If it does not start, install the packages from REQUIREMENTS.txt.'
say 'Settings and reports are kept in %HOME%\.calamity.'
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

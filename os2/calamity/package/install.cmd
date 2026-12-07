/* install.cmd - install Calamity, a graphical interface for ClamAV, on   */
/* OS/2 / ArcaOS                                                           */
/*                                                                         */
/* Usage (from CMD.EXE):  install.cmd [directory of clamscan.exe]          */
/*                                                                         */
/* Calamity is put next to clamscan.exe and freshclam.exe (the bin\        */
/* directory of ClamAV). It needs Qt 6 for OS/2 (Paul Smedley's Qt 6.8.5   */
/* or newer, qt6-6.8.5-os2-*.zip); this script asks where it is and        */
/* writes calamity.cmd, which starts Calamity with that Qt.                */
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
say 'clamscan.exe. It needs ClamAV for OS/2 and Qt 6 for OS/2'
say '(Paul Smedley''s Qt 6.8.5 or newer).'
say ''

/* --- where is ClamAV? ----------------------------------------------------- */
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

/* --- where is Qt 6? --------------------------------------------------------- */
qtdll = ''
qtplug = ''
guess = SysSearchPath('BEGINLIBPATH', 'QT6CORE.DLL')
if guess = '' then guess = SysSearchPath('PATH', 'QT6CORE.DLL')
if guess \= '' then guess = strip(filespec('drive', guess) || filespec('path', guess), 'T', '\')
do forever
    say ''
    say 'Directory of Qt 6 for OS/2 (where you unpacked qt6-6.8.5-os2-*.zip,'
    say 'or the directory that contains QT6CORE.DLL)?'
    if guess \= '' then say '(press Enter to use 'guess')'
    call charout , '> '
    parse pull qt
    qt = strip(strip(strip(qt), 'B', '"'), 'T', '\')
    if qt = '' then qt = guess
    if qt = '' then do
        say 'No directory given; installation stopped.'
        exit 1
    end
    if FindQt(qt) then leave
    say 'QT6CORE.DLL and plugins\platforms were not found below 'qt'.'
    guess = ''
end
say 'Qt 6 DLLs:    'qtdll
say 'Qt 6 plugins: 'qtplug

/* --- copy calamity.exe ------------------------------------------------------- */
say ''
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

/* --- calamity.cmd: start Calamity with this Qt --------------------------- */
cs = target'\calamity.cmd'
call SysFileDelete cs
call lineout cs, '@echo off'
call lineout cs, 'rem Start Calamity with Qt 6 from 'qtdll' (written by install.cmd)'
call lineout cs, 'SET BEGINLIBPATH='qtdll';'target';%BEGINLIBPATH%'
call lineout cs, 'SET QT_PLUGIN_PATH='qtplug
call lineout cs, filespec('drive', target)
call lineout cs, 'cd 'target
call lineout cs, 'start "Calamity" /PM calamity.exe %1 %2 %3'
call lineout cs
say 'Written: 'cs

/* --- desktop icon -------------------------------------------------------- */
say ''
call charout , 'Create a "Calamity" icon on the desktop? (Y/n) '
parse pull answer
if translate(left(strip(answer), 1)) \= 'N' then do
    setup = 'EXENAME='cs';STARTUPDIR='target';PROGTYPE=WINDOWABLEVIO;MINIMIZED=YES;OBJECTID=<CLAMAV_CALAMITY>'
    if SysCreateObject('WPProgram', 'Calamity', '<WP_DESKTOP>', setup, 'R') then
        say 'Desktop icon created.'
    else
        say 'Could not create the desktop icon.'
end

say ''
say 'Calamity is installed: 'target'\calamity.exe'
say ''
say 'Start it with the desktop icon or with:'
say '    'cs
say '(calamity.cmd sets BEGINLIBPATH and QT_PLUGIN_PATH for Qt 6.)'
say 'If it does not start, see REQUIREMENTS.txt.'
say 'Settings and reports are kept in %HOME%\.calamity.'
exit 0

/* Find QT6CORE.DLL and plugins\platforms below directory arg(1).
   Sets qtdll and qtplug; returns 1 if both were found. */
FindQt: procedure expose qtdll qtplug
    parse arg root
    qtdll = ''; qtplug = ''
    do c = 1 to 3
        select
            when c = 1 then d = root
            when c = 2 then d = root'\bin'
            otherwise       d = root'\lib'
        end
        if stream(d'\QT6CORE.DLL', 'c', 'query exists') \= '' then do
            qtdll = d
            leave
        end
    end
    if qtdll = '' then do
        /* search deeper (e.g. qt6-6.8.5\bin) */
        call SysFileTree root'\QT6CORE.DLL', 'q.', 'FSO'
        if q.0 = 0 then return 0
        qtdll = strip(filespec('drive', q.1) || filespec('path', q.1), 'T', '\')
    end
    /* plugins: next to the DLL directory, in its parent, or below root */
    parent = filespec('drive', qtdll) || strip(filespec('path', qtdll), 'T', '\')
    do c = 1 to 3
        select
            when c = 1 then p = qtdll'\plugins'
            when c = 2 then p = parent'\plugins'
            otherwise       p = root'\plugins'
        end
        call SysFileTree p'\platforms', 'x.', 'DO'
        if x.0 > 0 then do
            qtplug = p
            return 1
        end
    end
    call SysFileTree root'\platforms', 'x.', 'DSO'
    if x.0 > 0 then do
        qtplug = strip(filespec('drive', x.1) || filespec('path', x.1), 'T', '\')
        return 1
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

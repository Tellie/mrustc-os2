Calamity for OS/2 and ArcaOS  (package @PKG_NAME@)
==================================================

Calamity is a graphical interface for the ClamAV antivirus engine, written
in C++ with Qt. This is a native OS/2 build (Qt 6), made for ClamAV
@CLAMAV_VERSION@ for OS/2.

Features: scan files and directories (also by drag and drop), update the
virus database (freshclam), scheduled scans and updates, exclusions, scan
and update history, HTML reports, and a check of the online signature
version.


Requirements
------------
- ClamAV for OS/2 (clamav-@CLAMAV_VERSION@-os2-r2.zip or newer), installed
  and with a virus database (run freshclam once).
- Qt 6 for OS/2: Paul Smedley's Qt 6.8.5 or newer (qt6-6.8.5-os2-*.zip),
  unpacked anywhere. Qt is not included in this package. Calamity is built
  against Qt 6.8.5; with an older Qt 6 it does not start (SYS2070).
- The packages listed in REQUIREMENTS.txt, for example:
      @YUM_LINE@


Installation
------------
Unpack this zip file and run, in a CMD.EXE window:
    install.cmd
The script asks for the directory of clamscan.exe (the bin directory of
ClamAV; it is found automatically if it is in PATH) and for the directory
of Qt 6, copies calamity.exe next to clamscan.exe, writes calamity.cmd
(sets BEGINLIBPATH and QT_PLUGIN_PATH for Qt 6 and starts Calamity) and
offers to create a desktop icon that runs calamity.cmd.


Notes
-----
- Calamity uses clamscan.exe and freshclam.exe from its own directory.
- Settings, history and reports are kept in %HOME%\.calamity.
- Without a system tray Calamity shows its window at startup, and closing
  the window ends the program.
- Always start Calamity with calamity.cmd (or the desktop icon); started
  directly, calamity.exe does not find Qt 6. If you move or update Qt 6,
  run install.cmd again or edit calamity.cmd.


Licence and source code
-----------------------
Calamity is licensed under the GNU GPL version 3 (doc\LICENSE.md).
    Calamity:        https://github.com/jplozf/calamity
    OS/2 port:       https://github.com/tellie/calamity  (branch os2)
    Build script:    https://github.com/tellie/mrustc-os2 (os2/build-os2.sh,
                     step calamity-package)

Calamity: jplozf (GitHub). OS/2 port: Elbert Pol (TeLLie).

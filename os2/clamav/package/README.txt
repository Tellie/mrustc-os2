ClamAV @CLAMAV_VERSION@ for OS/2 and ArcaOS  (package @PKG_NAME@)
=====================================================================

ClamAV is an open source antivirus engine. This is a native OS/2 build of
the current ClamAV LTS release, including the parts written in Rust
(compiled with mrustc, a Rust-to-C compiler, ported to OS/2).

Built on @BUILD_DATE@ with kit @KIT_VERSION@ of
    https://github.com/tellie/mrustc-os2  (branch os2)


What's new in this update (r2)
------------------------------
- New, as a separate package (calamity-os2-r1.zip): Calamity, a graphical
  interface for ClamAV (Qt 6) - scan, update the virus database, schedule
  scans and updates, scan history and reports.
- The progress bars of clamscan and freshclam no longer show stray
  characters ("7h71") in CMD.EXE.
- ClamAV finds etc\ and share\clamav\ relative to its own directory, so
  the installation can be moved; "cli_rmdirs: Can't locate" after a
  freshclam update is gone.

Updating from r1: unpack this zip file and run install.cmd with the same
target directory. Your freshclam.conf, clamd.conf and the virus database
are kept.


Installation
------------
1. Install the required packages (see REQUIREMENTS.txt), for example:
       @YUM_LINE@
2. Unpack this zip file and run, in a CMD.EXE window:
       install.cmd
   The script asks for a target directory (Enter = leave the files where
   they are), writes etc\freshclam.conf and etc\clamd.conf (existing files
   are kept), creates clamav-env.cmd and clamd-start.cmd, checks that the
   programs start and offers to download the virus database.

ClamAV finds its directories relative to the program:
    <ClamAV>\bin\          clamscan, freshclam, clamdscan, sigtool, ...
    <ClamAV>\sbin\         clamd
    <ClamAV>\etc\          freshclam.conf, clamd.conf
    <ClamAV>\share\clamav\ virus database
The environment variables CLAMAV_CONFDIR and CLAMAV_DATADIR override etc\
and share\clamav\.


Graphical interface
-------------------
A graphical interface, Calamity (Qt 6), is available as a separate package:
calamity-os2-r1.zip. Install ClamAV first, then run its install.cmd.


Usage
-----
    <ClamAV>\clamav-env.cmd      (sets PATH, once per CMD.EXE window)
    freshclam                    update the virus database
    clamscan -r C:\HOME          scan a directory tree
    clamscan --help              all options

Daemon:
    clamd-start                  starts clamd in a minimized session;
                                 loading the database takes 10-20 seconds
    clamdscan C:\HOME            scan via clamd (clamd opens the files)
    clamdscan --stream file      send the file to clamd over the socket
    clamdtop                     monitor clamd

Talking to clamd from your own program (mail plug-ins etc.):
ClamAV 1.x no longer knows the old commands STREAM, SESSION and RAWSCAN
(reply: UNKNOWN COMMAND). Send files with INSTREAM instead. The REXX
script tools\clamdtest.cmd shows how, and prints clamd's raw replies:
    tools\clamdtest.cmd C:\some\file 127.0.0.1 3310
(clamd.conf: "TCPSocket 3310" and "TCPAddr 127.0.0.1")

Memory: clamd keeps the database in high memory (~0.7 GB), and every
scanning thread can use up to a few hundred MB more during a scan. The
clamd.conf written by install.cmd therefore has "MaxThreads 3" (safe with
VIRTUALADDRESSLIMIT=2944 or more in CONFIG.SYS; use 2 with less) and
"ConcurrentDatabaseReload no" (two copies of the database do not fit;
scans wait during a reload). Thanks to Remy Dodin for the measurements.

clamd listens on the local socket \socket\tmp\clamd.sock (setting
"LocalSocket /tmp/clamd.sock"). Stop it by closing its session.


Notes
-----
- Loading the full database needs a lot of memory (roughly 1 GB); the
  programs are built with high memory support.
- ClamAV's own DLLs (clamav12.dll: the engine with its Rust part, and
  freshcl3.dll) are in bin\, and clamav-env.cmd / clamd-start.cmd set
  BEGINLIBPATH so the programs find them. install.cmd can instead move
  them to a directory in LIBPATH (for example %UNIXROOT%\usr\local\lib);
  then every program finds them without BEGINLIBPATH, also a GUI or
  desktop widget that starts clamd or freshclam itself. Stop clamd before
  installing an update over DLLs in LIBPATH. Their code is marked to load
  above 512 MB ("highmem -c"), which saves low shared memory. On a system
  where that causes problems, undo it with:
      highmem -u <dir>\clamav12.dll       (yum install highmem)
- The OnAccess scanner (clamonacc) and clamav-milter are not included.
- User switching (User / DatabaseOwner) is not supported on OS/2.


Licence and source code
-----------------------
ClamAV is licensed under the GNU GPL version 2; see doc\COPYING.txt and the
other licences in doc\. The ClamAV source code is available from
    https://www.clamav.net/downloads  (clamav-@CLAMAV_VERSION@.tar.gz)
and all OS/2 changes (patches) and the build script are in
    https://github.com/tellie/mrustc-os2  (branch os2, directory os2/)


OS/2 port: Elbert Pol (TeLLie)

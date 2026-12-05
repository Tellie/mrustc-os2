ClamAV @CLAMAV_VERSION@ for OS/2 and ArcaOS  (package @PKG_NAME@)
=====================================================================

ClamAV is an open source antivirus engine. This is a native OS/2 build of
the current ClamAV LTS release, including the parts written in Rust
(compiled with mrustc, a Rust-to-C compiler, ported to OS/2).

Built on @BUILD_DATE@ with kit @KIT_VERSION@ of
    https://github.com/tellie/mrustc-os2  (branch os2)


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

clamd listens on the local socket \socket\tmp\clamd.sock (setting
"LocalSocket /tmp/clamd.sock"). Stop it by closing its session.


Notes
-----
- Loading the full database needs a lot of memory (roughly 1 GB); the
  programs are built with high memory support.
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

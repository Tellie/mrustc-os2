# ClamAV for OS/2 (ArcaOS), following the structure of Fedora's clamav.spec
# (subpackages clamav, clamav-lib, clamav-devel, clamav-update, clamd).
#
# The Rust part of ClamAV (libclamav_rust) is built beforehand with the
# mrustc OS/2 kit (github.com/tellie/mrustc-os2, branch os2) and comes in as
# Source1: libclamav_rust.a, librust_os2.a, clamav_rust.h and the list of
# Rust functions that the libclamav DLL exports. The kit step
# "clamav-rpm" puts all sources and this spec in place.
#
# No milter, no systemd, no clamonacc (not available on OS/2).

%global rustbundle clamav-rust-os2-%{version}

Summary:        End-user tools for the Clam Antivirus scanner
Name:           clamav
Version:        1.4.7
Release:        1%{?dist}
License:        GPL-2.0-only
URL:            https://www.clamav.net/
Vendor:         TeLLie
Source0:        https://www.clamav.net/downloads/production/clamav-%{version}.tar.gz
Source1:        %{rustbundle}.zip
Source2:        clamav-os2-freshclam.conf
Source3:        clamav-os2-clamd.conf

# OS/2 port (C part); the fix patches must be applied in this order
Patch0:         clamav-1.4.7-os2-c.patch
Patch1:         clamav-1.4.7-os2-c-fix1.patch
Patch2:         clamav-1.4.7-os2-c-fix2.patch
Patch3:         clamav-1.4.7-os2-c-fix3.patch
Patch4:         clamav-1.4.7-os2-c-fix4.patch
Patch5:         clamav-1.4.7-os2-c-fix5.patch
Patch6:         clamav-1.4.7-os2-c-fix6.patch
Patch7:         clamav-1.4.7-os2-c-fix7.patch
Patch8:         clamav-1.4.7-os2-c-fix8.patch
Patch9:         clamav-1.4.7-os2-c-fix9.patch
Patch10:        clamav-1.4.7-os2-c-fix10.patch
Patch11:        clamav-1.4.7-os2-c-fix11.patch
Patch12:        clamav-1.4.7-os2-c-fix12.patch
Patch13:        clamav-1.4.7-os2-c-fix13.patch
Patch14:        clamav-1.4.7-os2-c-fix14.patch

BuildRequires:  gcc
BuildRequires:  gcc-c++
BuildRequires:  cmake
BuildRequires:  make
BuildRequires:  unzip
BuildRequires:  bzip2-devel
BuildRequires:  zlib-devel
BuildRequires:  libxml2-devel
BuildRequires:  openssl-devel
BuildRequires:  pcre2-devel
BuildRequires:  json-c-devel
BuildRequires:  libcurl-devel
BuildRequires:  ncurses-devel
BuildRequires:  libcx-devel
BuildRequires:  pthread-devel

Requires:       %{name}-lib%{?_isa} = %{version}-%{release}

%description
Clam AntiVirus is an anti-virus toolkit for UNIX and OS/2. The main purpose
of this software is the integration with mail servers (attachment
scanning). The package provides a flexible and scalable multi-threaded
daemon, a command line scanner, and a tool for automatic updating via
Internet. The programs are based on a shared library distributed with the
Clam AntiVirus package, which you can use with your own software.

This package contains the command line tools (clamscan, clamdscan,
clamdtop, clamconf, clambc, clamsubmit, sigtool).

%package lib
Summary:        Dynamic libraries for the Clam Antivirus scanner
%description lib
This package contains the libraries (clamav12.dll with the Rust part, and
freshcl3.dll) for the Clam Antivirus scanner.

%package devel
Summary:        Header files and libraries for the Clam Antivirus scanner
Requires:       %{name}-lib%{?_isa} = %{version}-%{release}
%description devel
This package contains the header files and import libraries for building
programs that use the Clam Antivirus libraries.

%package update
Summary:        Auto-updater for the Clam Antivirus scanner database
Requires:       %{name}-lib%{?_isa} = %{version}-%{release}
%description update
This package contains freshclam, which downloads and updates the virus
database in /@unixroot/var/lib/clamav. Run freshclam after installing.

%package -n clamd
Summary:        The Clam AntiVirus Daemon
Requires:       %{name}-lib%{?_isa} = %{version}-%{release}
Requires:       %{name}-update = %{version}-%{release}
%description -n clamd
The Clam AntiVirus Daemon (clamd). It loads the virus database once and
scans files and streams for clamdscan and other programs (for example the
Thunderbird add-on clamdrib) over a local socket or TCP.
Configuration: /@unixroot/etc/clamd.conf.

%debug_package


%prep
# Source1 (the prebuilt Rust part) is unpacked next to the sources;
# the patches are applied in numeric order
%autosetup -p1 -a 1


%build
RUSTDIR=$(pwd)/%{rustbundle}
# C_INCLUDE_PATH must not contain gcc's C++ headers (include\c++\<ver>):
# they have their own stdlib.h/math.h that pull in C++ code, and the C files
# then fail with "unknown type name 'namespace'"
if [ -n "$C_INCLUDE_PATH" ]; then
    _cip=; _ifs=$IFS; IFS=';'
    for _d in $C_INCLUDE_PATH; do
        case "$_d" in *c++*|*C++*) ;; *) _cip="${_cip:+$_cip;}$_d" ;; esac
    done
    IFS=$_ifs
    C_INCLUDE_PATH=$_cip; export C_INCLUDE_PATH
fi
# -static-libgcc: no dependency on the version of GCC1.DLL
export LDFLAGS="-Zomf -Zhigh-mem -Zargs-wild -Zargs-resp -static-libgcc"
cmake -S . -B os2-build -G "Unix Makefiles" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=%{_prefix} \
    -DCMAKE_INSTALL_LIBDIR=lib \
    -DCMAKE_C_FLAGS="%{optflags}" \
    -DCMAKE_CXX_FLAGS="%{optflags}" \
    -DCMAKE_EXE_LINKER_FLAGS="$LDFLAGS -Zstack 0x8000 -L$RUSTDIR" \
    -DCMAKE_SHARED_LINKER_FLAGS="$LDFLAGS -L$RUSTDIR" \
    -DAPP_CONFIG_DIRECTORY=%{_sysconfdir} \
    -DDATABASE_DIRECTORY=%{_localstatedir}/lib/clamav \
    -DOS2_FIXED_PATHS=ON \
    -DCLAMAV_RUST_PREBUILT=$RUSTDIR \
    -DCLAMAV_RUST_EXPORTS=$RUSTDIR/clamav_rust.exports \
    "-DCLAMAV_RUST_LINK_LIBS=rust_os2;pthread;socket;cx;m" \
    -DENABLE_SHARED_LIB=ON -DENABLE_STATIC_LIB=ON \
    -DOS2_USE_C_EMXEXP=ON -DOS2_USE_CXX_EMXEXP=ON \
    -DENABLE_TESTS=OFF -DENABLE_MILTER=OFF -DENABLE_CLAMONACC=OFF \
    -DENABLE_SYSTEMD=OFF -DENABLE_MAN_PAGES=OFF -DENABLE_DOXYGEN=OFF \
    -DENABLE_UNRAR=ON -DBYTECODE_RUNTIME=interpreter
cmake --build os2-build %{?_smp_mflags}


%install
DESTDIR=%{buildroot} cmake --install os2-build

# static libraries are only used while building (unrar, mspack, regex ...)
rm -f %{buildroot}%{_libdir}/*_static.a

# sample configs go to the documentation, our OS/2 configs to /etc
mkdir -p %{buildroot}%{_docdir}/%{name}
mv %{buildroot}%{_sysconfdir}/*.sample %{buildroot}%{_docdir}/%{name}/ 2>/dev/null || :
install -D -m 644 %{SOURCE2} %{buildroot}%{_sysconfdir}/freshclam.conf
install -D -m 644 %{SOURCE3} %{buildroot}%{_sysconfdir}/clamd.conf
sed -i 's|@DOCDIR@|%{_docdir}/%{name}|' \
    %{buildroot}%{_sysconfdir}/freshclam.conf %{buildroot}%{_sysconfdir}/clamd.conf

mkdir -p %{buildroot}%{_localstatedir}/lib/clamav


%files
%license COPYING.txt COPYING
%doc README.md NEWS.md
%{_bindir}/clambc.exe
%{_bindir}/clamconf.exe
%{_bindir}/clamdscan.exe
%{_bindir}/clamdtop.exe
%{_bindir}/clamscan.exe
%{_bindir}/clamsubmit.exe
%{_bindir}/sigtool.exe

%files lib
%license COPYING.txt
%{_libdir}/*.dll

%files devel
%{_includedir}/*.h
%{_libdir}/*_dll.a
%{_libdir}/pkgconfig/libclamav.pc
%{_bindir}/clamav-config

%files update
%{_bindir}/freshclam.exe
%config(noreplace) %{_sysconfdir}/freshclam.conf
%{_docdir}/%{name}/freshclam.conf.sample
%dir %{_localstatedir}/lib/clamav

%files -n clamd
%{_sbindir}/clamd.exe
%config(noreplace) %{_sysconfdir}/clamd.conf
%{_docdir}/%{name}/clamd.conf.sample


%changelog
* Wed Dec 09 2026 Elbert Pol <EMAIL> - 1.4.7-1
- first OS/2 RPM, based on the mrustc OS/2 kit (Rust part via mrustc)
- libclamav and libfreshclam as DLLs; the Rust C API is exported from
  clamav12.dll
- memory fixes for 32-bit OS/2: C heap and file buffers in high memory,
  _heapmin() after scans and reloads (tested by Remy Dodin)
- fixed paths: /@unixroot/etc, /@unixroot/var/lib/clamav
- clamd.conf: MaxThreads 3, ConcurrentDatabaseReload no

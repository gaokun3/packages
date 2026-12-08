Name:           libssc
Epoch:          1
Version:        0.4.4
Release:        1.gaokun%{?dist}
Summary:        Qualcomm Sensor Core library (with Gaokun3 TCS3701/SLPI patch)
License:        GPL-3.0-or-later
URL:            https://codeberg.org/DylanVanAssche/libssc
Source0:        libssc-%{version}.tar.gz
Patch0:         0001-gaokun3-continuous-ambient-light-and-retry.patch

BuildRequires:  gcc meson ninja-build pkgconf-pkg-config
BuildRequires:  glib2-devel protobuf-c-devel libqmi-devel libqrtr-glib-devel python3-devel

%description
Library exposing Qualcomm Sensor Core sensors over QRTR/QMI, patched for
Huawei MateBook E Go (gaokun3).

%package devel
Summary:        Development files for libssc
Requires:       %{name}%{?_isa} = %{epoch}:%{version}-%{release}

%description devel
Development headers and pkg-config metadata for libssc.

%prep
%autosetup -n libssc -p1

%build
%meson
%meson_build

%install
%meson_install
rm -rf %{buildroot}%{_prefix}/lib/python* %{buildroot}%{_libexecdir}/installed-tests %{buildroot}%{_datadir}/installed-tests

%files
%{_bindir}/ssccli
%{_libdir}/libssc.so.*

%files devel
%{_includedir}/libssc*
%{_libdir}/libssc.so
%{_libdir}/pkgconfig/libssc.pc

Name:           libfprint
Epoch:          1
Version:        1.94.10
Release:        2.gaokun%{?dist}
Summary:        Fingerprint library with Huawei Gaokun3 Goodix GDIX5125 driver
License:        LGPL-2.1-or-later
URL:            https://github.com/gaokun3/libfprint-gaokun
%global gaokun_commit 50372c2d3374d0d39d5721b9e0654bf243aa537f
Source0:        libfprint-gaokun-%{version}.tar.gz

BuildRequires:  gcc gcc-c++ meson ninja-build pkgconf-pkg-config
BuildRequires:  glib2-devel libgudev-devel libgusb-devel openssl-devel pixman-devel nss-devel

%description
libfprint built with the Huawei MateBook E Go (gaokun3) Goodix GDIX5125
QSEECom fpcmd driver.

%prep
%autosetup -n libfprint-gaokun-%{gaokun_commit}

%build
%meson \
  -Ddrivers=gaokun3_fpcmd \
  -Dintrospection=false \
  -Ddoc=false \
  -Dgtk-examples=false \
  -Dinstalled-tests=false \
  -Dudev_rules=disabled \
  -Dudev_hwdb=disabled
%meson_build

%install
%meson_install
rm -rf %{buildroot}%{_includedir} %{buildroot}%{_libdir}/pkgconfig

%files
%{_libdir}/libfprint-2.so*
%{_datadir}/metainfo/org.freedesktop.libfprint.metainfo.xml

Name:           iio-sensor-proxy
Epoch:          1
Version:        3.9
Release:        1.gaokun%{?dist}
Summary:        IIO/SSC sensors to D-Bus proxy (built with libssc for Gaokun3)
License:        GPL-3.0-or-later
URL:            https://gitlab.freedesktop.org/hadess/iio-sensor-proxy
Source0:        iio-sensor-proxy-%{version}.tar.gz

BuildRequires:  gcc meson ninja-build pkgconf-pkg-config systemd-rpm-macros
BuildRequires:  glib2-devel libgudev-devel polkit-devel libssc-devel

%description
Proxy for IIO and Qualcomm SSC sensors to D-Bus, built with libssc support
for Huawei MateBook E Go (gaokun3).

%prep
%autosetup -n iio-sensor-proxy-%{version}

%build
%meson -Dssc-support=enabled -Dtests=false -Dgtk-tests=false -Dgtk_doc=false
%meson_build

%install
%meson_install

%files
%{_bindir}/monitor-sensor
%{_libexecdir}/iio-sensor-proxy
%{_unitdir}/iio-sensor-proxy.service
%{_udevrulesdir}/*.rules
%{_datadir}/dbus-1/system.d/*.conf
%{_datadir}/polkit-1/actions/*.policy

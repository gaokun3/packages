Name:           hexagonrpc
Version:        0.5.0
Release:        1.gaokun%{?dist}
Summary:        Hexagon DSP FastRPC file server (with Gaokun3 CR-strip patch)
License:        GPL-3.0-or-later AND LGPL-3.0-or-later
URL:            https://github.com/linux-msm/hexagonrpc
Source0:        hexagonrpc-%{version}.tar.gz
Source1:        hexagonrpcd.service
Source2:        hexagonrpc.sysusers
Source3:        60-hexagonrpcd.rules
Patch0:         0001-hexagonfs-strip-cr.patch

BuildRequires:  gcc meson ninja-build systemd-rpm-macros

%description
FastRPC filesystem daemon for Qualcomm Hexagon DSPs with trailing CR path
stripping for Huawei MateBook E Go (gaokun3).

%prep
%autosetup -n hexagonrpc-%{version} -p1

%build
%meson
%meson_build

%install
%meson_install
rm -rf %{buildroot}%{_includedir} %{buildroot}%{_libdir}/pkgconfig \
  %{buildroot}%{_libdir}/systemd \
  %{buildroot}%{_unitdir}/hexagonrpcd-*.service
install -Dm0644 %{SOURCE1} %{buildroot}%{_unitdir}/hexagonrpcd.service
install -Dm0644 %{SOURCE2} %{buildroot}%{_sysusersdir}/hexagonrpc.conf
install -Dm0644 %{SOURCE3} %{buildroot}%{_udevrulesdir}/60-hexagonrpcd.rules

%files
%{_bindir}/hexagonrpcd
%{_libexecdir}/hexagonrpc/chrecd
%{_libdir}/libhexagonrpc.so*
%{_mandir}/man1/hexagonrpcd.1*
%{_unitdir}/hexagonrpcd.service
%{_sysusersdir}/hexagonrpc.conf
%{_udevrulesdir}/60-hexagonrpcd.rules

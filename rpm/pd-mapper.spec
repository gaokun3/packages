Name:           pd-mapper
Version:        1.2
Release:        1.gaokun%{?dist}
Summary:        Qualcomm Protection Domain mapper service
License:        BSD-3-Clause
URL:            https://github.com/linux-msm/pd-mapper
Source0:        pd-mapper-%{version}.tar.gz

BuildRequires:  gcc make qrtr-devel xz-devel systemd-rpm-macros
Requires:       qrtr

%description
Daemon providing Qualcomm Protection Domain mapping information over QRTR.

%prep
%autosetup -n pd-mapper-%{version}

%build
%make_build prefix=%{_prefix}

%install
%make_install prefix=%{_prefix}

%files
%{_bindir}/pd-mapper
%{_unitdir}/pd-mapper.service

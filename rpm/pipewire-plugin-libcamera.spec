Name:           pipewire-plugin-libcamera
Epoch:          1
Version:        1.6.12
Release:        1.gaokun%{?dist}
Summary:        PipeWire SPA libcamera plugin built against libcamera-gaokun 0.8.0
License:        MIT
URL:            https://pipewire.org
Source0:        pipewire-%{version}.tar.gz

BuildRequires:  gcc gcc-c++ meson ninja-build pkgconf-pkg-config
BuildRequires:  libcamera-gaokun-devel

Requires:       pipewire-libs
Requires:       libcamera-gaokun

%description
PipeWire SPA libcamera plugin compiled against libcamera-gaokun 0.8.0 for
Huawei MateBook E Go (gaokun3) qcom-ife hardware ISP cameras.

%prep
%autosetup -n pipewire-%{version}

%build
%meson \
  -Dauto_features=disabled \
  -Ddbus=disabled \
  -Dspa-plugins=enabled \
  -Dlibcamera=enabled \
  -Dtests=disabled \
  -Dexamples=disabled \
  -Dman=disabled \
  -Ddocs=disabled \
  -Dinstalled_tests=disabled \
  -Dsession-managers=[]
ninja -C %{_vpath_builddir} spa/plugins/libcamera/libspa-libcamera.so

%install
install -Dm0755 %{_vpath_builddir}/spa/plugins/libcamera/libspa-libcamera.so \
  %{buildroot}%{_libdir}/spa-0.2/libcamera/libspa-libcamera.so

%files
%{_libdir}/spa-0.2/libcamera/libspa-libcamera.so

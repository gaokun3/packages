%global debug_package %{nil}
%global __strip /bin/true

Name:           libcamera-gaokun
Version:        0.8.0
Release:        1.gaokun%{?dist}
Summary:        libcamera 0.8.0 with Huawei Gaokun3 qcom-ife hardware ISP pipeline
License:        LGPL-2.1-or-later AND GPL-2.0-or-later
URL:            https://github.com/gaokun3/libcamera-gaokun
Source0:        libcamera-gaokun-%{version}.tar.gz

BuildRequires:  gcc gcc-c++ meson ninja-build pkgconf-pkg-config
BuildRequires:  python3-pyyaml python3-ply python3-jinja2 libyaml-devel
BuildRequires:  gnutls-devel openssl elfutils-devel libunwind-devel systemd-devel
BuildRequires:  libevent-devel libdrm-devel libjpeg-turbo-devel

%description
libcamera 0.8.0 built from gaokun3/libcamera-gaokun with the Qualcomm IFE
hardware ISP pipeline for Huawei MateBook E Go (gaokun3). Co-installable with
the distribution libcamera 0.7 package.

%package devel
Summary:        Development files for libcamera-gaokun
Requires:       %{name}%{?_isa} = %{version}-%{release}

%description devel
Development headers and pkg-config files for libcamera-gaokun.

%prep
%autosetup -n libcamera-gaokun-%{version}-gaokun3

%build
export CXXFLAGS="%{optflags} -Wno-error=format-security"
meson setup redhat-linux-build . \
  --prefix=/opt/libcamera-gaokun \
  --sysconfdir=/etc \
  --libdir=lib \
  --libexecdir=libexec \
  --datadir=share \
  --buildtype=release \
  --auto-features=disabled \
  -Dudev=enabled \
  -Dpipelines=qcom-ife,simple,uvcvideo \
  -Dipas=qcom-ife,softisp \
  -Dcam=enabled \
  -Dv4l2=enabled \
  -Dgstreamer=disabled \
  -Ddocumentation=disabled \
  -Dtest=false \
  -Dlc-compliance=disabled \
  -Dqcam=disabled \
  -Dpycamera=disabled \
  -Dtracing=disabled \
  -Dwerror=false
meson compile -C redhat-linux-build

%install
DESTDIR=%{buildroot} meson install -C redhat-linux-build
install -d %{buildroot}/etc/ld.so.conf.d %{buildroot}/etc/profile.d
printf "/opt/libcamera-gaokun/lib\n" > %{buildroot}/etc/ld.so.conf.d/libcamera-gaokun.conf
cat > %{buildroot}/etc/profile.d/libcamera-gaokun.sh <<'EOF'
case ":$PATH:" in
  *:/opt/libcamera-gaokun/bin:*) ;;
  *) export PATH="/opt/libcamera-gaokun/bin:$PATH" ;;
esac
EOF

%post -p /sbin/ldconfig
%postun -p /sbin/ldconfig

%files
/opt/libcamera-gaokun/bin/cam
/opt/libcamera-gaokun/bin/libcamerify
/opt/libcamera-gaokun/lib/libcamera.so.*
/opt/libcamera-gaokun/lib/libcamera-base.so.*
/opt/libcamera-gaokun/lib/v4l2-compat.so
/opt/libcamera-gaokun/lib/libcamera/
/opt/libcamera-gaokun/libexec/libcamera/
/opt/libcamera-gaokun/share/libcamera/
/etc/ld.so.conf.d/libcamera-gaokun.conf
/etc/profile.d/libcamera-gaokun.sh

%files devel
/opt/libcamera-gaokun/include/libcamera/
/opt/libcamera-gaokun/lib/libcamera.so
/opt/libcamera-gaokun/lib/libcamera-base.so
/opt/libcamera-gaokun/lib/pkgconfig/libcamera*.pc

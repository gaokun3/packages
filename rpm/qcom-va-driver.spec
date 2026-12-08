%global debug_package %{nil}

Name:           qcom-va-driver
Version:        1.2.0
Release:        1.gaokun%{?dist}
Summary:        VA-API backend for Qualcomm Iris stateful V4L2 devices
License:        MIT
URL:            https://github.com/radxa-pkg/qcom-va-driver
Source0:        qcom-va-driver-%{version}.tar.gz

BuildRequires:  gcc gcc-c++ meson ninja-build pkgconf-pkg-config
BuildRequires:  libva-devel libdrm-devel mesa-libEGL-devel mesa-libGLES-devel
BuildRequires:  mesa-libgbm-devel vulkan-loader-devel glslang

%description
Experimental VA-API backend for Qualcomm Iris stateful V4L2 M2M hardware
video decoding and encoding, with the msm_drv_video.so alias and GStreamer
VA environment configuration.

%prep
%autosetup -n qcom-va-driver-%{version}

%build
meson setup redhat-linux-build . \
  --prefix=%{_prefix} \
  --libdir=%{_libdir} \
  --buildtype=release \
  -Dcdsp_vpp=disabled \
  -Dgpu_copy=enabled \
  -Dvulkan_vpp=enabled \
  -Dtests=false
meson compile -C redhat-linux-build

%install
DESTDIR=%{buildroot} meson install -C redhat-linux-build
install -Dm0644 packaging/environment/60-libva-v4l2.conf \
  %{buildroot}%{_prefix}/lib/environment.d/60-libva-v4l2.conf
install -Dm0644 packaging/environment/libva-v4l2.sh \
  %{buildroot}/etc/profile.d/libva-v4l2.sh

%files
%{_libdir}/dri/qcom_drv_video.so
%{_libdir}/dri/msm_drv_video.so
%{_libdir}/dri/v4l2_drv_video.so
%{_prefix}/lib/environment.d/60-libva-v4l2.conf
/etc/profile.d/libva-v4l2.sh
%{_datadir}/doc/qcom-va-driver/
%{_datadir}/licenses/qcom-va-driver/

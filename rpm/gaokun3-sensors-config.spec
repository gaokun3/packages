Name:           gaokun3-sensors-config
Version:        %{sensor_version}
Release:        1
Summary:        Board configuration for Gaokun3 SSC sensors
License:        LicenseRef-Gaokun3-Board-Configuration
BuildArch:      noarch
Requires:       hexagonrpc
Requires:       iio-sensor-proxy
Source0:        gaokun3-sensors-config.tar.gz

%description
Board-specific FastRPC, SLPI sensor data files and udev setup for
Huawei MateBook E Go 2023; requires the board firmware separately.

%prep
%setup -q -c

%install
mkdir -p %{buildroot}
cp -a usr %{buildroot}/

%files
/usr/lib/systemd/system/hexagonrpcd.service.d/gaokun3.conf
/usr/lib/udev/rules.d/99-gaokun3-sensors.rules
%dir /usr/share/gaokun3
%dir /usr/share/gaokun3/hexagonrpcd-root
/usr/share/gaokun3/hexagonrpcd-root/sensors
/usr/share/gaokun3/hexagonrpcd-root/socinfo

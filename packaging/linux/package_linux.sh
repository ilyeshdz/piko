#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BUNDLE_DIR="${BUNDLE_DIR:-${REPO_ROOT}/build/linux/x64/release/bundle}"
OUT_DIR="${OUT_DIR:-${REPO_ROOT}/dist-linux}"
RUN_NUMBER="${RUN_NUMBER:-1}"
APP_VERSION="${APP_VERSION:-0.1.0-alpha.${RUN_NUMBER}}"
DEB_VERSION="0.1.0~alpha.${RUN_NUMBER}"
RPM_VERSION="0.1.0"
RPM_RELEASE="0.alpha.${RUN_NUMBER}"

ICON_128="${REPO_ROOT}/macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_128.png"
ICON_256="${REPO_ROOT}/macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_256.png"
ICON_512="${REPO_ROOT}/macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_512.png"
ICON_SVG="${REPO_ROOT}/assets/branding/piko_app_icon.svg"
DESKTOP_TEMPLATE="${REPO_ROOT}/packaging/linux/piko.desktop"

if [[ ! -x "${BUNDLE_DIR}/piko" ]]; then
  echo "Missing Linux release binary at ${BUNDLE_DIR}/piko" >&2
  exit 1
fi

rm -rf "${OUT_DIR}"
mkdir -p "${OUT_DIR}"

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "${WORK_DIR}"' EXIT

# 1. Portable tar.gz
TAR_ROOT="${WORK_DIR}/tar/piko"
mkdir -p "${TAR_ROOT}"
cp -a "${BUNDLE_DIR}/." "${TAR_ROOT}/"
cp "${DESKTOP_TEMPLATE}" "${TAR_ROOT}/piko.desktop"
cp "${ICON_256}" "${TAR_ROOT}/piko.png"
tar -C "${WORK_DIR}/tar" -czf "${OUT_DIR}/piko-linux-x86_64.tar.gz" piko

# 2. Debian package (.deb)
DEB_DIR="${WORK_DIR}/deb"
mkdir -p \
  "${DEB_DIR}/DEBIAN" \
  "${DEB_DIR}/opt/piko" \
  "${DEB_DIR}/usr/bin" \
  "${DEB_DIR}/usr/share/applications" \
  "${DEB_DIR}/usr/share/icons/hicolor/128x128/apps" \
  "${DEB_DIR}/usr/share/icons/hicolor/256x256/apps" \
  "${DEB_DIR}/usr/share/icons/hicolor/512x512/apps" \
  "${DEB_DIR}/usr/share/icons/hicolor/scalable/apps"

cp -a "${BUNDLE_DIR}/." "${DEB_DIR}/opt/piko/"
ln -s /opt/piko/piko "${DEB_DIR}/usr/bin/piko"
cp "${DESKTOP_TEMPLATE}" "${DEB_DIR}/usr/share/applications/piko.desktop"
cp "${ICON_128}" "${DEB_DIR}/usr/share/icons/hicolor/128x128/apps/piko.png"
cp "${ICON_256}" "${DEB_DIR}/usr/share/icons/hicolor/256x256/apps/piko.png"
cp "${ICON_512}" "${DEB_DIR}/usr/share/icons/hicolor/512x512/apps/piko.png"
cp "${ICON_SVG}" "${DEB_DIR}/usr/share/icons/hicolor/scalable/apps/piko.svg"

cat > "${DEB_DIR}/DEBIAN/control" <<EOF
Package: piko
Version: ${DEB_VERSION}
Section: net
Priority: optional
Architecture: amd64
Maintainer: Piko contributors <https://github.com/ilyeshdz/piko>
Depends: libgtk-3-0t64 | libgtk-3-0, libwebkit2gtk-4.1-0 | libwebkit2gtk-4.0-37, libglib2.0-0t64 | libglib2.0-0
Description: Standalone desktop client for Yapin'
 Piko is an independent desktop application built for Yapin'.
 Early alpha build (${APP_VERSION}).
EOF

dpkg-deb --build --root-owner-group "${DEB_DIR}" "${OUT_DIR}/piko-linux-amd64.deb"

# 3. RPM package (.rpm)
RPM_TOPDIR="${WORK_DIR}/rpmbuild"
mkdir -p "${RPM_TOPDIR}"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
SPEC_PATH="${RPM_TOPDIR}/SPECS/piko.spec"

cat > "${SPEC_PATH}" <<EOF
%global __os_install_post %{nil}
%define _build_id_links none

Name:           piko
Version:        ${RPM_VERSION}
Release:        ${RPM_RELEASE}
Summary:        Standalone desktop client for Yapin'
License:        Proprietary
URL:            https://github.com/ilyeshdz/piko
BuildArch:      x86_64
AutoReqProv:    no
Requires:       gtk3, webkit2gtk4.1

%description
Piko is an independent desktop application built for Yapin'.
Early alpha build (${APP_VERSION}).

%install
rm -rf %{buildroot}
mkdir -p %{buildroot}/opt/piko
mkdir -p %{buildroot}/usr/bin
mkdir -p %{buildroot}/usr/share/applications
mkdir -p %{buildroot}/usr/share/icons/hicolor/128x128/apps
mkdir -p %{buildroot}/usr/share/icons/hicolor/256x256/apps
mkdir -p %{buildroot}/usr/share/icons/hicolor/512x512/apps
mkdir -p %{buildroot}/usr/share/icons/hicolor/scalable/apps

cp -a "${BUNDLE_DIR}/." %{buildroot}/opt/piko/
ln -s /opt/piko/piko %{buildroot}/usr/bin/piko
cp "${DESKTOP_TEMPLATE}" %{buildroot}/usr/share/applications/piko.desktop
cp "${ICON_128}" %{buildroot}/usr/share/icons/hicolor/128x128/apps/piko.png
cp "${ICON_256}" %{buildroot}/usr/share/icons/hicolor/256x256/apps/piko.png
cp "${ICON_512}" %{buildroot}/usr/share/icons/hicolor/512x512/apps/piko.png
cp "${ICON_SVG}" %{buildroot}/usr/share/icons/hicolor/scalable/apps/piko.svg

%files
/opt/piko
/usr/bin/piko
/usr/share/applications/piko.desktop
/usr/share/icons/hicolor/128x128/apps/piko.png
/usr/share/icons/hicolor/256x256/apps/piko.png
/usr/share/icons/hicolor/512x512/apps/piko.png
/usr/share/icons/hicolor/scalable/apps/piko.svg
EOF

rpmbuild -bb --define "_topdir ${RPM_TOPDIR}" "${SPEC_PATH}"
cp "${RPM_TOPDIR}"/RPMS/x86_64/*.rpm "${OUT_DIR}/piko-linux-x86_64.rpm"

# 4. AppImage (.AppImage)
APPDIR="${WORK_DIR}/Piko.AppDir"
mkdir -p \
  "${APPDIR}/usr/bin" \
  "${APPDIR}/usr/share/applications" \
  "${APPDIR}/usr/share/icons/hicolor/128x128/apps" \
  "${APPDIR}/usr/share/icons/hicolor/256x256/apps" \
  "${APPDIR}/usr/share/icons/hicolor/512x512/apps" \
  "${APPDIR}/usr/share/icons/hicolor/scalable/apps"

cp -a "${BUNDLE_DIR}/." "${APPDIR}/usr/bin/"
cp "${ICON_128}" "${APPDIR}/usr/share/icons/hicolor/128x128/apps/piko.png"
cp "${ICON_256}" "${APPDIR}/usr/share/icons/hicolor/256x256/apps/piko.png"
cp "${ICON_512}" "${APPDIR}/usr/share/icons/hicolor/512x512/apps/piko.png"
cp "${ICON_SVG}" "${APPDIR}/usr/share/icons/hicolor/scalable/apps/piko.svg"
cp "${ICON_256}" "${APPDIR}/piko.png"
ln -s piko.png "${APPDIR}/.DirIcon"

sed 's|^Exec=.*|Exec=piko|' "${DESKTOP_TEMPLATE}" > "${APPDIR}/piko.desktop"
cp "${APPDIR}/piko.desktop" "${APPDIR}/usr/share/applications/piko.desktop"

cat > "${APPDIR}/AppRun" <<'EOF'
#!/bin/sh
HERE="$(dirname "$(readlink -f "$0")")"
export LD_LIBRARY_PATH="$HERE/usr/bin/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
exec "$HERE/usr/bin/piko" "$@"
EOF
chmod 755 "${APPDIR}/AppRun"

APPIMAGETOOL="${WORK_DIR}/appimagetool-x86_64.AppImage"
curl -fsSL "https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage" -o "${APPIMAGETOOL}"
chmod +x "${APPIMAGETOOL}"

ARCH=x86_64 "${APPIMAGETOOL}" --appimage-extract-and-run --no-appstream "${APPDIR}" "${OUT_DIR}/piko-linux-x86_64.AppImage"
chmod 755 "${OUT_DIR}/piko-linux-x86_64.AppImage"

ls -lh "${OUT_DIR}"

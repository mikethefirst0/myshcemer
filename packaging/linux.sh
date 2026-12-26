#!/usr/bin/env bash
# Packs build/linux/x64/release/bundle into a .deb and a .tar.gz. Usage: packaging/linux.sh 1.6.0
set -euo pipefail
version=$1
bundle=build/linux/x64/release/bundle
root=$(mktemp -d)
chmod 755 "$root"
mkdir -p dist "$root/DEBIAN" "$root/opt/myshcemer" "$root/usr/bin" \
  "$root/usr/share/applications" "$root/usr/share/icons/hicolor/512x512/apps"
cp -r "$bundle/." "$root/opt/myshcemer/"
ln -s /opt/myshcemer/opora "$root/usr/bin/myshcemer"
cp web/icons/Icon-512.png "$root/usr/share/icons/hicolor/512x512/apps/myshcemer.png"
cat > "$root/usr/share/applications/dev.like007.opora.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=MyoScout
Name[ru]=Мышцемер
Comment=Muscle tests and personal exercises
Comment[ru]=Тесты мышц и личные упражнения
Exec=/opt/myshcemer/opora
Icon=myshcemer
Categories=Utility;Sports;
EOF
cat > "$root/DEBIAN/control" <<EOF
Package: myshcemer
Version: $version
Architecture: amd64
Maintainer: mikethefirst0 <49788524+mikethefirst0@users.noreply.github.com>
Depends: libgtk-3-0 | libgtk-3-0t64, libstdc++6, libgles2, libegl1
Recommends: zenity
Section: utils
Priority: optional
Description: Muscle tests and personal exercises
EOF
chmod -R u=rwX,go=rX "$root"
dpkg-deb --root-owner-group --build "$root" dist/Myshcemer-Linux.deb
mkdir -p dist/tar/Myshcemer
cp -r "$bundle/." dist/tar/Myshcemer/
tar -C dist/tar -czf dist/Myshcemer-Linux.tar.gz Myshcemer
rm -rf dist/tar "$root"

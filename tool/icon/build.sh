set -e
cd "$(dirname "$0")/../.."
# Исходники round, full, mask, fg и mono лежат рядом. Знак сгенерирован и очищен до трёх цветов.
R=android/app/src/main/res
for x in mdpi:48:108 hdpi:72:162 xhdpi:96:216 xxhdpi:144:324 xxxhdpi:192:432; do
  IFS=: read d a b <<< "$x"
  magick tool/icon/round.png -resize ${a}x$a $R/mipmap-$d/ic_launcher.png
  magick tool/icon/fg.png -resize ${b}x$b $R/mipmap-$d/ic_launcher_fg.png
  magick tool/icon/mono.png -resize ${b}x$b $R/mipmap-$d/ic_launcher_mono.png
done
mkdir -p $R/mipmap-anydpi-v26
cat > $R/mipmap-anydpi-v26/ic_launcher.xml <<X
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_bg"/>
    <foreground android:drawable="@mipmap/ic_launcher_fg"/>
    <monochrome android:drawable="@mipmap/ic_launcher_mono"/>
</adaptive-icon>
X
for f in ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png; do s=$(magick identify -format %w $f); magick tool/icon/full.png -resize ${s}x$s -alpha off $f; done
for f in macos/Runner/Assets.xcassets/AppIcon.appiconset/*.png; do s=$(magick identify -format %w $f); magick tool/icon/round.png -resize ${s}x$s $f; done
magick tool/icon/round.png -define icon:auto-resize=256,128,64,48,32,16 windows/runner/resources/app_icon.ico
for s in 192 512; do magick tool/icon/round.png -resize ${s}x$s web/icons/Icon-$s.png; magick tool/icon/mask.png -resize ${s}x$s web/icons/Icon-maskable-$s.png; done
magick tool/icon/round.png -resize 48x48 web/favicon.png

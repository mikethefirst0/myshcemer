set -e
cd "$(dirname "$0")/../.."
C=${CHROME:-/opt/pplx-chromium/chrome}
bars() { cat <<S
<g transform="translate(256 256) scale($1) translate(-256 -256)">
<rect x="176" y="104" width="136" height="58" rx="24" fill="#F4F2ED"/>
<rect x="196" y="178" width="148" height="62" rx="26" fill="#F4F2ED"/>
<rect x="192" y="256" width="164" height="66" rx="28" fill="#F0703A"/>
<rect x="146" y="338" width="188" height="70" rx="30" fill="#F4F2ED"/>
</g>
S
}
shot() { printf '<html><body style="margin:0">%s</body></html>' "$1" > /tmp/i.html
"$C" --headless=new --no-sandbox --disable-gpu --hide-scrollbars --default-background-color=00000000 --window-size=1024,1024 --screenshot="$2" file:///tmp/i.html >/dev/null 2>&1; }
svg() { echo "<svg xmlns='http://www.w3.org/2000/svg' width='1024' height='1024' viewBox='0 0 512 512' style='display:block'>$1</svg>"; }
shot "$(svg "<rect width='512' height='512' rx='112' fill='#0F4F5A'/>$(bars 1)")" tool/icon/round.png
shot "$(svg "<rect width='512' height='512' fill='#0F4F5A'/>$(bars 1)")" tool/icon/full.png
shot "$(svg "<rect width='512' height='512' fill='#0F4F5A'/>$(bars .78)")" tool/icon/mask.png
shot "$(svg "$(bars .62)")" tool/icon/fg.png
R=android/app/src/main/res
for x in mdpi:48:108 hdpi:72:162 xhdpi:96:216 xxhdpi:144:324 xxxhdpi:192:432; do
  IFS=: read d a b <<< "$x"
  magick tool/icon/round.png -resize ${a}x$a $R/mipmap-$d/ic_launcher.png
  magick tool/icon/fg.png -resize ${b}x$b $R/mipmap-$d/ic_launcher_fg.png
done
mkdir -p $R/mipmap-anydpi-v26 $R/values
cat > $R/mipmap-anydpi-v26/ic_launcher.xml <<X
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_bg"/>
    <foreground android:drawable="@mipmap/ic_launcher_fg"/>
</adaptive-icon>
X
cat > $R/values/colors.xml <<X
<?xml version="1.0" encoding="utf-8"?>
<resources><color name="ic_bg">#0F4F5A</color></resources>
X
for f in ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png; do s=$(magick identify -format %w $f); magick tool/icon/full.png -resize ${s}x$s -alpha off $f; done
for f in macos/Runner/Assets.xcassets/AppIcon.appiconset/*.png; do s=$(magick identify -format %w $f); magick tool/icon/round.png -resize ${s}x$s $f; done
magick tool/icon/round.png -define icon:auto-resize=256,128,64,48,32,16 windows/runner/resources/app_icon.ico
for s in 192 512; do magick tool/icon/round.png -resize ${s}x$s web/icons/Icon-$s.png; magick tool/icon/mask.png -resize ${s}x$s web/icons/Icon-maskable-$s.png; done
magick tool/icon/round.png -resize 48x48 web/favicon.png

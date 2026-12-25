param(
    [string]$Serial = $env:ANDROID_SERIAL,
    [string]$Zig = "$env:TEMP\x9-zig-tools\ziglang\zig.exe"
)
$ErrorActionPreference = 'Stop'
if (!$Serial) {
    $Serial = & adb get-serialno
    if ($LASTEXITCODE -or !$Serial) { throw 'Specify the X9 with -Serial when multiple devices are connected.' }
}
function Invoke-X9MenuAdb {
    & adb -s $Serial @args
    if ($LASTEXITCODE) {throw 'X9 ADB command failed'}
}
if ((Invoke-X9MenuAdb shell getprop ro.twrp.version) -ne '3.7.0_11-0') {throw 'Expected TWRP 3.7.0_11-0'}
$hash = Invoke-X9MenuAdb shell 'head -c 29743104 /dev/block/by-name/recovery | sha256sum'
if ($hash -notlike '3194c28ac5b7cc81f61d38679c2f9e91328e7ea284265a175704fde4fa65ff64 *') {throw 'Expected build 5'}
Invoke-X9MenuAdb shell 'test ! -e /tmp/x9-nav && test ! -e /tmp/x9-ir && grep -q navbar_btn_y% /twres/ui.xml'
$d = Join-Path $env:TEMP 'x9-live-nav'
New-Item -ItemType Directory -Path $d -Force | Out-Null
foreach ($f in 'ui.xml','landscape.xml') {Invoke-X9MenuAdb pull "/twres/$f" "$d\$f"}
python -B "$PSScriptRoot\x9_live.py" $d
if ($LASTEXITCODE) {throw 'Unexpected theme'}
& $Zig cc -target arm-linux-musleabihf -static -Os -s "$PSScriptRoot\x9_ir.c" -o "$d\x9-nav"
if ($LASTEXITCODE) {throw 'Build failed'}
foreach ($f in 'new-ui.xml','new-landscape.xml','x9-nav','x9-map') {Invoke-X9MenuAdb push "$d\$f" "/tmp/$f"}
Invoke-X9MenuAdb shell 'set -e; cp /twres/ui.xml /tmp/x9-old-ui.xml; cp /twres/landscape.xml /tmp/x9-old-landscape.xml; chmod 755 /tmp/x9-nav; nohup /tmp/x9-nav --nav </dev/null >/tmp/x9-nav.log 2>&1 &'
Start-Sleep -Seconds 2
Invoke-X9MenuAdb shell 'set -e; pidof x9-nav; timeout 8 twrp set tw_screen_timeout_secs 0; cp /tmp/new-ui.xml /twres/ui.xml; cp /tmp/new-landscape.xml /twres/landscape.xml; timeout 8 twrp reloadtheme'

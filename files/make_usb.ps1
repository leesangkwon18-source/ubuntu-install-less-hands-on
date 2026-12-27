# Make an automatic-install USB for Ubuntu 26.04.1 Desktop
# What it does: download the ISO, check its SHA-256, copy it to the USB, read it back and compare, add the answer file and the first-run script
# It does not format the USB or erase any disk. It stops if the USB is not empty.
# -Undo : remove the answer file from the USB after installing.  -Folder : for testing, use a folder instead of a USB
param([string]$Folder, [switch]$Undo)
$ErrorActionPreference = 'Stop'
# ---- Change these three if you need to (language, keyboard, time zone) ----
$locale = 'en_US.UTF-8'; $layout = 'us'; $tz = 'Etc/UTC'
$name = 'ubuntu-26.04.1-desktop-amd64.iso'
$url  = "https://releases.ubuntu.com/26.04.1/$name"
$good = '601e30fbf5d97759367c632e2c33630665039b7e2158fd068403da3ccf1bda1f'
$iso  = "$env:USERPROFILE\Downloads\$name"
$keyFile = "$env:USERPROFILE\.ssh\my_server_key"
function Say($t) { Write-Host "`n$t" -ForegroundColor Cyan }
function Stop-Here($t) { throw "STOPPED: $t" }

# ---- Answer file template ----
$yaml = @'
autoinstall:
  version: 1
  interactive-sections:
    - storage
  locale: @LOCALE@
  keyboard:
    layout: @LAYOUT@
  timezone: @TZ@
  source:
    id: ubuntu-desktop-minimal
  identity:
    realname: @USER@
    username: @USER@
    hostname: @HOST@
    password: '@HASH@'
  ssh:
    install-server: true
    allow-pw: false
    authorized-keys:
      - '@KEY@'
  storage:
    layout:
      name: direct
  late-commands:
    - sed -i 's/^GRUB_CMDLINE_LINUX_DEFAULT=.*/GRUB_CMDLINE_LINUX_DEFAULT="quiet splash nomodeset"/' /target/etc/default/grub
    - curtin in-target -- update-grub
    - sed -i 's/^ENABLED=.*/ENABLED=yes/' /target/etc/ufw/ufw.conf
  shutdown: poweroff
'@

# ---- First-run script, to run once in the new Ubuntu ----
$start = @'
#!/bin/bash
# Run this once in a freshly installed Ubuntu. Usage: sudo bash start.sh
# Firewall -> wait for the network cable -> updates -> no sleep -> allow SSH from the home network
# It deletes no files and is safe to run more than once.
set -u; export LC_ALL=C.UTF-8 DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=l
say(){ echo; echo "[$1] $2"; }
die(){ echo; echo "STOP: $*"; echo "Take a photo of this screen and look up the reason."; exit 1; }
[ "$(id -u)" = 0 ] || die "please put sudo in front"
U=${SUDO_USER:-}; [ -n "$U" ] && [ "$U" != root ] || die "log in as your own user and run: sudo bash start.sh"

say 1/5 "Turning on the firewall"
ufw default deny incoming >/dev/null && ufw default allow outgoing >/dev/null && ufw --force enable >/dev/null || die "could not turn on the firewall"
ufw status verbose | grep -q '^Status: active' || die "the firewall is not active"
ufw status verbose | grep -q '^Default: deny (incoming)' || die "incoming connections are not blocked"
echo "   OK incoming connections are blocked"

say 2/5 "Waiting for the internet"
i=0
until ip -4 route | grep -q '^default'; do
  [ $i -ne 0 ] || echo "   >>> Plug in the network cable now. Waiting up to 10 minutes <<<"
  i=$((i+1)); [ $i -le 300 ] || die "no network. Plug in the cable and run the same command again"; sleep 2
done
echo "   OK network route found"

say 3/5 "Installing updates. This takes a few minutes. Please wait even if the text seems stuck"
A="apt-get -y -o DPkg::Lock::Timeout=600 -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold"
$A update || die "could not get the package list. Try again in a little while"
$A upgrade || die "the upgrade failed"
$A install curl tree openssh-server || die "could not install the tools"
L=@LOCALE@   # Screen language. An offline install cannot download language packs, so they are added here
if ! grep -q "^LANG=.*$L" /etc/default/locale; then
  $A install $(check-language-support -l "${L%%.*}") && locale-gen "$L" >/dev/null && update-locale LANG="$L" \
    && echo "   OK the language $L is used after a restart" || echo "   ! could not add the language $L. Carrying on with the rest"
fi

say 4/5 "Keeping the computer awake"
T="sleep.target suspend.target hibernate.target hybrid-sleep.target suspend-then-hibernate.target"
systemctl mask $T >/dev/null 2>&1
for t in $T; do [ "$(systemctl is-enabled "$t" 2>/dev/null)" = masked ] || die "could not mask $t"; done
I=$(id -u "$U"); g(){ sudo -u "$U" env XDG_RUNTIME_DIR="/run/user/$I" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$I/bus" gsettings set "$@"; }
g org.gnome.settings-daemon.plugins.power sleep-inactive-ac-type nothing && g org.gnome.desktop.session idle-delay 300 \
  && echo "   OK it will not sleep. Only the screen goes dark after 5 minutes" || echo "   ! could not change the screen settings. Change them in Settings by hand"

say 5/5 "Allowing SSH with a key from the home network"
mkdir -p /run/sshd; sshd -t || die "the SSH settings are wrong"
sshd -T | grep -qx 'passwordauthentication no' || die "password login is still on, so SSH was not allowed"
D=$(ip -4 route | awk '/^default/{for(i=1;i<NF;i++) if($i=="dev"){print $(i+1); exit}}')
N=$(ip -4 route show dev "$D" scope link | awk '$1 ~ /\//{print $1; exit}')
case "$N" in
  10.*|192.168.*|172.1[6-9].*|172.2[0-9].*|172.3[01].*)
    ufw allow from "$N" to any app OpenSSH >/dev/null || die "could not add the firewall rule"; echo "   OK SSH works from the home network only, with a key only" ;;
  *) echo "   ! This is not a private home address, so SSH was not allowed. This computer may be connected straight to the internet" ;;
esac
systemctl enable --now ssh >/dev/null 2>&1 || die "could not start the SSH server"
echo; echo "ALL OK. Everything is done."
echo "To log in from another computer:  user $U   address $(ip -4 -o addr show dev "$D" | awk '{split($4,a,"/"); print a[1]; exit}')"
[ ! -e /var/run/reboot-required ] || echo "Restart once to finish the updates."
'@

# ---- Turn the password into a hash (the SHA-512 crypt method Linux uses) ----
if (-not ('Crypt6' -as [type])) { Add-Type -TypeDefinition @'
using System; using System.Collections.Generic; using System.Security.Cryptography; using System.Text;
public static class Crypt6 {
  const string A = "./0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz";
  static byte[] H(List<byte> b) { using (var s = SHA512.Create()) return s.ComputeHash(b.ToArray()); }
  static void Add(List<byte> b, byte[] src, int n) { for (int i = 0; i < n; i++) b.Add(src[i % src.Length]); }
  public static string Salt() {
    var r = new byte[16]; using (var g = RandomNumberGenerator.Create()) g.GetBytes(r);
    var t = new StringBuilder(); foreach (var x in r) t.Append(A[x & 63]); return t.ToString();
  }
  public static string Make(string pw, string salt) {
    byte[] k = Encoding.UTF8.GetBytes(pw), s = Encoding.UTF8.GetBytes(salt);
    var b = new List<byte>(); b.AddRange(k); b.AddRange(s); b.AddRange(k); var alt = H(b);
    var a = new List<byte>(); a.AddRange(k); a.AddRange(s); Add(a, alt, k.Length);
    for (int i = k.Length; i > 0; i >>= 1) a.AddRange((i & 1) != 0 ? alt : k);
    var c = H(a);
    var d = new List<byte>(); for (int i = 0; i < k.Length; i++) d.AddRange(k);
    var p = new List<byte>(); Add(p, H(d), k.Length);
    d = new List<byte>(); for (int i = 0; i < 16 + c[0]; i++) d.AddRange(s);
    var q = new List<byte>(); Add(q, H(d), s.Length);
    for (int i = 0; i < 5000; i++) {
      var e = new List<byte>();
      if ((i & 1) != 0) e.AddRange(p); else e.AddRange(c);
      if (i % 3 != 0) e.AddRange(q);
      if (i % 7 != 0) e.AddRange(p);
      if ((i & 1) != 0) e.AddRange(c); else e.AddRange(p);
      c = H(e);
    }
    var o = new StringBuilder("$6$" + salt + "$"); int x = 0, y = 21, z = 42;
    for (int i = 0; i < 21; i++) {
      int v = (c[x] << 16) | (c[y] << 8) | c[z];
      for (int n = 0; n < 4; n++) { o.Append(A[v & 63]); v >>= 6; }
      int t = x; x = y + 1; y = z + 1; z = t + 1;
    }
    o.Append(A[c[63] & 63]); o.Append(A[c[63] >> 6]); return o.ToString();
  }
}
'@ }

# ---- 1. Pick the USB ----
if ($Folder) { $u = $Folder.TrimEnd('\') }
else {
  $v = @(Get-Volume | Where-Object { $_.DriveType -eq 'Removable' -and $_.DriveLetter -and $_.Size -gt 0 })
  if ($v.Count -ne 1) { Stop-Here "Exactly one USB stick must be plugged in. Found: $($v.Count)." }
  $u = "$($v[0].DriveLetter):"
  Write-Host ("Found USB: {0}  name '{1}'  size {2:N1} GB  format {3}" -f $u, $v[0].FileSystemLabel, ($v[0].Size / 1GB), $v[0].FileSystem)
  if ((Read-Host 'If this is the right USB, type y and press Enter') -ne 'y') { Stop-Here 'You did not answer y. Nothing was changed.' }
  if ($v[0].FileSystem -ne 'FAT32') { Stop-Here 'The USB is not FAT32. Format it as FAT32 in File Explorer and run this again.' }
}
$grub = "$u\boot\grub\grub.cfg"; $grubOld = "$u\boot\grub\grub_original.cfg"; $sheet = "$u\autoinstall.yaml"

if ($Undo) {
  if (Test-Path $sheet) { Remove-Item $sheet }
  if (Test-Path $grubOld) { Copy-Item $grubOld $grub -Force; Remove-Item $grubOld }
  Say 'The answer file is removed and the boot menu is back to the original.'; return
}

# ---- 2. The ISO file ----
$ready = (Test-Path "$u\casper\vmlinuz") -and (Test-Path "$u\my_start\copy_ok.txt")
if (-not $ready) {
  $left = @(Get-ChildItem -LiteralPath "$u\" -Force | Where-Object Name -ne 'System Volume Information')
  if ($left.Count) { Stop-Here "The USB is not empty ($($left.Count) items). Move what you want to keep, format it, and run this again." }
  if (-not $Folder -and $v[0].SizeRemaining -lt 7GB) { Stop-Here 'The USB is too small. Use one larger than 8 GB (16 GB recommended).' }
  if (-not (Test-Path $iso) -or (Get-Item $iso).Length -lt 6482409472) {
    Say 'Downloading the ISO (about 6.5 GB). If it is interrupted, run the same command again to resume.'
    & curl.exe -L -f -C - --retry 5 -o $iso $url; if ($LASTEXITCODE) { Stop-Here 'The download did not finish. Run this again.' }
  }
  Say 'Checking the SHA-256 of the ISO (about a minute).'
  if ((Get-FileHash $iso -Algorithm SHA256).Hash -ne $good) { Stop-Here "The SHA-256 does not match. Delete $iso and download it again." }
  Write-Host 'SHA-256 matches'

  # ---- 3. Copy to the USB, read it back and compare ----
  $back = Join-Path $env:TEMP ("usb_read_" + [guid]::NewGuid().ToString('N'))
  try {
    Mount-DiskImage $iso -Access ReadOnly | Out-Null
    $l = $null; foreach ($i in 1..30) { $l = (Get-DiskImage $iso | Get-Volume).DriveLetter; if ("$l" -match '^[A-Z]$') { break }; Start-Sleep 1 }
    if ("$l" -notmatch '^[A-Z]$') { Stop-Here 'The ISO opened but got no drive letter. Run this again.' }
    $s = "${l}:"
    Say 'Copying to the USB. This can take around 30 minutes. Leave it alone.'
    & robocopy "$s\" "$u\" /E /J /R:1 /W:1 /A-:RSH /NFL /NDL /NJH /NJS /NP; if ($LASTEXITCODE -ge 8) { Stop-Here 'The copy failed.' }
    Say 'Reading the USB back and comparing it with the original.'
    & robocopy "$u\" $back /E /J /R:1 /W:1 /XD 'System Volume Information' /NFL /NDL /NJH /NJS /NP; if ($LASTEXITCODE -ge 8) { Stop-Here 'Could not read the USB back.' }
    $all = 0; $bad = 0
    foreach ($f in Get-ChildItem "$s\" -Recurse -File -Force) {
      $all++; $r = Join-Path $back $f.FullName.Substring(3)
      if (-not (Test-Path -LiteralPath $r) -or (Get-FileHash -LiteralPath $f.FullName).Hash -ne (Get-FileHash -LiteralPath $r).Hash) { $bad++; Write-Host "Different: $($f.Name)" }
    }
    Write-Host "Files: $all, different: $bad"
    if ($bad -or $all -lt 100) { Stop-Here 'The USB copy is not correct. Try another USB.' }
  } finally {
    Dismount-DiskImage $iso | Out-Null
    if (Test-Path $back) { Remove-Item -LiteralPath $back -Recurse -Force }
  }
  New-Item -ItemType Directory -Force "$u\my_start" | Out-Null; Set-Content "$u\my_start\copy_ok.txt" "$all files" -Encoding ASCII
}

# ---- 4. Questions for you ----
function Ask-Secret($q) {
  $s = Read-Host $q -AsSecureString; $p = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
  try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($p) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($p) }
}
if ($Folder) { $user = ''; $pc = ''; $p1 = $p2 = $env:TESTPW }
else {
  Say 'Choose the names and the password for the new Ubuntu. Press Enter to use the name in brackets.'
  $user = Read-Host 'User name, lowercase (myuser)'; $pc = Read-Host 'Computer name, lowercase (my-server)'
  $p1 = Ask-Secret 'New password, 8 or more letters and numbers'; $p2 = Ask-Secret 'Once more'
}
if (-not $user) { $user = 'myuser' }; if (-not $pc) { $pc = 'my-server' }
if ($user -cnotmatch '^[a-z][a-z0-9]{0,30}$') { Stop-Here 'The user name must start with a lowercase letter and use only lowercase letters and numbers.' }
if ($user -in 'root', 'admin', 'ubuntu', 'daemon', 'sys', 'backup', 'mail', 'www') { Stop-Here 'Ubuntu already uses that name. Choose another.' }
if ($pc -cnotmatch '^[a-z][a-z0-9-]{0,30}$') { Stop-Here 'The computer name may use only lowercase letters, numbers and hyphens.' }
if ($p1 -cne $p2) { Stop-Here 'The two passwords are different. Run this again.' }
if ($p1 -cnotmatch '^[\x21-\x7e]{8,}$') { Stop-Here 'The password must be 8 or more plain ASCII characters with no spaces.' }
$hash = [Crypt6]::Make($p1, [Crypt6]::Salt()); $p1 = $p2 = $null

# ---- 5. The SSH key for logging in ----
if ($Folder) { $keyFile = Join-Path $Folder 'test_key' }
if (-not (Test-Path "$keyFile.pub")) {
  New-Item -ItemType Directory -Force (Split-Path $keyFile) | Out-Null
  Say 'Making an SSH key for logging in from this computer. When asked for a passphrase, choose one or just press Enter twice.'
  & ssh-keygen -t ed25519 -C my-server-key -f $keyFile; if ($LASTEXITCODE) { Stop-Here 'Could not make the key.' }
}
$key = ([IO.File]::ReadAllText("$keyFile.pub")).Trim()
if ($key -notmatch "^ssh-ed25519 [A-Za-z0-9+/=]+( [^']*)?$") { Stop-Here 'The public key does not look right.' }

# ---- 6. Add the answer file, boot menu and first-run script ----
$utf8 = New-Object Text.UTF8Encoding $false
$sheetText = $yaml.Replace("`r`n", "`n").Replace('@LOCALE@', $locale).Replace('@LAYOUT@', $layout).Replace('@TZ@', $tz).Replace('@USER@', $user).Replace('@HOST@', $pc).Replace('@HASH@', $hash).Replace('@KEY@', $key) + "`n"
$startText = $start.Replace('@LOCALE@', $locale).Replace("`r`n", "`n") + "`n"
if (-not (Test-Path $grubOld)) { Copy-Item $grub $grubOld }
$menu = "set timeout=10`nset default=0`nmenuentry `"INSTALL UBUNTU (asks before erasing)`" {`n set gfxpayload=keep`n linux /casper/vmlinuz nomodeset autoinstall --- quiet splash`n initrd /casper/initrd`n}`n"
$rest = [IO.File]::ReadAllText($grubOld).Replace("`r`n", "`n") -split "`n" | Where-Object { $_ -notmatch '^set timeout' }
$menu += $rest -join "`n"
New-Item -ItemType Directory -Force "$u\my_start" | Out-Null
foreach ($w in @(@($sheet, $sheetText), @($grub, $menu), @("$u\my_start\start.sh", $startText))) {
  [IO.File]::WriteAllText($w[0], $w[1], $utf8)
  if ([IO.File]::ReadAllText($w[0]) -cne $w[1]) { Stop-Here "Read back something different: $($w[0])" }
}
Say 'ALL OK. Eject the USB in File Explorer, unplug it, and label it "UBUNTU INSTALLER - ERASES DISKS".'
Write-Host "User: $user   Computer: $pc   Key: $keyFile"

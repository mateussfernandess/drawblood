# Uses the settings, the menu and the installer on a real desktop, with a real mouse and keyboard.
# It installs and then removes Drawblood for this user, so don't run it on a computer that uses it.
param([string]$Exe = ".\drawblood.exe", [string]$Out = ".\proof")
$ErrorActionPreference = "Stop"
$Exe = (Resolve-Path $Exe).Path
New-Item -ItemType Directory -Force $Out | Out-Null
$Out = (Resolve-Path $Out).Path
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @"
using System; using System.Text; using System.Collections.Generic; using System.Runtime.InteropServices;
public static class Hand {
  [StructLayout(LayoutKind.Sequential)] public struct R { public int L, T, Rt, B; }
  [StructLayout(LayoutKind.Sequential)] public struct P { public int X, Y; }
  delegate bool Each(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(Each e, IntPtr l);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassNameW(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr v);
  [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref P p);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out R r);
  [DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(P p);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint x, uint y, uint d, UIntPtr e);
  [DllImport("user32.dll")] public static extern void keybd_event(byte k, byte s, uint f, UIntPtr e);
  [DllImport("user32.dll")] public static extern bool PostMessageW(IntPtr h, uint m, UIntPtr w, IntPtr l);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern uint RegisterWindowMessageW(string s);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindowW(string c, string t);
  public static int Shown(params string[] classes) {
    int n = 0;
    EnumWindows((h, l) => { var s = new StringBuilder(99); GetClassNameW(h, s, 99);
      if (IsWindowVisible(h) && Array.IndexOf(classes, s.ToString()) >= 0) n++; return true; }, IntPtr.Zero);
    return n;
  }
  public static void Click() { mouse_event(2, 0, 0, 0, UIntPtr.Zero); System.Threading.Thread.Sleep(40); mouse_event(4, 0, 0, 0, UIntPtr.Zero); }
  public static void Key(params byte[] k) {
    foreach (var b in k) keybd_event(b, 0, 0, UIntPtr.Zero);
    Array.Reverse(k);
    foreach (var b in k) keybd_event(b, 0, 2, UIntPtr.Zero);
  }
}
"@
[void][Hand]::SetProcessDpiAwarenessContext([IntPtr](-4))
$script:bad = 0
function Check($what, $ok, $more = "") {
  if ($ok) { Write-Host "ok    $what $more" } else { Write-Host "FAIL  $what $more"; $script:bad++; Around }
}
function Until($test, $ms = 5000) {
  $t = [Diagnostics.Stopwatch]::StartNew()
  while ($t.ElapsedMilliseconds -lt $ms) { if (& $test) { return $true }; Start-Sleep -Milliseconds 20 }
  $false
}
function There($class) { [Hand]::FindWindowW($class, [NullString]::Value) -ne [IntPtr]::Zero }
# The window that would get a click on the panel is the panel.
function InFront() {
  $h = [Hand]::FindWindowW("DrawbloodPanel", [NullString]::Value); $r = New-Object Hand+R; [void][Hand]::GetWindowRect($h, [ref]$r)
  $p = New-Object Hand+P; $p.X = [int](($r.L + $r.Rt) / 2); $p.Y = [int](($r.T + $r.B) / 2)
  $h -ne [IntPtr]::Zero -and [Hand]::WindowFromPoint($p) -eq $h
}
# With the mouse outside of the window there is nothing to do, so it must use no processor time.
function Rests($what) {
  [void][Hand]::SetCursorPos(400, 300); Start-Sleep -Milliseconds 200; [void][Hand]::SetCursorPos(2, 2); Start-Sleep -Milliseconds 400
  $a = (Get-Process drawblood | Measure-Object CPU -Sum).Sum; Start-Sleep -Milliseconds 1500
  $b = (Get-Process drawblood | Measure-Object CPU -Sum).Sum
  Check "$what rests when the mouse leaves" ($b - $a -lt 0.15) "($([int](1000 * ($b - $a))) ms of 1500)"
}
function Around() {
  Get-Process drawblood -ErrorAction SilentlyContinue | ForEach-Object { Write-Host "      running: $($_.Id) $($_.Path)" }
  Write-Host "      home $(There 'DrawbloodHome'), panel $(There 'DrawbloodPanel'), overlay $(There 'DrawbloodView')"
}
function Appears($class) { Until { There $class } }
function Goes($class) { Until { -not (There $class) } }
# A place in the window, in its own units.
function ClickAt($x, $y) {
  $h = [Hand]::FindWindowW("DrawbloodPanel", [NullString]::Value); $k = [Hand]::GetDpiForWindow($h) / 96
  $p = New-Object Hand+P; $p.X = [int]($x * $k); $p.Y = [int]($y * $k); [void][Hand]::ClientToScreen($h, [ref]$p)
  [void][Hand]::SetCursorPos($p.X, $p.Y); Start-Sleep -Milliseconds 80; [Hand]::Click(); Start-Sleep -Milliseconds 250
}
function Photo($name, $margin = 12) {
  $h = [Hand]::FindWindowW("DrawbloodPanel", [NullString]::Value); $r = New-Object Hand+R; [void][Hand]::GetWindowRect($h, [ref]$r)
  $b = New-Object Drawing.Bitmap ($r.Rt - $r.L + 2 * $margin), ($r.B - $r.T + 2 * $margin)
  $g = [Drawing.Graphics]::FromImage($b); $g.CopyFromScreen($r.L - $margin, $r.T - $margin, 0, 0, $b.Size); $g.Dispose()
  $b.Save("$Out\$name.png"); $b
}
$key = "HKCU:\Software\Drawblood"; $run = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run"
$app = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\Drawblood"
$there = "$env:LOCALAPPDATA\Programs\Drawblood\drawblood.exe"
$link = "$([Environment]::GetFolderPath('Programs'))\Drawblood.lnk"
if (Test-Path $there) { Write-Host "Drawblood is installed here. This test would remove it."; exit 1 }
& $Exe stop | Out-Null
Remove-Item $key -Recurse -ErrorAction SilentlyContinue
$consoles = "ConsoleWindowClass", "CASCADIA_HOSTING_WINDOW_CLASS", "PseudoConsoleWindow"

try {
  $v = (Get-Item $Exe).VersionInfo
  Check "Windows knows its name and version" ($v.FileDescription -eq "Drawblood" -and $v.ProductVersion -match "^\d+\.\d+\.\d+") "($($v.FileDescription) $($v.ProductVersion))"
  $i = [Drawing.Icon]::ExtractAssociatedIcon($Exe).ToBitmap(); $i.Save("$Out\icon.png")
  $red = 0; foreach ($x in 0..($i.Width - 1)) { foreach ($y in 0..($i.Height - 1)) { $c = $i.GetPixel($x, $y); if ($c.R -gt 190 -and $c.G -lt 80) { $red++ } } }
  Check "Windows shows its icon" ($red -gt 30) "($red red pixels)"

  $before = [Hand]::Shown($consoles)
  # Explorer opens it, as a double click does. From here it would find our terminal.
  explorer.exe $Exe
  Check "opening it by hand shows the first window" (Until { There "DrawbloodPanel" } 15000)
  Start-Sleep -Milliseconds 1300
  Check "and no console" ([Hand]::Shown($consoles) -eq $before)
  $null = Photo "welcome"
  Check "in front of the other windows" (InFront)
  Rests "the first window"
  ClickAt 220 280
  Check "the settings open after installing" (Until { (There "DrawbloodHome") -and (There "DrawbloodPanel") } 10000)
  Start-Sleep -Milliseconds 1300
  Check "the program is in its place" (Test-Path $there)
  Check "and is the one running" ((Get-Process drawblood -ErrorAction SilentlyContinue).Path -eq $there)
  $s = (New-Object -ComObject WScript.Shell).CreateShortcut($link)
  Check "it's in the Start menu" ($s.TargetPath -eq $there) "($($s.TargetPath))"
  Check "it opens with Windows" ((Get-ItemProperty $run -ErrorAction SilentlyContinue).Drawblood -eq "`"$there`" --detached")
  Check "it's in the list of apps" ((Get-ItemProperty $app -ErrorAction SilentlyContinue).DisplayName -eq "Drawblood")
  Check "no console after installing" ([Hand]::Shown($consoles) -eq $before)
  $null = Photo "settings"
  Check "the settings are in front" (InFront)
  Rests "the settings window"

  ClickAt 380 330
  Check "a switch is kept" ((Get-ItemProperty $key -ErrorAction SilentlyContinue).Darken -eq 1)
  ClickAt 380 330
  Check "and can be put back" ((Get-ItemProperty $key -ErrorAction SilentlyContinue).Darken -eq 0)
  ClickAt 380 440
  Check "opening with Windows can be turned off" ($null -eq (Get-ItemProperty $run -ErrorAction SilentlyContinue).Drawblood)
  ClickAt 380 440
  ClickAt 330 162; [Hand]::Key(68); Start-Sleep -Milliseconds 200
  Check "a bare letter isn't taken as the shortcut" ((Get-ItemProperty $key -ErrorAction SilentlyContinue).Shortcut -eq "ctrl+alt+d")
  $null = Photo "asking"
  [Hand]::Key(17, 16, 120); Start-Sleep -Milliseconds 300
  Check "a new shortcut is kept" ((Get-ItemProperty $key -ErrorAction SilentlyContinue).Shortcut -eq "ctrl+shift+f9") "($((Get-ItemProperty $key -ErrorAction SilentlyContinue).Shortcut))"
  [Hand]::Key(17, 16, 120)
  Check "and works" (Appears "DrawbloodView"); Start-Sleep -Milliseconds 150; [Hand]::Key(27); $null = Goes "DrawbloodView"
  [Hand]::Key(17, 18, 68); Start-Sleep -Milliseconds 400
  Check "the old one doesn't" (-not (There "DrawbloodView"))
  ClickAt 330 162; [Hand]::Key(27); Start-Sleep -Milliseconds 200; [Hand]::Key(17, 16, 120)
  Check "Esc keeps the shortcut" ((Appears "DrawbloodView") -and (Get-ItemProperty $key -ErrorAction SilentlyContinue).Shortcut -eq "ctrl+shift+f9"); Start-Sleep -Milliseconds 150; [Hand]::Key(27); $null = Goes "DrawbloodView"
  ClickAt 330 162; [void][Hand]::SetCursorPos(5, 5); [Hand]::Key(18, 27); Start-Sleep -Milliseconds 500; [Hand]::Key(17, 16, 120)
  Check "leaving in the middle of choosing keeps the shortcut too" (Appears "DrawbloodView"); Start-Sleep -Milliseconds 150; [Hand]::Key(27); $null = Goes "DrawbloodView"
  & $Exe settings | Out-Null; Start-Sleep -Milliseconds 400
  ClickAt 220 505
  Check "Snip now closes the settings and snips" ((Appears "DrawbloodView") -and -not (There "DrawbloodPanel")); Start-Sleep -Milliseconds 150; [Hand]::Key(27); $null = Goes "DrawbloodView"

  # What the taskbar sends when the icon is used.
  $h = [Hand]::FindWindowW("DrawbloodHome", [NullString]::Value)
  $area = [Windows.Forms.Screen]::PrimaryScreen.WorkingArea; $x = $area.Right - 300; $y = $area.Bottom - 60
  [void][Hand]::PostMessageW($h, 0x8003, [UIntPtr][uint64](($y -shl 16) -bor $x), [IntPtr]0x1007b)
  Check "the right button opens a menu" (Until { [Hand]::Shown("#32768") -eq 1 })
  Start-Sleep -Milliseconds 400
  $b = New-Object Drawing.Bitmap 420, 260; $g = [Drawing.Graphics]::FromImage($b); $g.CopyFromScreen($x - 210, $y - 200, 0, 0, $b.Size); $b.Save("$Out\menu.png")
  [Hand]::Key(27); Check "Esc closes it" (Until { [Hand]::Shown("#32768") -eq 0 })
  [void][Hand]::PostMessageW($h, 0x8003, [UIntPtr][uint64](($y -shl 16) -bor $x), [IntPtr]0x10400)
  Check "a click on the icon snips" (Appears "DrawbloodView"); Start-Sleep -Milliseconds 150; [Hand]::Key(27); $null = Goes "DrawbloodView"
  # The taskbar restarted: everyone has to add their icon again.
  [void][Hand]::PostMessageW([IntPtr]0xffff, [Hand]::RegisterWindowMessageW("TaskbarCreated"), [UIntPtr]::Zero, [IntPtr]::Zero); Start-Sleep -Milliseconds 300

  & $Exe settings | Out-Null
  Check "drawblood settings opens them again" ((Appears "DrawbloodPanel") -and (Until { InFront })); Start-Sleep -Milliseconds 300
  Check "with what was chosen" ((Get-ItemProperty $key -ErrorAction SilentlyContinue).Shortcut -eq "ctrl+shift+f9")
  [Hand]::Key(27); Check "Esc closes the settings" (Goes "DrawbloodPanel")
  Check "and Drawblood keeps waiting" (There "DrawbloodHome")

  explorer.exe $Exe
  Check "another copy offers to update" (Until { There "DrawbloodPanel" } 15000); Start-Sleep -Milliseconds 1200
  $null = Photo "update"
  ClickAt 220 280
  Check "and does" (Until { (There "DrawbloodPanel") -and (Get-Process drawblood -ErrorAction SilentlyContinue).Path -eq $there } 10000)
  Check "keeping the settings" ((Get-ItemProperty $key -ErrorAction SilentlyContinue).Shortcut -eq "ctrl+shift+f9")
  Write-Host "memory while waiting: $([int]((Get-Process drawblood).WorkingSet64 / 1MB)) MB, private $([int]((Get-Process drawblood).PrivateMemorySize64 / 1MB)) MB"

  $line = (Get-ItemProperty $app -ErrorAction SilentlyContinue).UninstallString
  $null = cmd /c "`"$line`"" 2>&1
  Check "removing it ends it" (Until { $null -eq (Get-Process drawblood -ErrorAction SilentlyContinue) })
  Check "and leaves nothing" (Until { -not (Test-Path $there) -and -not (Test-Path (Split-Path $there)) -and -not (Test-Path $link) -and -not (Test-Path $key) -and -not (Test-Path $app) -and $null -eq (Get-ItemProperty $run -ErrorAction SilentlyContinue).Drawblood })

  # Downloaded and installed from a terminal.
  Set-Content $Exe -Stream Zone.Identifier "[ZoneTransfer]`r`nZoneId=3"
  & $Exe install | Write-Host
  Check "drawblood install works too" (Until { (There "DrawbloodHome") -and (Get-Process drawblood -ErrorAction SilentlyContinue).Path -eq $there })
  Check "the installed copy isn't marked as downloaded" ($null -eq (Get-Item $there -Stream Zone.Identifier -ErrorAction SilentlyContinue))
  Remove-Item $Exe -Stream Zone.Identifier
} finally {
  & $Exe uninstall | Out-Null
}
if ($script:bad) { Write-Host "$script:bad failed"; exit 1 }
Write-Host "all good"
exit 0

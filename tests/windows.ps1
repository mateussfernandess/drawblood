# Drives drawblood.exe on a real desktop with a real mouse and keyboard, and compares what it
# takes with what .NET sees on the screen.
param([string]$Exe = ".\drawblood.exe", [string]$Out = ".\proof")
$ErrorActionPreference = "Stop"
$Exe = (Resolve-Path $Exe).Path
New-Item -ItemType Directory -Force $Out | Out-Null
$Out = (Resolve-Path $Out).Path
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class Hand {
  [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr v);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint x, uint y, uint d, UIntPtr e);
  [DllImport("user32.dll")] public static extern void keybd_event(byte k, byte s, uint f, UIntPtr e);
  [DllImport("user32.dll")] public static extern uint GetClipboardSequenceNumber();
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindowW(string c, string t);
  public static bool There(string c) { return FindWindowW(c, null) != IntPtr.Zero; }
  public static void Down() { mouse_event(2, 0, 0, 0, UIntPtr.Zero); }
  public static void Up() { mouse_event(4, 0, 0, 0, UIntPtr.Zero); }
  public static void Right() { mouse_event(8, 0, 0, 0, UIntPtr.Zero); mouse_event(16, 0, 0, 0, UIntPtr.Zero); }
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
  if ($ok) { Write-Host "ok    $what $more" } else { Write-Host "FAIL  $what $more"; $script:bad++ }
}
function Screen($x, $y, $w, $h) {
  $b = New-Object Drawing.Bitmap $w, $h
  $g = [Drawing.Graphics]::FromImage($b); $g.CopyFromScreen($x, $y, 0, 0, $b.Size); $g.Dispose(); $b
}
function Same($a, $b) {
  if ($a.Size -ne $b.Size) { return $false }
  for ($y = 0; $y -lt $a.Height; $y += 3) { for ($x = 0; $x -lt $a.Width; $x += 3) {
    if (($a.GetPixel($x, $y).ToArgb() -band 0xffffff) -ne ($b.GetPixel($x, $y).ToArgb() -band 0xffffff)) { return $false } } }
  $true
}
function WaitFor($class, $want = $true, $ms = 4000) {
  $t = [Diagnostics.Stopwatch]::StartNew()
  while ($t.ElapsedMilliseconds -lt $ms) { if ([Hand]::There($class) -eq $want) { return $true }; Start-Sleep -Milliseconds 5 }
  $false
}
function Snip($line) {
  $p = Start-Process $Exe $line -PassThru -NoNewWindow
  $null = $p.Handle
  Check "overlay opens" (WaitFor "DrawbloodView")
  Start-Sleep -Milliseconds 150
  $p
}
function Done($p, $code) { Check "exit code $code" ($p.WaitForExit(5000) -and $p.ExitCode -eq $code) "(got $($p.ExitCode))" }

# Something colourful and still to look at.
$art = Join-Path $Out "art.ps1"
@'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$f = New-Object Windows.Forms.Form -Property @{ Text = "art"; StartPosition = "Manual"; Left = 60; Top = 60; Width = 640; Height = 460; TopMost = $true }
$f.Add_Paint({ param($s, $e) for ($i = 0; $i -lt 40; $i++) { for ($j = 0; $j -lt 28; $j++) {
  $c = [Drawing.Color]::FromArgb(($i * 6) % 256, ($j * 9) % 256, (($i * $j) * 5) % 256)
  $b = New-Object Drawing.SolidBrush $c; $e.Graphics.FillRectangle($b, $i * 16, $j * 16, 16, 16); $b.Dispose() } } })
[Windows.Forms.Application]::Run($f)
'@ | Set-Content $art
$canvas = Start-Process powershell "-NoProfile -File `"$art`"" -PassThru
Start-Sleep 5
$screen = [Windows.Forms.SystemInformation]::VirtualScreen
Write-Host "screen $screen"
$look = Screen 100 120 400 300
$colours = @{}; for ($y = 0; $y -lt 300; $y += 7) { for ($x = 0; $x -lt 400; $x += 7) { $colours[$look.GetPixel($x, $y).ToArgb()] = 1 } }
Check "there is something to photograph" ($colours.Count -gt 100) "($($colours.Count) colours)"
[void][Hand]::SetCursorPos(900, 700); Start-Sleep -Milliseconds 300

try {
  & $Exe grab --rect 100,120,400,300 --save $Out --name grab | Write-Host
  Check "grab matches the screen" (Same ([Drawing.Image]::FromFile("$Out\grab.png")) (Screen 100 120 400 300))
  $clip = [Windows.Forms.Clipboard]::GetImage()
  Check "the clipboard has it too" ($clip -and (Same $clip (Screen 100 120 400 300)))

  $want = Screen 150 150 351 251
  $p = Snip "snip --save `"$Out`" --name drag"
  [void][Hand]::SetCursorPos(150, 150); Start-Sleep -Milliseconds 60; [Hand]::Down()
  foreach ($k in 1..10) { [void][Hand]::SetCursorPos(150 + 35 * $k, 150 + 25 * $k); Start-Sleep -Milliseconds 15 }
  Start-Sleep -Milliseconds 900
  (Screen $screen.X $screen.Y $screen.Width $screen.Height).Save("$Out\overlay.png")
  $o = [Drawing.Image]::FromFile("$Out\overlay.png")
  $edge = $o.GetPixel(300 - $screen.X, 149 - $screen.Y)
  Check "the border is on the screen" (($edge.ToArgb() -band 0xffffff) -eq 0xdc1f3a) "$edge"
  $seq = [Hand]::GetClipboardSequenceNumber(); $t = [Diagnostics.Stopwatch]::StartNew(); [Hand]::Up()
  while ([Hand]::GetClipboardSequenceNumber() -eq $seq -and $t.ElapsedMilliseconds -lt 5000) { }
  Write-Host "time from letting go to the clipboard: $($t.ElapsedMilliseconds) ms"
  Done $p 0
  Check "drag matches the screen" (Same ([Drawing.Image]::FromFile("$Out\drag.png")) $want)

  $p = Snip "snip"; [Hand]::Key(27); Done $p 3
  $p = Snip "snip"; [Hand]::Right(); Done $p 3

  $p = Snip "snip --save `"$Out`" --name monitor"; [Hand]::Key(70); Done $p 0
  $m = [Drawing.Image]::FromFile("$Out\monitor.png"); $b = [Windows.Forms.Screen]::PrimaryScreen.Bounds
  Check "F takes the monitor" ($m.Width -eq $b.Width -and $m.Height -eq $b.Height) "$($m.Size)"

  [void][Hand]::SetCursorPos(300, 300)
  $p = Snip "snip --save `"$Out`" --name window"; [Hand]::Down(); Start-Sleep -Milliseconds 40; [Hand]::Up(); Done $p 0
  $m = [Drawing.Image]::FromFile("$Out\window.png")
  Check "a click takes the window" ($m.Width -gt 600 -and $m.Width -le 640 -and $m.Height -gt 440 -and $m.Height -le 460) "$($m.Size)"

  & $Exe | Write-Host
  Check "waits in the background" ((WaitFor "DrawbloodHome") -and $LASTEXITCODE -eq 0)
  $t = [Diagnostics.Stopwatch]::StartNew(); [Hand]::Key(17, 18, 68)
  Check "ctrl+alt+d opens it" (WaitFor "DrawbloodView")
  Write-Host "time from the shortcut to the overlay: $($t.ElapsedMilliseconds) ms"
  Start-Sleep -Milliseconds 100; [Hand]::Key(27)
  Check "Esc closes it" (WaitFor "DrawbloodView" $false)
  foreach ($n in 1..5) {
    [Hand]::Key(17, 18, 68); $a = WaitFor "DrawbloodView"; Start-Sleep -Milliseconds 60
    [Hand]::Key(27); Check "again, $n" ($a -and (WaitFor "DrawbloodView" $false))
  }
  & $Exe | Write-Host
  Check "running it again snips" (WaitFor "DrawbloodView"); Start-Sleep -Milliseconds 100; [Hand]::Key(27); [void](WaitFor "DrawbloodView" $false)
  & $Exe | Write-Host; [void](WaitFor "DrawbloodView"); & $Exe stop | Write-Host
  Check "stop ends it, even in the middle of a snip" ((WaitFor "DrawbloodHome" $false) -and (WaitFor "DrawbloodView" $false))
  & $Exe | Write-Host; [void](WaitFor "DrawbloodHome"); & $Exe stop | Write-Host
  Check "stop ends it" (WaitFor "DrawbloodHome" $false)
  & $Exe --hotkey d | Write-Host; Check "a bare letter is refused" ($LASTEXITCODE -eq 2)
} finally {
  & $Exe stop | Out-Null
  Stop-Process -Id $canvas.Id -ErrorAction SilentlyContinue
}
if ($script:bad) { Write-Host "$script:bad failed"; exit 1 }
Write-Host "all good"
exit 0

# Drives drawblood.exe on every monitor of this desktop, across their borders and scales, and
# compares what it takes with what .NET sees. It writes no picture of the screen to disk.
param([string]$Exe = ".\drawblood.exe")
$ErrorActionPreference = "Stop"
$Exe = (Resolve-Path $Exe).Path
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
  [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(long p);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassNameW(IntPtr h, System.Text.StringBuilder s, int n);
  public static string Over(int x, int y) {
    var s = new System.Text.StringBuilder(200);
    GetClassNameW(WindowFromPoint(((long)y << 32) | (uint)x), s, 200); return s.ToString();
  }
  [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int t, uint how);
  // Puts the window with this title above everything, without giving it the keyboard.
  public static bool Raise(string title) { return SetWindowPos(FindWindowW(null, title), new IntPtr(-1), 0, 0, 0, 0, 0x13); }
  public static bool There(string c) { return FindWindowW(c, null) != IntPtr.Zero; }
  public static void Down() { mouse_event(2, 0, 0, 0, UIntPtr.Zero); }
  public static void Up() { mouse_event(4, 0, 0, 0, UIntPtr.Zero); }
  public static void Key(byte k) { keybd_event(k, 0, 0, UIntPtr.Zero); keybd_event(k, 0, 2, UIntPtr.Zero); }
}
"@
[void][Hand]::SetProcessDpiAwarenessContext([IntPtr](-4))
$script:bad = 0
function Check($what, $ok, $more = "") {
  if ($ok) { Write-Host "ok    $what $more" } else { Write-Host "FAIL  $what $more"; $script:bad++ }
}
function Shoot($x, $y, $w, $h) {
  $b = New-Object Drawing.Bitmap $w, $h
  $g = [Drawing.Graphics]::FromImage($b); $g.CopyFromScreen($x, $y, 0, 0, $b.Size); $g.Dispose(); $b
}
# How many of the pixels it looks at differ, or -1 when the sizes do.
function Differ($a, $b) {
  if (-not $a -or $a.Width -ne $b.Width -or $a.Height -ne $b.Height) { return -1 }
  $n = 0
  for ($y = 0; $y -lt $a.Height; $y += 7) { for ($x = 0; $x -lt $a.Width; $x += 7) {
    if (($a.GetPixel($x, $y).ToArgb() -band 0xffffff) -ne ($b.GetPixel($x, $y).ToArgb() -band 0xffffff)) { $n++ } } }
  $n
}
function WaitFor($class, $want = $true, $ms = 4000) {
  $t = [Diagnostics.Stopwatch]::StartNew()
  while ($t.ElapsedMilliseconds -lt $ms) { if ([Hand]::There($class) -eq $want) { return $true }; Start-Sleep -Milliseconds 5 }
  $false
}
# Snips by dragging from one point to another, and returns the clipboard's picture.
function Drag($name, $x0, $y0, $x1, $y1, $rival = "") {
  [Windows.Forms.Clipboard]::Clear()
  [void][Hand]::SetCursorPos($x0, $y0); Start-Sleep -Milliseconds 150
  $p = Start-Process $Exe "snip" -PassThru -NoNewWindow; $null = $p.Handle
  Check "$name, overlay opens" (WaitFor "DrawbloodView"); Start-Sleep -Milliseconds 200
  if ($rival) { Check "$name, the other window goes up" ([Hand]::Raise($rival)); Start-Sleep -Milliseconds 300 }
  [void][Hand]::SetCursorPos($x0, $y0); Start-Sleep -Milliseconds 60; [Hand]::Down()
  foreach ($k in 1..10) { [void][Hand]::SetCursorPos($x0 + [int](($x1 - $x0) * $k / 10), $y0 + [int](($y1 - $y0) * $k / 10)); Start-Sleep -Milliseconds 15 }
  Start-Sleep -Milliseconds 200
  $over = [Hand]::Over($x1, $y1)
  Check "$name, the overlay is on top" ($over -eq "DrawbloodView") "($over)"
  $edge = (Shoot ([int](($x0 + $x1) / 2)) ([Math]::Min($y0, $y1) - 1) 1 1).GetPixel(0, 0)
  Check "$name, the border is on the screen" (($edge.ToArgb() -band 0xffffff) -eq 0xdc1f3a) "$edge"
  $seq = [Hand]::GetClipboardSequenceNumber(); $t = [Diagnostics.Stopwatch]::StartNew(); [Hand]::Up()
  # This process cleared the clipboard, so Windows asks it to let go: it has to answer messages.
  while ([Hand]::GetClipboardSequenceNumber() -eq $seq -and $t.ElapsedMilliseconds -lt 5000) { [Windows.Forms.Application]::DoEvents() }
  $ms = $t.ElapsedMilliseconds
  if (-not $p.WaitForExit(1000)) { [Hand]::Key(27) }
  Check "$name, copied quickly" ($ms -lt 1000) "($ms ms)"
  Check "$name, exit code 0" ($p.WaitForExit(5000) -and $p.ExitCode -eq 0) "(got $($p.ExitCode))"
  [Windows.Forms.Clipboard]::GetImage()
}

$all = [Windows.Forms.Screen]::AllScreens
$art = Join-Path $env:TEMP "drawblood-art.ps1"
@'
param([string]$Places)
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type 'using System; using System.Runtime.InteropServices; public static class Dpi { [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr v); }'
[void][Dpi]::SetProcessDpiAwarenessContext([IntPtr](-4))
$last = $null
foreach ($place in $Places.Split("_")) {
  $n = $place.Split("x") | ForEach-Object { [int]$_ }
  $f = New-Object Windows.Forms.Form -Property @{ Text = "art"; FormBorderStyle = "None"; StartPosition = "Manual"; ShowInTaskbar = $false; TopMost = $true; AutoScaleMode = "None" }
  $f.Bounds = New-Object Drawing.Rectangle $n[0], $n[1], $n[2], $n[3]
  $f.Add_Paint({ param($s, $e) for ($i = 0; $i -lt 64; $i++) { for ($j = 0; $j -lt 48; $j++) {
    $c = [Drawing.Color]::FromArgb(($i * 6) % 256, ($j * 9) % 256, (($i * $j) * 5) % 256)
    $b = New-Object Drawing.SolidBrush $c; $e.Graphics.FillRectangle($b, $i * 16, $j * 16, 16, 16); $b.Dispose() } } })
  $f.Show(); $last = $f
}
[Windows.Forms.Application]::Run($last)
'@ | Set-Content $art

# One patch of colour in the middle of each monitor.
$places = @($all | ForEach-Object { "$($_.Bounds.X + [int]($_.Bounds.Width / 2) - 300)x$($_.Bounds.Y + [int]($_.Bounds.Height / 2) - 220)x600x440" })
$canvas = Start-Process powershell "-NoProfile -ExecutionPolicy Bypass -File `"$art`" -Places $($places -join '_')" -PassThru -WindowStyle Hidden
Start-Sleep 4
$home0 = [Windows.Forms.Cursor]::Position
try {
  foreach ($s in $all) {
    $b = $s.Bounds; $n = $s.DeviceName.Replace("\\.\", "")
    Write-Host "$n $($b.Width)x$($b.Height) at $($b.X),$($b.Y)"
    $x = $b.X + [int]($b.Width / 2) - 200; $y = $b.Y + [int]($b.Height / 2) - 150
    $want = Shoot $x $y 401 301
    $colours = @{}; for ($j = 0; $j -lt 300; $j += 7) { for ($i = 0; $i -lt 400; $i += 7) { $colours[$want.GetPixel($i, $j).ToArgb()] = 1 } }
    Check "$n, there is something to photograph" ($colours.Count -gt 100) "($($colours.Count) colours)"
    $got = Drag $n $x $y ($x + 400) ($y + 300)
    $d = Differ $got $want
    Check "$n, the picture matches" ($d -eq 0) "($(if ($got) { "$($got.Width)x$($got.Height)" } else { 'no picture' }), $d pixels differ)"
    # Another window that is always on top goes above the overlay after it opened.
    $got = Drag "$n with a rival" $x $y ($x + 400) ($y + 300) "art"
    $d = Differ $got $want
    Check "$n with a rival, the picture matches" ($d -eq 0) "($d pixels differ)"
    # F takes the monitor under the mouse.
    [void][Hand]::SetCursorPos($x, $y); Start-Sleep -Milliseconds 150
    $p = Start-Process $Exe "snip" -PassThru -NoNewWindow; $null = $p.Handle
    [void](WaitFor "DrawbloodView"); Start-Sleep -Milliseconds 250; [Hand]::Key(70)
    $null = $p.WaitForExit(5000); $m = [Windows.Forms.Clipboard]::GetImage()
    Check "$n, F takes this monitor" ($m -and $m.Width -eq $b.Width -and $m.Height -eq $b.Height) "($($m.Width)x$($m.Height))"
  }
  # From the middle of the main monitor to the middle of each other one.
  $main = ($all | Where-Object { $_.Primary }).Bounds
  foreach ($s in ($all | Where-Object { -not $_.Primary })) {
    $n = "main to $($s.DeviceName.Replace("\\.\", ''))"; $b = $s.Bounds
    $x0 = $main.X + [int]($main.Width / 2); $y0 = $main.Y + [int]($main.Height / 2); $x1 = $b.X + [int]($b.Width / 2); $y1 = $b.Y + [int]($b.Height / 2)
    $w = [Math]::Abs($x1 - $x0) + 1; $h = [Math]::Abs($y1 - $y0) + 1
    $got = Drag $n $x0 $y0 $x1 $y1
    Check "$n, the size is right" ($got -and $got.Width -eq $w -and $got.Height -eq $h) "($($got.Width)x$($got.Height), wanted ${w}x$h)"
  }
} finally {
  if ([Hand]::There("DrawbloodView")) { [Hand]::Key(27) }
  Stop-Process -Id $canvas.Id -ErrorAction SilentlyContinue
  Remove-Item $art -ErrorAction SilentlyContinue
  [Windows.Forms.Clipboard]::Clear()
  [void][Hand]::SetCursorPos($home0.X, $home0.Y)
}
if ($script:bad) { Write-Host "$script:bad failed"; exit 1 }
Write-Host "all good"
exit 0

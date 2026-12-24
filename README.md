<div align="center">

<img src="docs/assets/banner.png" alt="Drawblood" width="100%">

**A snipping tool for Windows. One small exe, written in [Blood](https://github.com/anomalyco/blood), calling Win32 with no C in between.**

[Install](#install) · [Use it](#use-it) · [Why](#why-another-one) · [How it's made](#how-its-made)

[![ci](https://github.com/mateussfernandess/drawblood/actions/workflows/ci.yml/badge.svg)](https://github.com/mateussfernandess/drawblood/actions/workflows/ci.yml) [![made in Blood](https://img.shields.io/badge/made%20in-Blood-dc1f3a?labelColor=0a0a0a)](https://github.com/anomalyco/blood) [![MIT](https://img.shields.io/badge/license-MIT-8a8a8a?labelColor=0a0a0a)](LICENSE)

</div>

<img src="docs/assets/demo.gif" alt="Dragging a selection with Drawblood" width="100%">

<div align="center">

**[▶ Watch the film](docs/drawblood.mp4)**, 23 seconds, with sound. [A Blood program](film/src/story.blood) drew it and played it.

</div>

Press <kbd>Ctrl</kbd> <kbd>Alt</kbd> <kbd>D</kbd>, drag, let go. The picture is on your clipboard. No toast, no editor, no file you didn't ask for.

## Install

Download the zip from [Releases](https://github.com/mateussfernandess/drawblood/releases), open `drawblood.exe` and choose **Install**. It goes in your Start menu and opens with Windows. It's for your user only, so it asks for no administrator. **Just use it now** installs nothing.

It needs 64-bit Windows 10 or 11 and nothing else. The exe isn't signed, so Windows may warn you the first time. To remove it: Windows Settings, Apps, Installed apps.

Or build it on Windows, with [Blood](https://github.com/anomalyco/blood#get-started) 0.0.21:

```powershell
git clone https://github.com/mateussfernandess/drawblood
cd drawblood
blood pkg lock
blood build drawblood.main -o drawblood.exe
blood build dress.main -o dress.exe
.\dress.exe drawblood.exe
```

The last step gives it the icon and takes the console away.

## Use it

Drawblood waits next to the clock. Click the drop to snip, or right-click it for the menu.

<img src="docs/assets/settings.png" alt="The settings window: shortcut, saving, magnifier, darkening, pointer and opening with Windows" width="442">

The windows are in English, or in Portuguese if Windows is.

| While snipping | |
|---|---|
| Drag | Take that part |
| Click | Take the window under the mouse |
| <kbd>F</kbd> / <kbd>A</kbd> | Take this monitor / all of them |
| <kbd>←</kbd> <kbd>↑</kbd> <kbd>↓</kbd> <kbd>→</kbd> | Move by one pixel, or ten with <kbd>Shift</kbd> |
| <kbd>Enter</kbd> | Take what is outlined |
| <kbd>Esc</kbd> or right click | Cancel |

### From a terminal

```
drawblood            wait next to the clock; if it's already there, snip
drawblood settings   open the settings
drawblood snip       snip once and exit
drawblood grab --rect 0,0,800,600 --save .
drawblood stop       stop waiting
drawblood install    and uninstall
```

`drawblood` remembers these options, except the delay and the language. The other commands use them once.

| Option | |
|---|---|
| `--hotkey win+shift+x` | Another shortcut. If it's taken, Drawblood says so |
| `--save C:\Snips` | Also save every snip as a PNG |
| `--name "{date} {time} {w}x{h}"` | How to name those files |
| `--delay 3` | Wait before freezing the screen |
| `--pointer` | Include the mouse pointer |
| `--dim` | Darken what is outside the selection |
| `--no-loupe` | Hide the magnifier |
| `--lang en` | Language of the windows, `en` or `pt` |

It isn't a console program, so a terminal doesn't wait for it. In a script, `drawblood grab ... | Out-Null` does.

## Why another one

These are things people keep asking of the snipping tool that comes with Windows.

- **Fewer steps.** Let go of the mouse and it's done.
- **Speed.** On GitHub's Windows machine, the overlay is up 46 to 63 ms after the shortcut, and the picture is on the clipboard 7 to 9 ms after you let go. On a desktop with three monitors, that was 77 ms and 9 to 23 ms. [The test](tests/windows.ps1) prints these numbers on every run.
- **No grey sheet over the screen.** You see the real colours while you choose. `--dim` brings the sheet back.
- **Nothing in the way.** The screen is frozen before the overlay opens, so open menus stay in the picture and the overlay never does.
- **No surprise files.** Snips are saved only where you say, named how you say.
- **A pointer, if you want one.**

What the built-in tool does and this one doesn't: text recognition, drawing on the picture and recording. HDR screens aren't handled in any special way either.

## How it's made

<img src="docs/assets/languages.svg" alt="Languages: Blood 100%" width="420">

GitHub can't say it yet, so we will.

- [`win.blood`](src/win.blood) and [`shell.blood`](src/shell.blood) declare the Win32 functions and structures, and that's the whole bridge. The folder picker and the Start menu shortcut are COM objects, called through their tables.
- **Windows calls back into Blood in one place**, [a few lines long](src/app.blood). It puts the message in the queue and returns. The overlay doesn't need even that: it uses Windows' own `DefWindowProcW`.
- [`panel.blood`](src/panel.blood) draws the settings the same way the overlay is drawn. Windows only writes the words.
- [`icon.blood`](src/icon.blood) is the icon, as a formula. [`dress`](dress/src/main.blood) draws it in nine sizes and writes it into the exe, with no resource compiler.
- [`stage.blood`](src/stage.blood) draws the overlay, pixel by pixel, with no Windows in it. That's why the drips and the drop-shaped loupe have tests that run anywhere.
- CI [uses it on a real desktop](tests/windows.ps1), with a real mouse and keyboard, and compares every snip with the screen. It also [clicks through the settings, installs and removes it](tests/app.ps1).

```sh
blood test     # the drawing, settings, shortcuts and file names
blood check    # types and ownership
```

### The film

[`film/`](film) is a program too. It draws 1,380 frames on a made-up desktop, and the overlay in them comes from the same `draw` the tool calls. The music is written with Blood's `audio` package and the picture is encoded with its `ffv1` package.

```sh
blood build film.main -o film-maker
./film-maker drawblood.mkv
```

The result is lossless and 470 MB, so FFmpeg squeezed it into the MP4 above. That is the only step that isn't Blood.

### Known limits

The settings window works with the keyboard, but it draws its own switches, so screen readers can't read them yet. Every option is also in the terminal.

It has been tried on one desktop with three monitors, one of them vertical and one at another scale ([the test](tests/monitors.ps1)). If yours misbehave, please [open an issue](https://github.com/mateussfernandess/drawblood/issues). Blood is early pre-alpha, so expect this to need changes when the language moves.

Not affiliated with Microsoft or Anomaly. [MIT](LICENSE).

See also [Splatter](https://github.com/mateussfernandess/splatter), a forensic wall for your vibecoding session.

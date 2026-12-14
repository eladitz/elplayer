<p align="center"><img src="docs/icon.png" width="128" alt="Elplayer icon"></p>

<h1 align="center">Elplayer</h1>

<p align="center"><b>A video player for the Mac that opens anything, and steps through a whole folder.</b><br>
MP4, MOV, MKV, WebM, AVI, WMV, FLV and more, with clean dark controls that hide while you watch.</p>

<p align="center">
  <a href="https://github.com/eladitz/elplayer/releases/latest/download/Elplayer.dmg"><b>Download for Mac</b></a> ·
  <a href="https://ai.itzkin.com/elplayer">Website</a> ·
  <a href="https://ko-fi.com/eladitzkin">Support on Ko-fi ☕</a>
</p>

<p align="center"><img src="docs/player.png" width="720" alt="Elplayer playing a video, paused, with its controls showing"></p>

Free and open source. macOS 14 Sonoma or later. MKV, WebM, WMV and FLV play on Apple Silicon Macs; on Intel Macs
Elplayer plays what macOS itself can (MP4, MOV, M4V and the like).

## What it does

- **Opens anything:** MP4, MOV and M4V through macOS itself; MKV, WebM, AVI, WMV, FLV, MPG, TS and more through the
  bundled libVLC.
- **The whole folder:** open one video and ⏮ ⏭ step through the others in the folder, in name order. When a video
  ends, the next one starts.
- **Keyboard:** Space plays and pauses, ← → jump 5 seconds (with ⇧, 30), ↑ ↓ change the volume, F goes full screen,
  Esc leaves it.
- **Out of the way:** the controls hide while a video plays and come back when you move the mouse. The window fits the
  video's shape, and you can drag it from anywhere on the picture.
- **Open it any way:** drag a file onto the window or the Dock icon, double-click it in Finder, or use File ▸ Open.

## Build

```sh
./build.sh      # build/Elplayer.app (needs the Command Line Tools; takes libVLC from /Applications/VLC.app)
./package.sh    # build/Elplayer.dmg, signed and notarized when a Developer ID certificate is present
./install.sh    # build and install into /Applications
```

## Licence

GPL-3.0 (see [LICENSE](LICENSE)), because the bundled VLC plugins are GPL. Details and the VLC source:
[THIRD-PARTY.md](THIRD-PARTY.md).

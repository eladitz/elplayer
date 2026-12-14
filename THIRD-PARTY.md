# Third-party software in Elplayer

Elplayer plays MP4, MOV and the other formats macOS supports with Apple's AVFoundation.
For MKV, WebM, WMV, FLV and the rest it uses **libVLC 3.0.24** and 82 of its plugins, taken unmodified
from the VLC media player for Mac (Apple Silicon) and bundled in `Elplayer.app/Contents/Frameworks/vlc`.

- libVLC and libvlccore: GNU Lesser General Public License, version 2.1 or later.
- The VLC plugins: GNU General Public License, version 2 or later (some LGPL 2.1 or later).
  They include FFmpeg's libavcodec, built by VideoLAN under the GPL.
- VLC is © VideoLAN and the VLC authors: https://www.videolan.org/vlc/

Because the bundled plugins are GPL, Elplayer as distributed is under the GNU General Public License, version 3
(see LICENSE), which those "or later" licences allow.

**Source code.** The source of the exact VLC version bundled here is published by VideoLAN at
https://get.videolan.org/vlc/3.0.24/vlc-3.0.24.tar.xz. For three years from each Elplayer release I will also send
that source on request to anyone who asks: elad@itzkin.com.

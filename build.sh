#!/bin/zsh
# Builds Elplayer.app (Apple Silicon + Intel) with the Command Line Tools; no Xcode needed.
#   ./build.sh               direct download build
#   ./build.sh appstore      sandboxed Mac App Store build
#   ./build.sh sandbox-test  App Store sandbox, ad-hoc signed, for local testing
set -euo pipefail
MODE=${1:-direct}
BUILD=${BUILD:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}
FLAGS=()
[[ $MODE != direct ]] && FLAGS=(-D APPSTORE)
cd "$(dirname "$0")"
VERSION=1.0.0
APP=build/Elplayer.app
rm -rf "$APP" build/Elplayer.iconset
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

for arch in arm64 x86_64; do
    swiftc -parse-as-library -swift-version 5 -O \
        -target $arch-apple-macos14 "${FLAGS[@]}" \
        -Xlinker -rpath -Xlinker @executable_path/../Frameworks/vlc/lib \
        Sources/*.swift -o build/Elplayer-$arch
done
lipo -create build/Elplayer-arm64 build/Elplayer-x86_64 -output "$APP/Contents/MacOS/Elplayer"
rm build/Elplayer-arm64 build/Elplayer-x86_64

# libvlc and its plugins, for the formats AVFoundation can't open (MKV, WebM, WMV, FLV, …).
# Taken from an installed VLC (Apple silicon only); without it Elplayer still builds and plays the rest.
VLC_APP=${VLC_APP:-/Applications/VLC.app}
if [[ -d $VLC_APP/Contents/MacOS/lib ]]; then
    mkdir -p "$APP/Contents/Frameworks/vlc"
    ditto "$VLC_APP/Contents/MacOS/lib" "$APP/Contents/Frameworks/vlc/lib"
    # Only what local-file playback needs (VLC ships 337 plugins, ~88 MB: streaming, encoders, GUI, effects).
    plugins=(
        filesystem cache_read cache_block prefetch inflate skiptags                       # reading files
        mkv avi asf ogg mp4 ps ts es h26x mpgv vc1 real nuv nsv rawdv rawvid pva ty wav flacsys  # containers
        avcodec videotoolbox dav1d theora vorbis opus flac faad mpg123 araw lpcm adpcm     # decoders
        packetizer_a52 packetizer_av1 packetizer_copy packetizer_dts packetizer_flac packetizer_h264
        packetizer_hevc packetizer_mlp packetizer_mpeg4audio packetizer_mpeg4video
        packetizer_mpegaudio packetizer_mpegvideo packetizer_vc1
        subsdec spudec freetype                                                            # subtitles
        vout_macosx caopengllayer glconv_cvpx cvpx swscale yuvp i420_rgb i420_nv12 i420_10_p010
        i422_i420 yuy2_i420 yuy2_i422 grey_yuv rv32 deinterlace transform                  # picture
        auhal audio_format float_mixer integer_mixer trivial_channel_mixer simple_channel_mixer
        remap speex_resampler ugly_resampler                                                # sound
        logger console_logger dummy                                                         # plumbing
    )
    mkdir -p "$APP/Contents/Frameworks/vlc/plugins"
    for p in "${plugins[@]}"; do
        cp "$VLC_APP/Contents/MacOS/plugins/lib${p}_plugin.dylib" "$APP/Contents/Frameworks/vlc/plugins/"
    done
else
    echo "No VLC at $VLC_APP: building without MKV/WebM/WMV/FLV support"
fi

cp LICENSE "$APP/Contents/Resources/LICENSE.txt"
cp THIRD-PARTY.md "$APP/Contents/Resources/THIRD-PARTY.md"

swift Icon.swift build/Elplayer.iconset
iconutil -c icns build/Elplayer.iconset -o "$APP/Contents/Resources/Elplayer.icns"
rm -rf build/Elplayer.iconset

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Elplayer</string>
    <key>CFBundleDisplayName</key><string>Elplayer</string>
    <key>CFBundleIdentifier</key><string>com.itzkin.elplayer</string>
    <key>CFBundleExecutable</key><string>Elplayer</string>
    <key>CFBundleIconFile</key><string>Elplayer</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$BUILD</string>
    <key>ITSAppUsesNonExemptEncryption</key><false/>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.video</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSHumanReadableCopyright</key><string>Elad Itzkin</string>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key><string>Video File</string>
            <key>CFBundleTypeRole</key><string>Viewer</string>
            <key>LSHandlerRank</key><string>Alternate</string>
            <key>LSItemContentTypes</key>
            <array>
                <string>public.movie</string>
                <string>public.video</string>
                <string>public.mpeg</string>
                <string>public.mpeg-4</string>
                <string>com.apple.quicktime-movie</string>
                <string>public.avi</string>
                <string>public.3gpp</string>
                <string>public.3gpp2</string>
                <string>org.matroska.mkv</string>
                <string>org.webmproject.webm</string>
            </array>
        </dict>
    </array>
</dict>
</plist>
PLIST

./sign.sh "$APP" "$MODE"
echo "Built $APP ($MODE)"

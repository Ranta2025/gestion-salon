"""Regenerates the icon and splash images from the vector mark, one set per
palette of the app (lib/core/theme/app_palette.dart).

    python3 tool/icon/render.py
    dart run flutter_launcher_icons
    dart run flutter_native_splash:create

The two commands only cover the default palette. This script writes the pastel
images straight to the Android resources: the launcher switches between both.
Needs Chromium. After the last command keep UIStatusBarHidden set to false in
ios/Runner/Info.plist: the generator hides the status bar in the whole app.
"""
import pathlib
import subprocess

from mark import gradient, place

ROOT = pathlib.Path(__file__).resolve().parents[2]
WORK = ROOT / 'build' / 'icon'
OUT = ROOT / 'assets' / 'icon'
RES = ROOT / 'android' / 'app' / 'src' / 'main' / 'res'

PASTEL = {'start': '#FBCFE2', 'end': '#CDBCF3'}
PLUM = {'white': '#7D3C70', 'gold': '#FFF3C9'}

# File: (pixels, content on a 1024 x 1024 canvas). The launcher shows the
# central two thirds of the adaptive layers. The two splash files draw the mark
# at the same size on screen: 160 and 288 dp wide canvases at 4x.
IMAGES = {
    OUT / 'app_icon.png': (1024, gradient('a') + place('a', .86)),
    OUT / 'icon_background.png': (1024, gradient('b')),
    OUT / 'icon_foreground.png': (1024, place('c', .51)),
    OUT / 'icon_monochrome.png': (1024, place('d', .51, gold='#FFFFFF')),
    OUT / 'splash_mark.png': (640, place('e', .98)),
    OUT / 'splash_mark_android12.png': (1152, place('f', .98 * 640 / 1152)),
    OUT / 'pastel/splash_mark.png': (640, place('g', .98, **PLUM)),
    # One density each: Android scales them down.
    RES / 'mipmap-xxxhdpi/launcher_icon_pastel.png':
        (192, gradient('h', **PASTEL) + place('h', .86, **PLUM)),
    RES / 'drawable-xxxhdpi/ic_launcher_pastel_background.png':
        (432, gradient('i', **PASTEL)),
    RES / 'drawable-xxxhdpi/ic_launcher_pastel_foreground.png':
        (432, place('j', .51, **PLUM)),
    RES / 'drawable-xxxhdpi/android12splash_pastel.png':
        (1152, place('k', .98 * 640 / 1152, **PLUM)),
}

WORK.mkdir(parents=True, exist_ok=True)
for file, (size, content) in IMAGES.items():
    file.parent.mkdir(parents=True, exist_ok=True)
    page = WORK / f'{file.parent.name}-{file.stem}.html'
    page.write_text(
        '<!doctype html><body style="margin:0;overflow:hidden">'
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" '
        f'width="{size}" height="{size}" style="display:block">{content}</svg>')
    subprocess.run(
        ['chromium', '--headless', '--disable-gpu', '--hide-scrollbars',
         '--default-background-color=00000000', f'--window-size={size},{size}',
         f'--screenshot={file}', page.as_uri()],
        check=True, capture_output=True, timeout=60)
    print(file.relative_to(ROOT), size)

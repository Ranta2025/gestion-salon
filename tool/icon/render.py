"""Regenerates the PNG files in assets/icon from the vector mark.

    python3 tool/icon/render.py
    dart run flutter_launcher_icons
    dart run flutter_native_splash:create

Needs Chromium. After the last command keep UIStatusBarHidden set to false in
ios/Runner/Info.plist: the generator hides the status bar in the whole app.
"""
import pathlib
import subprocess

from mark import gradient, place

ROOT = pathlib.Path(__file__).resolve().parents[2]
WORK = ROOT / 'build' / 'icon'
OUT = ROOT / 'assets' / 'icon'

# Name: (pixels, content on a 1024 x 1024 canvas). The launcher shows the
# central two thirds of the adaptive layers. The two splash files draw the mark
# at the same size on screen: 160 and 288 dp wide canvases at 4x.
IMAGES = {
    'app_icon': (1024, gradient('a') + place('a', .86)),
    'icon_background': (1024, gradient('b')),
    'icon_foreground': (1024, place('c', .51)),
    'icon_monochrome': (1024, place('d', .51, gold='#FFFFFF')),
    'splash_mark': (640, place('e', .98)),
    'splash_mark_android12': (1152, place('f', .98 * 640 / 1152)),
}

WORK.mkdir(parents=True, exist_ok=True)
for name, (size, content) in IMAGES.items():
    page = WORK / f'{name}.html'
    page.write_text(
        '<!doctype html><body style="margin:0;overflow:hidden">'
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" '
        f'width="{size}" height="{size}" style="display:block">{content}</svg>')
    subprocess.run(
        ['chromium', '--headless', '--disable-gpu', '--hide-scrollbars',
         '--default-background-color=00000000', f'--window-size={size},{size}',
         f'--screenshot={OUT / (name + ".png")}', page.as_uri()],
        check=True, capture_output=True, timeout=60)
    print(name, size)

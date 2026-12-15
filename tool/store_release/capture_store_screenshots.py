#!/usr/bin/env python3
"""Takes the raw screens of the Google Play store listing from an Android emulator.

The pictures of the listing are framed (a background, a headline, the screen in a phone outline, one element
enlarged: `tool/store_release/frames/`). This tool takes what the frames are made from: the app's own screens,
unframed, each with a file that says where every labelled element of that screen sits.

Procedure and rules: the skill `eudaemonia-store-release` (.agents/skills/eudaemonia-store-release/SKILL.md).
Python 3 standard library only.

What `run` does:
  1. refuses any device that is not an emulator (the phone holds real notes);
  2. gives the emulator the shape of the pictures (1080 x 1920, 9:16), dark mode and a status bar that shows
     nothing of this machine;
  3. installs the store pictures build (previews/main_store_screenshots.dart: the production screens on the
     introduction's one example), opens each screen by the labels a screen reader reads, and takes each picture;
  4. installs the build with a second note and takes the actions of a note (`Merge` needs another note);
     installs the real app with empty data, locks the emulator (a temporary PIN, a black wallpaper, airplane
     mode so that no carrier is named) and takes the lock screen with the app's notification;
  5. puts the emulator back as it was and checks every picture (size, no transparency, weight).

The files, all directly in the folder of `--out`, one name for each scene (no order: the composer chooses
the set and its order):
  synthesis_step, thoughts, note, lock_screen, edit_options, change_style, folders, private, search
  (the store set), welcome, one_tap_just_talk, folders_settings (spares), lock_screen_warm (only with
  --warm-palette: the lock screen again, with a warm system colour).
Each scene is a pair: <scene>.png (the emulator's whole screen, nothing retouched) and <scene>.labels.json
(a list of {"label", "bounds": [x1, y1, x2, y2]}, one for every labelled node on that screen, read from the
screen right after the screencap, in the picture's pixels). A scene whose labels cannot be read stops.

A warm lock screen, an alternative picture (`--warm-palette E5C98A` on `run` and on `prepare-lock`): after the
normal lock screen is taken, the emulator's system colour (Material You) is given that seed, as a phone with a
warm wallpaper colour has it, and Android itself draws the clock, the date and the notification's card warm;
`lock_screen_warm.png` is taken the same way. The picture is never recoloured. `prepare` remembers the system
colour setting it found and `restore` puts it back (or deletes it when there was none).

Single steps, for looking around when a label has changed: `labels`, `tap`, `key`, `type`, `shot`, `prepare`,
`restore`, `palette-status`, `palette-reset`.
If a run is interrupted, run `restore`: it also removes the temporary PIN. The lock screen's clock is the
machine's own, so the lock screen picture differs from run to run; a list may also rest one pixel higher or
lower. Pictures are compared by eye, not byte for byte.
"""
import argparse
import html
import json
import os
import re
import struct
import subprocess
import sys
import time
import zlib

PACKAGE = 'org.hashilabs.eudaemonia'
ACTIVITY = PACKAGE + '/.MainActivity'
WIDTH, HEIGHT, DENSITY = 1080, 1920, 420
MAX_BYTES = 8 * 1024 * 1024  # Google Play: up to 8 MB each
ADB = os.path.expanduser('~/Library/Android/sdk/platform-tools/adb')
PIN = '1234'  # of the emulator's lock screen, only while the lock screen pictures are taken
PALETTE_SETTING = 'theme_customization_overlay_packages'  # Settings.Secure: the system colour (Material You)
TOUCH_SLOP = 22  # pixels a finger moves before a list starts to follow it (8 dp at 420 dpi)

SERIAL = None
KEEP_AWAKE = False  # on the lock screen the display goes dark after a few seconds: every look wakes it first


def fail(message):
    print('STOP: ' + message, file=sys.stderr)
    sys.exit(2)


def adb(*args, binary=False, check=True, timeout=120):
    """One adb command on the emulator. Every command names the device."""
    result = subprocess.run([ADB, '-s', SERIAL, *args], capture_output=True, timeout=timeout)
    if check and result.returncode != 0:
        fail('adb %s failed: %s' % (' '.join(args), result.stderr.decode(errors='replace').strip()))
    return result.stdout if binary else result.stdout.decode(errors='replace')


def shell(command, **kw):
    return adb('shell', command, **kw)


def guard(serial, starting=False):
    """Only an emulator. The user's phone is never touched by this tool. `starting`: the emulator may not
    have registered yet (`ready`), so its own properties cannot be read yet; the serial alone decides."""
    global SERIAL
    if not re.fullmatch(r'emulator-\d+', serial or ''):
        fail('"%s" is not an emulator serial (emulator-NNNN). This tool never runs on a phone.' % serial)
    SERIAL = serial
    if starting:
        return
    if shell('getprop ro.kernel.qemu', check=False).strip() != '1' and shell('getprop ro.boot.qemu', check=False).strip() != '1':
        fail('%s does not say it is an emulator (ro.kernel.qemu / ro.boot.qemu).' % serial)


# --- what is on screen -------------------------------------------------------------------------------

NODE = re.compile(r'<node[^>]*?>')
ATTR = re.compile(r'([\w-]+)="([^"]*)"')
BOUNDS = re.compile(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]')


def unescape(text):
    """The dump's XML text as written on screen: &#10; is a line break, &#129513; a symbol outside the basic plane."""
    return html.unescape(text)


def nodes(strict=False, tries=3):
    """Every labelled thing on screen: (label, centre x, centre y, bounds). A screen that cannot be read gives
    nothing; `strict` makes that a stop instead (the labels written next to a picture must never be empty)."""
    xml = ''
    for _ in range(tries):
        if KEEP_AWAKE:
            shell('input keyevent KEYCODE_WAKEUP')
        # The old file is removed first: a dump that fails (a screen that never rests, such as a running
        # timer) must give nothing, never the labels of the screen before.
        xml = shell('rm -f /sdcard/store_ui.xml; uiautomator dump /sdcard/store_ui.xml >/dev/null 2>&1; '
                    'cat /sdcard/store_ui.xml 2>/dev/null', check=False)
        if '<node' in xml:
            break
    found = []
    for node in NODE.findall(xml):
        attrs = dict(ATTR.findall(node))
        bounds = BOUNDS.fullmatch(attrs.get('bounds', ''))
        if not bounds:
            continue
        x1, y1, x2, y2 = map(int, bounds.groups())
        for key in ('content-desc', 'text'):
            label = unescape(attrs.get(key, ''))
            if label:
                found.append((label, (x1 + x2) // 2, (y1 + y2) // 2, (x1, y1, x2, y2)))
    if strict and not found:
        fail('the labels on screen could not be read (%d tries): no file is written for this picture.' % tries)
    return found


def matches(label, want):
    """`want` is the whole label, or its first line, or with a trailing * its beginning, or with ~ in front a part of it."""
    if want.startswith('~'):
        return want[1:] in label
    if want.endswith('*'):
        return label.startswith(want[:-1])
    return label == want or label.split('\n')[0] == want


def find(want, index=0):
    hits = [n for n in nodes() if matches(n[0], want)]
    return hits[index] if len(hits) > index else None


def wait_for(want, seconds=20):
    end = time.time() + seconds
    while time.time() < end:
        hit = find(want)
        if hit:
            return hit
        time.sleep(0.5)
    fail('"%s" did not come on screen within %d s. Run `labels` to see what is there.' % (want, seconds))


def tap(want, index=0, settle=1.2, seconds=20):
    hit = wait_for(want, seconds)
    if index:
        hit = find(want, index)
    if not hit:
        fail('"%s" number %d is not on screen.' % (want, index + 1))
    if KEEP_AWAKE:
        shell('input keyevent KEYCODE_WAKEUP')
    shell('input tap %d %d' % (hit[1], hit[2]))
    time.sleep(settle)
    return hit


def back(settle=1.0):
    key('KEYCODE_BACK', settle)


def key(name, settle=1.0):
    if not re.fullmatch(r'KEYCODE_[A-Z0-9_]+', name):
        fail('"%s" is not a key code (KEYCODE_...).' % name)
    shell('input keyevent ' + name)
    time.sleep(settle)


def type_text(text, settle=1.0):
    """Types letters, digits, spaces and . , - into the field that has the focus (`input text`)."""
    if not re.fullmatch(r'[A-Za-z0-9 .,-]+', text):
        fail('type_text types only letters, digits, spaces and . , - (not "%s").' % text)
    shell("input text '%s'" % text.replace(' ', '%s'))
    time.sleep(settle)


def keyboard_shown():
    """Whether the on-screen keyboard is up: what the system's input method service says."""
    return 'mInputShown=true' in shell('dumpsys input_method', check=False)


def scroll_to(want, swipes=12):
    """Swipes the page up until the thing is on screen."""
    for _ in range(swipes):
        if find(want):
            return
        shell('input swipe %d %d %d %d 300' % (WIDTH // 2, int(HEIGHT * 0.75), WIDTH // 2, int(HEIGHT * 0.3)))
        time.sleep(1.0)
    fail('"%s" was not found by scrolling. Run `labels` to see what is there.' % want)


def fit_above(want, index=0, pad=40, bar='Search'):
    """Moves a list up, slowly and only as far as needed, until the thing is clear of the bottom row."""
    for _ in range(4):
        found = nodes()
        hits = [n for n in found if matches(n[0], want)]
        rows = [n for n in found if matches(n[0], bar)]
        if len(hits) <= index or not rows:
            fail('"%s" or "%s" is not on screen.' % (want, bar))
        need = hits[index][3][3] + pad - rows[0][3][1]
        if need <= 4:
            return
        y = int(HEIGHT * 0.62)
        shell('input swipe %d %d %d %d 1500' % (WIDTH // 2, y, WIDTH // 2, y - need - TOUCH_SLOP))
        time.sleep(1.0)


# --- pictures ----------------------------------------------------------------------------------------

def png_chunk(kind, data):
    return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff)


def labels_path(path):
    """The file next to a picture that says where its labelled elements sit: <scene>.png -> <scene>.labels.json."""
    return re.sub(r'\.png$', '', path) + '.labels.json'


def labels_of_screen():
    """What nodes() reads, as the file next to a picture holds it: label and bounds, in the picture's pixels.
    Two readings of one thing (its description and its text) are kept once."""
    listing, seen = [], set()
    for label, _, _, bounds in nodes(strict=True, tries=6):
        if (label, bounds) in seen:
            continue
        seen.add((label, bounds))
        listing.append({'label': label, 'bounds': list(bounds)})
    return listing


def shot(path):
    """A picture of the whole screen as a 24-bit PNG (no transparency), as Google Play asks, and next to it
    the labels of that screen (read right after the screencap). The files of an earlier run are removed first:
    a scene that stops leaves no old picture or labels that look like the new ones."""
    for old in (path, labels_path(path)):
        if os.path.exists(old):
            os.remove(old)
    if KEEP_AWAKE:
        shell('input keyevent KEYCODE_WAKEUP')
    time.sleep(1.0)  # the mark of the last touch and the scroll bar have faded
    raw = adb('exec-out', 'screencap', binary=True)
    listing = labels_of_screen()  # at once: before the picture is encoded, which takes a second or two
    width, height, pixel_format = struct.unpack('<III', raw[:12])
    if pixel_format != 1:
        fail('the emulator answered with pixel format %d, expected 1 (RGBA 8888).' % pixel_format)
    pixels = raw[len(raw) - width * height * 4:]
    rgb = bytearray(width * height * 3)
    rgb[0::3], rgb[1::3], rgb[2::3] = pixels[0::4], pixels[1::4], pixels[2::4]
    row = width * 3
    lines = bytearray()
    for y in range(height):
        lines.append(0)
        lines += rgb[y * row:(y + 1) * row]
    png = (b'\x89PNG\r\n\x1a\n' + png_chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 2, 0, 0, 0))
           + png_chunk(b'IDAT', zlib.compress(bytes(lines), 9)) + png_chunk(b'IEND', b''))
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    with open(path, 'wb') as out:
        out.write(png)
    with open(labels_path(path), 'w', encoding='utf-8') as out:  # one line for each label, bounds on it
        out.write('[\n' + ',\n'.join(' ' + json.dumps(entry, ensure_ascii=False) for entry in listing) + '\n]\n')
    print('picture %s  %d x %d  %d KB  %d labels' % (path, width, height, len(png) // 1024, len(listing)))


def check_picture(path):
    """What Google Play asks of a phone screenshot: PNG without transparency, 9:16, each side 320 to 3,840, up to 8 MB."""
    with open(path, 'rb') as f:
        data = f.read()
    problems = []
    if data[:8] != b'\x89PNG\r\n\x1a\n':
        return ['not a PNG']
    width, height, depth, colour = struct.unpack('>IIBB', data[16:26])
    if (width, height) != (WIDTH, HEIGHT):
        problems.append('%d x %d, expected %d x %d' % (width, height, WIDTH, HEIGHT))
    if width * 16 != height * 9:
        problems.append('not 9:16')
    if depth != 8 or colour != 2:
        problems.append('not a 24-bit PNG without transparency (depth %d, colour type %d)' % (depth, colour))
    if len(data) > MAX_BYTES:
        problems.append('%d bytes, more than 8 MB' % len(data))
    return problems


# --- the emulator's state ----------------------------------------------------------------------------

def demo(command, **extras):
    args = ' '.join('-e %s %s' % (k, v) for k, v in extras.items())
    shell('am broadcast -a com.android.systemui.demo -e command %s %s' % (command, args), check=False)


def clean_status_bar():
    """A status bar with a fixed time, Wi-Fi and a full battery: no carrier, no notification icon."""
    shell('settings put global sysui_demo_allowed 1')
    demo('exit')
    time.sleep(0.5)
    demo('enter')
    demo('clock', hhmm='0930')
    demo('network', mobile='hide')
    demo('network', wifi='show', level='4', fully='true')
    demo('battery', level='100', plugged='false', powersave='false')
    demo('notifications', visible='false')


STATE_FILE = '/data/local/tmp/eudae_store_release_state'


def remember_settings():
    """Keeps what `prepare` is about to change, once: an interrupted run must not overwrite it."""
    if shell('cat %s 2>/dev/null' % STATE_FILE, check=False).strip():
        return
    night = shell('cmd uimode night', check=False).strip().split(':')[-1].strip() or 'no'
    timeout = shell('settings get system screen_off_timeout', check=False).strip()
    shell("echo '%s %s' > %s" % (night, timeout if timeout.isdigit() else '60000', STATE_FILE), check=False)
    # Second line: the system colour as it is now (`null` when the setting does not exist), for `restore`.
    shell('settings get secure %s >> %s' % (PALETTE_SETTING, STATE_FILE), check=False)


def restore_settings():
    lines = shell('cat %s 2>/dev/null' % STATE_FILE, check=False).splitlines()
    state = lines[0].split() if lines else []
    if len(state) == 2:
        shell('cmd uimode night %s' % state[0], check=False)
        shell('settings put system screen_off_timeout %s' % state[1], check=False)
    if len(lines) > 1 and lines[1].strip():
        restore_palette(lines[1].strip())
    shell('rm -f %s' % STATE_FILE, check=False)
    shell('settings delete global sysui_demo_allowed', check=False)


def palette_value():
    return shell('settings get secure %s' % PALETTE_SETTING, check=False).strip()


def restore_palette(old):
    """Puts the system colour setting back as `prepare` found it: deleted when there was none (`null`). The old
    value is read from the state file on the emulator, so that no quotation of it passes through this tool."""
    if palette_value() == old:
        return
    if old == 'null':
        shell('settings delete secure %s' % PALETTE_SETTING, check=False)
    else:
        shell('settings put secure %s "$(sed -n 2p %s)"' % (PALETTE_SETTING, STATE_FILE), check=False)
    time.sleep(3)  # the system interface applies the colour again
    print('system colour setting put back: %s' % palette_value())


def prepare():
    """The shape of the pictures, dark mode and the clean status bar."""
    remember_settings()
    # A run that was interrupted may have left its lock on: the app's screens need the emulator open.
    shell('locksettings clear --old %s' % PIN, check=False)
    shell('locksettings set-disabled true', check=False)
    shell('wm size %dx%d' % (WIDTH, HEIGHT))
    shell('wm density %d' % DENSITY)
    shell('cmd uimode night yes', check=False)
    shell('settings put system screen_off_timeout 1800000', check=False)
    clean_status_bar()
    wake()
    time.sleep(1.5)
    print('emulator prepared: %s' % shell('wm size').strip().replace('\n', ', '))


def prepare_lock_screen():
    """A lock screen that shows the app's notification and nothing of this machine: a real lock (a temporary
    PIN, so that the app shows what it shows on a locked phone), a black wallpaper, airplane mode (the
    emulator's carrier name is a real company's), no user icon, no notification of another app."""
    shell('locksettings set-pin %s' % PIN, check=False)
    shell('locksettings set-disabled false', check=False)
    shell('cmd wallpaper set-dim-amount 1', check=False)
    shell('cmd connectivity airplane-mode enable', check=False)
    shell('settings put global user_switcher_enabled 0', check=False)
    # The lock screen's user icon goes only when the system interface starts again.
    shell('am crash com.android.systemui', check=False)
    time.sleep(7)
    clean_status_bar()
    time.sleep(4)
    clean_status_bar()  # a second time: the first can come before the interface has drawn its own Wi-Fi sign
    snooze_other_notifications()


def snooze_other_notifications():
    listing = shell('dumpsys notification --noredact', check=False)
    for key in re.findall(r'NotificationRecord\(.*? key=(\S+?): ', listing):
        if '|' + PACKAGE + '|' not in key:
            shell("cmd notification snooze --for 3600000 '%s'" % key, check=False)


def restore():
    shell('locksettings clear --old %s' % PIN, check=False)
    shell('locksettings set-disabled true', check=False)
    shell('cmd wallpaper set-dim-amount 0', check=False)
    shell('cmd connectivity airplane-mode disable', check=False)
    shell('settings delete global user_switcher_enabled', check=False)
    demo('exit')
    restore_settings()
    shell('wm size reset', check=False)
    shell('wm density reset', check=False)
    wake()
    print('emulator restored: %s' % shell('wm size').strip())


def palette_overlays():
    """What the system has applied of its colour: the middle tone of the accent and of the neutral palette, as the
    overlay service lists them (`color/system_accent1_500`, `color/system_neutral1_500`), so that a change of the
    colour can be seen."""
    listing = shell('dumpsys overlay', check=False)
    return '\n'.join(line.strip() for line in listing.splitlines()
                     if re.search(r'color/system_(accent1|accent3|neutral1|neutral2)_(500|900)\)', line))


def set_warm_palette(seed, style='TONAL_SPOT'):
    """Gives the emulator a system colour (Material You) with this seed, as a phone with a wallpaper of that colour
    has it: Android then draws the lock screen's clock, date and notification card in tones of it. The one
    thing set is the setting the Settings app writes (`theme_customization_overlay_packages`); `restore` puts back
    what `prepare` found. Waits until the system interface has applied it."""
    if not re.fullmatch(r'[0-9A-Fa-f]{6}', seed):
        fail('the palette seed is six hex digits, like E5C98A (not "%s").' % seed)
    if not re.fullmatch(r'[A-Z_]+', style):
        fail('the palette style is a name like TONAL_SPOT (not "%s").' % style)
    before = palette_overlays()
    value = json.dumps({
        'android.theme.customization.system_palette': seed.upper(),
        'android.theme.customization.accent_color': seed.upper(),
        'android.theme.customization.color_source': 'preset',
        'android.theme.customization.theme_style': style,
    }, separators=(',', ':'))
    shell("settings put secure %s '%s'" % (PALETTE_SETTING, value))
    end = time.time() + 30
    while time.time() < end and palette_overlays() == before:
        time.sleep(1)
    if palette_overlays() == before:
        fail('the system did not apply the colour %s within 30 s (palette-status shows what it has).' % seed)
    # Applied: let it settle (the interface draws itself again), and see that it stays.
    last = None
    for _ in range(10):
        time.sleep(1.5)
        now = palette_overlays()
        if now == last:
            break
        last = now
    time.sleep(2)
    print('system colour set: %s' % palette_value())


def palette_reset():
    """The system's own colour again: deletes the setting (a way back by hand, when a colour was set with
    `prepare-lock --warm-palette` without `prepare` before it, so that `restore` knows nothing of it)."""
    shell('settings delete secure %s' % PALETTE_SETTING, check=False)
    time.sleep(3)
    print('system colour setting: %s' % palette_value())


def palette_status():
    print('setting: %s' % palette_value())
    print(palette_overlays() or '(no palette overlay in the overlay service listing)')


def wake():
    shell('input keyevent KEYCODE_WAKEUP')
    shell('wm dismiss-keyguard', check=False)


def lock():
    shell('input keyevent KEYCODE_SLEEP')
    time.sleep(1.5)
    shell('input keyevent KEYCODE_WAKEUP')
    time.sleep(2.5)


def wait_ready(seconds=180):
    """Waits until the emulator has started: the one way to know without calling adb oneself."""
    end = time.time() + seconds
    # Until the emulator has registered, there is nothing to ask: wait for it to appear (the serial is
    # already known to be an emulator's, see guard).
    try:
        subprocess.run([ADB, '-s', SERIAL, 'wait-for-device'], capture_output=True, timeout=seconds)
    except subprocess.TimeoutExpired:
        fail('%s did not appear within %d s.' % (SERIAL, seconds))
    while time.time() < end:
        if shell('getprop sys.boot_completed', check=False).strip() == '1':
            print('%s is ready' % SERIAL)
            return
        time.sleep(3)
    fail('%s did not finish starting within %d s.' % (SERIAL, seconds))


def install(apk):
    if not os.path.isfile(apk):
        fail('no file at %s' % apk)
    out = adb('install', '-r', apk, check=False, timeout=300)
    if 'Success' not in out:
        fail('install of %s failed: %s' % (apk, out.strip()[-300:]))


def launch():
    # Emulator only (see guard): the app is stopped so that every run starts from the same screen.
    shell('am force-stop ' + PACKAGE)
    shell('am start -n ' + ACTIVITY)
    time.sleep(2.5)


# --- the pictures of the listing ---------------------------------------------------------------------

def app_scenes(out):
    """The app's own screens, from the store pictures build: the one example of the introduction."""
    launch()
    wait_for('Thoughts')

    # The first screen: the three thoughts, two spoken and one typed, each part of the note.
    tap('Thoughts')
    wait_for('~Synthesized in #N-01')
    fit_above('~Synthesized in #N-01', index=2, pad=50)
    shot(os.path.join(out, 'thoughts.png'))

    search_scene(out)

    # The second screen: the note written from them, opened, with the thoughts it came from.
    tap('Notes')
    tap("~Mom's birthday")
    tap('From 3 thoughts*')
    fit_above('#03*', pad=40)
    shot(os.path.join(out, 'note.png'))

    # How a note is written: the style chooser, reached from Edit.
    tap('Edit mode')
    tap('Style*')
    wait_for('Change style')
    shot(os.path.join(out, 'change_style.png'))
    back()
    tap('Read mode')

    # The folders: the panel of the second screen, with the two folders inside Work. Then, as a spare
    # picture, the list with its descriptions in Settings (a long page: the screen's edge cuts it where it will).
    tap('All notes')
    wait_for('Manage folders')
    wait_for('Clients*')
    shot(os.path.join(out, 'folders.png'))
    back()
    tap('Settings')
    wait_for('FOLDERS*')
    shot(os.path.join(out, 'folders_settings.png'))

    # The introduction, shown again from Settings: its steps carry their own words.
    scroll_to('Show introduction')
    tap('Show introduction')
    wait_for('Begin')
    time.sleep(1.5)
    shot(os.path.join(out, 'welcome.png'))
    tap('Begin')
    tap('Next')
    wait_for('Step 2 of 5')
    time.sleep(4)
    shot(os.path.join(out, 'one_tap_just_talk.png'))
    tap('Next')
    wait_for('Step 3 of 5')  # not taken: this step shows a typed thought that is not part of the example
    tap('Next')
    wait_for('Step 4 of 5')
    time.sleep(5)  # the example plays once, over about three seconds
    shot(os.path.join(out, 'synthesis_step.png'))
    tap('Next')
    wait_for('Done')
    time.sleep(4)
    shot(os.path.join(out, 'private.png'))
    tap('Done')


SEARCH_QUERY = 'cake'
# The field's hint is 'Search thoughts and notes', but the screen reader does not read it while the field is
# empty (measured 2026-12-15): the page is open when its empty-state line is on screen.
SEARCH_EMPTY_LINE = 'Type a word to search every thought and note.'


def search_scene(out):
    """Search: the bottom row's Search, the query `cake`, the two results (the example's third thought and its
    note), no keyboard. The app is on its main screen when this starts and is back on it when this ends."""
    tap('Search')
    wait_for(SEARCH_EMPTY_LINE)
    end = time.time() + 10
    while not keyboard_shown() and time.time() < end:  # the field has the focus when the keyboard is up
        time.sleep(0.5)
    type_text(SEARCH_QUERY)
    wait_for('~order a cake', seconds=15)
    wait_for("~#N-01 \u00b7 Mom's birthday", seconds=15)
    # The page asks for the keyboard when it opens; BACK closes the keyboard first and the page only the
    # next time. The keyboard may also be absent (a hardware keyboard): then BACK would leave the page.
    for _ in range(3):
        if not keyboard_shown():
            break
        back()
    if keyboard_shown():
        fail('the keyboard did not go away on BACK.')
    wait_for('~order a cake', seconds=5)
    wait_for("~#N-01 \u00b7 Mom's birthday", seconds=5)
    wait_for(SEARCH_QUERY)  # the field still holds the query: BACK did not leave the page
    shot(os.path.join(out, 'search.png'))
    back()  # the page itself
    wait_for('Search')  # the bottom row again


def edit_scene(out):
    """The actions of a note, from the build with a second note: `Merge` shows only when there is another."""
    launch()
    wait_for('Thoughts')
    tap('Notes')
    tap("~Mom's birthday")
    tap('Edit mode')
    wait_for('Merge*')
    shot(os.path.join(out, 'edit_options.png'))


def lock_scenes(out, warm=None, warm_style='TONAL_SPOT'):
    """The lock screen with the real app's notification, as on a phone in daily use. With `warm` (a seed such as
    E5C98A) it is taken a second time after the emulator has been given that system colour: the same screen, drawn
    by Android in warm tones (`lock_screen_warm.png`). Nothing in either picture is recoloured."""
    global KEEP_AWAKE
    shell('pm clear ' + PACKAGE, check=False)  # emulator only: the real app starts as a new install
    shell('pm grant %s android.permission.RECORD_AUDIO' % PACKAGE, check=False)
    shell('pm grant %s android.permission.POST_NOTIFICATIONS' % PACKAGE, check=False)
    launch()
    wait_for('Begin')  # a new install opens on its introduction; the notification is posted by now
    prepare_lock_screen()
    lock()
    KEEP_AWAKE = True
    # A first short recording starts the app's capture service, which follows the lock from then on: on a
    # locked phone the notification then carries the microphone and the pen, as on a phone in daily use.
    tap('Record a thought', settle=0.5)
    wait_for('Recording 0*', seconds=30)
    tap('Stop and save the recording')
    lock()
    wait_for('Write a thought', seconds=20)
    shot(os.path.join(out, 'lock_screen.png'))
    if warm:
        set_warm_palette(warm, warm_style)
        clean_status_bar()  # the interface drew itself again with the new colour
        lock()
        wait_for('Write a thought', seconds=20)
        shot(os.path.join(out, 'lock_screen_warm.png'))
    KEEP_AWAKE = False


def run(args):
    global KEEP_AWAKE
    out = args.out
    os.makedirs(out, exist_ok=True)
    prepare()
    try:
        if args.preview_apk:
            install(args.preview_apk)
            app_scenes(out)
        if args.second_note_apk:
            install(args.second_note_apk)
            edit_scene(out)
        if args.app_apk:
            install(args.app_apk)
            try:
                lock_scenes(out, args.warm_palette, args.warm_style)
            except SystemExit:
                # The lock screen depends on the system's timing: one more try from a clean lock.
                print('the lock screen pictures stopped; trying them once more')
                KEEP_AWAKE = False
                restore()
                prepare()
                lock_scenes(out, args.warm_palette, args.warm_style)
    finally:
        KEEP_AWAKE = False
        restore()
        if os.path.isdir(out):
            print('what was taken:')
            verify(out, stop=False)


def verify(out, stop=True):
    """Checks every PNG of the folder (and of its `extra` folder, where an older set has one); .json files are not read."""
    bad = False
    for folder in (out, os.path.join(out, 'extra')):
        if not os.path.isdir(folder):
            continue
        for name in sorted(os.listdir(folder)):
            if not name.endswith('.png'):
                continue
            problems = check_picture(os.path.join(folder, name))
            print('%-34s %s' % (name, 'ok' if not problems else 'NOT OK: ' + '; '.join(problems)))
            bad = bad or bool(problems)
    if bad and stop:
        sys.exit(1)


def main():
    sys.stdout.reconfigure(line_buffering=True)  # each line at once, also when the output goes to a file
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--serial', help='the emulator, e.g. emulator-5554 (never a phone); not needed for `verify`')
    sub = parser.add_subparsers(dest='command', required=True)
    r = sub.add_parser('run', help='prepare, take every scene (a .png and a .labels.json each, all in --out), restore, verify')
    r.add_argument('--out', required=True, help='one flat folder: synthesis_step.png, thoughts.png, note.png, ... each with its .labels.json')
    r.add_argument('--preview-apk', help='build of previews/main_store_screenshots.dart')
    r.add_argument('--second-note-apk', help='the same built with STORE_PICTURES_ENTRY=store_listing_second_note')
    r.add_argument('--app-apk', help='build of the real app, for the lock screen')
    r.add_argument('--warm-palette', metavar='RRGGBB', help='after the lock screen, give the emulator this system colour (Material You seed, e.g. E5C98A) and take lock_screen_warm.png as well')
    r.add_argument('--warm-style', default='TONAL_SPOT', help='the palette style of --warm-palette (TONAL_SPOT, VIBRANT, EXPRESSIVE, ...)')
    sub.add_parser('ready', help='wait until the emulator has started')
    sub.add_parser('prepare', help='the shape of the pictures, dark mode, a clean status bar')
    sub.add_parser('restore', help='put the emulator back (also after an interrupted run: it removes the PIN)')
    pl = sub.add_parser('prepare-lock', help='the lock screen of the pictures, locked; then use labels/tap/shot with --awake')
    pl.add_argument('--warm-palette', metavar='RRGGBB', help='also give the emulator this system colour (see run)')
    pl.add_argument('--warm-style', default='TONAL_SPOT', help='the palette style of --warm-palette')
    sub.add_parser('palette-status', help='print the system colour setting and what the system has applied of it')
    sub.add_parser('palette-reset', help='delete the system colour setting (the system\'s own colour again)')
    parser.add_argument('--awake', action='store_true', help='wake the screen before every look (single steps on the lock screen)')
    sub.add_parser('labels', help='print what a screen reader finds on screen')
    k = sub.add_parser('key', help='press one key, e.g. KEYCODE_BACK (to look for a way out of a screen)')
    k.add_argument('name')
    w = sub.add_parser('type', help='type letters, digits, spaces and . , - into the field that has the focus')
    w.add_argument('text')
    t = sub.add_parser('tap', help='tap the thing with this label')
    t.add_argument('label')
    t.add_argument('--index', type=int, default=0)
    s = sub.add_parser('shot', help='take one picture and, next to it, <name>.labels.json')
    s.add_argument('path')
    i = sub.add_parser('install', help='install a build on the emulator')
    i.add_argument('apk')
    sub.add_parser('launch', help='open the app freshly')
    v = sub.add_parser('verify', help='check every .png of a folder (and of its extra/ folder) against what Google Play asks; .json files are ignored')
    v.add_argument('out')
    args = parser.parse_args()

    if args.command == 'verify':
        return verify(args.out)
    if not args.serial:
        fail('name the emulator with --serial emulator-NNNN.')
    guard(args.serial, starting=args.command == 'ready')
    global KEEP_AWAKE
    KEEP_AWAKE = args.awake
    if args.command == 'ready':
        wait_ready()
        guard(args.serial)  # now that it has started, it must say it is an emulator
    elif args.command == 'prepare-lock':
        prepare_lock_screen()
        if args.warm_palette:
            set_warm_palette(args.warm_palette, args.warm_style)
        lock()
    elif args.command == 'palette-status':
        palette_status()
    elif args.command == 'palette-reset':
        palette_reset()
    elif args.command == 'run':
        run(args)
    elif args.command == 'prepare':
        prepare()
    elif args.command == 'restore':
        restore()
    elif args.command == 'labels':
        for label, x, y, _ in nodes():
            print('%4d %4d  %r' % (x, y, label[:110]))
    elif args.command == 'tap':
        print(tap(args.label, args.index))
    elif args.command == 'key':
        key(args.name)
    elif args.command == 'type':
        type_text(args.text)
    elif args.command == 'shot':
        shot(args.path)
    elif args.command == 'install':
        install(args.apk)
    elif args.command == 'launch':
        launch()


if __name__ == '__main__':
    main()

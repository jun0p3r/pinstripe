#!/usr/bin/env python3
"""Build the "Pinstripe Grey" Plymouth theme (script plugin).

Boot starts exactly like the firmware screen — the firmware (BGRT) logo, white
on black, in the firmware's position — then the background eases to classic
light grey while the logo cross-fades to dark grey, and a classic 12-spoke
spinner fades in underneath.

  python3 plymouth/make_theme.py <bgrt image | captured logo | -> <out theme dir>
          [--scale N] [--logo FILE] [--background grey|white|black|0-255] [--cut]
  python3 plymouth/make_theme.py --print-scale
  python3 plymouth/make_theme.py --fb-differs

Macs have no ACPI BGRT. Pass the logo captured by capture_logo.py
(/var/lib/pinstripe/firmware-logo.png, with its .json beside it), or "-" to
fade in a fallback logo (FALLBACK_LOGOS) instead of continuing the firmware's.
--logo FILE (SVG or image; its shape is used) draws your own artwork instead,
placed where the captured firmware logo was, or centred without a capture.

Plymouth draws script images at its device scale (1 or 2). On HiDPI laptops it
guesses 1 on the early simpledrm framebuffer and switches to 2 when the real GPU
driver loads, so the picture jumps mid-animation. --print-scale prints the
scale Plymouth would settle on for the internal panel; install.sh pins it with
DeviceScale= and passes it here so the BGRT logo is drawn 1:1.
"""
import glob
import json
import math
import re
import struct
import os
import shutil
import sys

from PySide6.QtCore import QPointF, QRectF, Qt
from PySide6.QtGui import QColor, QGuiApplication, QImage, QLinearGradient, QPainter, QPen

GREY = 0xcd                      # classic light-grey boot background
LOGO_TOP, LOGO_BOTTOM = QColor("#6e6e6e"), QColor("#3c3c3c")
SPINNER_PX = 44
FRAMES = 30                      # spinner frames per turn
SPOKES = 12
FALLBACK_LOGOS = ("/usr/share/pixmaps/system-logo-white.png",
                  "/usr/share/pixmaps/fedora_whitelogo_med.png")
FALLBACK_LOGO_PX = 128           # logical height of the fallback logo
FALLBACK_VALIGN = 0.40           # fallback logo, a little above centre
LOGO_GUESS = 0.11                # --logo without a capture: height / screen height, centred


def render_logo(path, height_px):
    """A user-supplied logo (SVG or raster) as white-on-black at height_px."""
    if path.lower().endswith(".svg"):
        from PySide6.QtSvg import QSvgRenderer
        r = QSvgRenderer(path)
        if not r.isValid():
            sys.exit(f"can't read {path}")
        size = r.defaultSize()
        w = max(1, round(height_px * size.width() / max(1, size.height())))
        shape = QImage(w, height_px, QImage.Format_ARGB32_Premultiplied)
        shape.fill(Qt.transparent)
        p = QPainter(shape)
        p.setRenderHint(QPainter.Antialiasing)
        r.render(p, QRectF(0, 0, w, height_px))
        p.end()
    else:
        shape = QImage(path).convertToFormat(QImage.Format_ARGB32_Premultiplied)
        if shape.isNull():
            sys.exit(f"can't read {path}")
        shape = shape.scaledToHeight(height_px, Qt.SmoothTransformation)
    # keep only the shape (alpha), drawn white on black
    white = QImage(shape.size(), QImage.Format_ARGB32_Premultiplied)
    white.fill(Qt.white)
    p = QPainter(white)
    p.setCompositionMode(QPainter.CompositionMode_DestinationIn)
    p.drawImage(0, 0, shape)
    p.end()
    out = QImage(shape.size(), QImage.Format_ARGB32)
    out.fill(Qt.black)
    p = QPainter(out)
    p.drawImage(0, 0, white)
    p.end()
    return out


def panel():
    """(width, height, width_mm, height_mm) of the internal panel, else the first
    connected output; None if nothing is found."""
    outs = sorted(glob.glob("/sys/class/drm/card*-*"),
                  key=lambda c: not re.search(r"-(eDP|LVDS|DSI)-", c))
    for c in outs:
        try:
            if open(f"{c}/status").read().strip() != "connected":
                continue
            w, h = map(int, open(f"{c}/modes").readline().split("x")[:2])
        except (OSError, ValueError):
            continue
        try:
            edid = open(f"{c}/edid", "rb").read()
            wmm, hmm = edid[21] * 10, edid[22] * 10       # EDID stores whole cm
        except (OSError, IndexError):
            wmm = hmm = 0
        return w, h, wmm, hmm
    return None


def firmware_fb():
    """(width, height) of the EFI framebuffer the firmware drew its logo in."""
    try:
        d = open("/sys/kernel/boot_params/data", "rb").read()
        return struct.unpack_from("<HH", d, 0x12)
    except (OSError, struct.error):
        return None


def plymouth_scale(w, h, wmm, hmm):
    """Plymouth's get_device_scale() for a real KMS driver (libply/ply-utils.c)."""
    if not wmm or not hmm or (wmm, hmm) in ((160, 90), (160, 100), (16, 9), (16, 10)):
        return 1
    diag_in = math.hypot(wmm, hmm) / 25.4
    dpi = math.hypot(w, h) / diag_in
    return 2 if dpi / (110 if diag_in >= 20 else 135) > 1.625 else 1


def luminance_mask(src):
    w, h = src.width(), src.height()
    mask = QImage(w, h, QImage.Format_ARGB32)
    for y in range(h):
        for x in range(w):
            c = QColor(src.pixel(x, y))
            mask.setPixelColor(x, y, QColor(0, 0, 0, round(0.2126 * c.red() + 0.7152 * c.green() + 0.0722 * c.blue())))
    return mask


def tinted(mask, brush_fn):
    out = QImage(mask.width(), mask.height(), QImage.Format_ARGB32)
    out.fill(Qt.transparent)
    p = QPainter(out)
    p.fillRect(0, 0, out.width(), out.height(), brush_fn())
    p.setCompositionMode(QPainter.CompositionMode_DestinationIn)
    p.drawImage(0, 0, mask)
    p.end()
    return out


def logos(src_path):
    return logos_from(QImage(src_path))


def logos_from(image):
    raw = image.convertToFormat(QImage.Format_ARGB32)
    src = QImage(raw.size(), QImage.Format_ARGB32)
    src.fill(Qt.black)
    p = QPainter(src)
    p.drawImage(0, 0, raw)
    p.end()
    mask = luminance_mask(src)
    ys = [y for y in range(mask.height()) if any(mask.pixelColor(x, y).alpha() > 40 for x in range(0, mask.width(), 2))]
    top, bottom = (min(ys), max(ys)) if ys else (0, mask.height())

    def grey():
        g = QLinearGradient(0, top, 0, bottom)
        g.setColorAt(0, LOGO_TOP)
        g.setColorAt(1, LOGO_BOTTOM)
        return g

    # the white version reproduces the firmware's own picture (on any black)
    white = QImage(src)
    for y in range(white.height()):
        for x in range(white.width()):
            c = QColor(src.pixel(x, y))
            c.setAlpha(mask.pixelColor(x, y).alpha())
            white.setPixelColor(x, y, c)
    return white, tinted(mask, grey)


def spinner_frame(i):
    s = SPINNER_PX * 4
    img = QImage(s, s, QImage.Format_ARGB32)
    img.fill(Qt.transparent)
    p = QPainter(img)
    p.setRenderHint(QPainter.Antialiasing)
    p.translate(s / 2, s / 2)
    lead = int(i * SPOKES / FRAMES)          # spoke-by-spoke, like the original
    for k in range(SPOKES):
        age = (lead - k) % SPOKES
        pen = QPen(QColor(64, 64, 64, int(255 * max(0.18, 1 - age / SPOKES))), s * 0.085)
        pen.setCapStyle(Qt.RoundCap)
        p.setPen(pen)
        a = math.radians(k * 360 / SPOKES - 90)
        p.drawLine(QPointF(math.cos(a) * s * 0.22, math.sin(a) * s * 0.22),
                   QPointF(math.cos(a) * s * 0.44, math.sin(a) * s * 0.44))
    p.end()
    return img.scaled(SPINNER_PX, SPINNER_PX, Qt.IgnoreAspectRatio, Qt.SmoothTransformation)


SCRIPT = r"""// Pinstripe Grey — fade from the firmware screen to a classic grey boot.
// Generated by make_plymouth_grey.py.

BG = %(bg).4f;              // final background, 0..1
HOLD = %(hold)d;                    // frames showing the firmware look (~0.2 s at 50 fps)
FADE = %(fade)d;                    // frames for black -> background; 0 = hard cut
SPIN_IN = %(spin_in)d;                 // frames for the spinner to fade in; 0 = at once
LOGO_VALIGN = %(valign).4f;   // firmware's vertical position for the logo
SPIN_GAP = 0.5;               // spinner sits this many logo heights below the logo

white_img = Image("logo-white.png");
grey_img = Image("logo-grey.png");
for (i = 0; i < %(frames)d; i++)
    spin_img[i] = Image("throbber-" + (i + 1) + ".png");

logo_white = Sprite(white_img);
logo_grey = Sprite(grey_img);
logo_grey.SetOpacity(0);
spin = Sprite(spin_img[0]);
spin.SetOpacity(0);

Window.SetBackgroundTopColor(0, 0, 0);
Window.SetBackgroundBottomColor(0, 0, 0);

// Lay out against the current display every frame: plymouthd may start
// before any display exists (UseSimpledrm=0 waits for the GPU driver), and
// a layout computed then would be for a 0x0 window.
fun layout () {
    W = Window.GetWidth();
    H = Window.GetHeight();
    global.lx = Math.Int((W - white_img.GetWidth()) / 2);
    global.ly = Math.Int((H - white_img.GetHeight()) * LOGO_VALIGN);
    global.spin_y = global.ly + white_img.GetHeight() + Math.Int(white_img.GetHeight() * SPIN_GAP);
    logo_white.SetPosition(global.lx, global.ly, 2);
    logo_grey.SetPosition(global.lx, global.ly, 3);
    spin.SetPosition(Math.Int((W - spin_img[0].GetWidth()) / 2), global.spin_y, 4);
}

// The clock starts with the first frame that has a display, so the
// animation isn't half over by the time the GPU driver shows anything.
global.t = 0;
fun refresh () {
    if (Window.GetWidth() < 1)
        return;
    global.t = global.t + 1;
    t = global.t;
    layout();
    if (FADE > 0) {
        p = Math.Clamp((t - HOLD) / FADE, 0, 1);
        e = p * p * (3 - 2 * p);                // smoothstep ease
    } else if (t > HOLD) {
        p = 1;
        e = 1;
    } else {
        p = 0;
        e = 0;
    }
    c = BG * e;
    Window.SetBackgroundTopColor(c, c, c);
    Window.SetBackgroundBottomColor(c, c, c);
    logo_white.SetOpacity(1 - e);
    logo_grey.SetOpacity(e);
    if (p >= 1) {
        if (SPIN_IN > 0)
            spin.SetOpacity(Math.Clamp((t - HOLD - FADE) / SPIN_IN, 0, 1));
        else
            spin.SetOpacity(1);
        spin.SetImage(spin_img[Math.Int(t * %(frames)d / 50) %% %(frames)d]);
    }
}
Plymouth.SetRefreshFunction(refresh);

// ---- password prompt (disk encryption) -------------------------------
fun display_normal () {
    global.prompt_sprite = NULL;
    global.entry_sprite = NULL;
    global.bullet_sprites = NULL;
    spin.SetOpacity(1);
}
fun display_password (prompt, bullets) {
    spin.SetOpacity(0);
    entry_img = Image("entry.png");
    ex = Math.Int((W - entry_img.GetWidth()) / 2);
    ey = spin_y;
    global.entry_sprite = Sprite(entry_img);
    global.entry_sprite.SetPosition(ex, ey, 5);
    global.prompt_sprite = Sprite(Image.Text(prompt, 0.25, 0.25, 0.25));
    global.prompt_sprite.SetPosition(Math.Int((W - global.prompt_sprite.GetImage().GetWidth()) / 2), ey - 28, 5);
    bullet_img = Image("bullet.png");
    global.bullet_sprites = NULL;
    for (i = 0; i < bullets && i < 24; i++) {
        global.bullet_sprites[i] = Sprite(bullet_img);
        global.bullet_sprites[i].SetPosition(ex + 8 + i * (bullet_img.GetWidth() + 2),
                                              ey + Math.Int((entry_img.GetHeight() - bullet_img.GetHeight()) / 2), 6);
    }
}
Plymouth.SetDisplayNormalFunction(display_normal);
Plymouth.SetDisplayPasswordFunction(display_password);
"""


def main():
    args = sys.argv[1:]
    if args == ["--print-scale"]:
        pn = panel()
        print(plymouth_scale(*pn) if pn else 1)
        return
    if args == ["--fb-differs"]:
        # 1 when the firmware drew in another mode than the panel's native one
        # (2017 MacBook Pro 13": 2880x1800 firmware, 2560x1600 panel); the
        # splash should then wait for the GPU driver instead of using simpledrm
        pn, fb = panel(), firmware_fb()
        print(1 if pn and fb and tuple(fb) != pn[:2] else 0)
        return
    scale = 1
    if "--scale" in args:
        i = args.index("--scale")
        scale = max(1, int(args[i + 1]))
        del args[i:i + 2]
    bg, fade, spin_in = GREY, 36, 15
    if "--background" in args:
        i = args.index("--background")
        v = args[i + 1]
        bg = {"grey": GREY, "white": 255, "black": 0}.get(v) if not v.isdigit() else int(v)
        if bg is None or not 0 <= bg <= 255:
            sys.exit("--background takes grey, white, black or 0-255")
        del args[i:i + 2]
    if "--cut" in args:                 # hard cut instead of a fade
        args.remove("--cut")
        fade, spin_in = 0, 0
    user_logo = None
    if "--logo" in args:
        i = args.index("--logo")
        user_logo = args[i + 1]
        del args[i:i + 2]
    src, out = args[0], args[1]

    app = QGuiApplication(sys.argv[:1])
    if os.path.isdir(out):
        for f in glob.glob(os.path.join(out, "*")):
            os.remove(f)
    os.makedirs(out, exist_ok=True)

    pn = panel()
    screen_h = pn[1] if pn else 1080
    hold = 10
    meta_path = os.path.splitext(src)[0] + ".json"
    if user_logo:
        # user artwork; geometry from the firmware capture when there is one,
        # else centred like most firmware logos
        if src != "-" and os.path.exists(meta_path):
            meta = json.load(open(meta_path))
            sx = (pn[0] / meta["fb_w"]) if pn else 1
            sy = (pn[1] / meta["fb_h"]) if pn else 1
            pad = 8                                     # capture_logo.py's crop margin
            nh = max(1, round((meta["h"] - 2 * pad) * sy))
            cy = (meta["y"] + meta["h"] / 2) * sy
        else:
            nh = round(screen_h * LOGO_GUESS)
            cy = screen_h / 2
        white, grey = logos_from(render_logo(user_logo, nh))
        valign = max(0.0, cy - nh / 2) / max(1, screen_h - nh)
    elif src == "-":
        src = next((f for f in FALLBACK_LOGOS if os.path.exists(f)), None)
        if not src:
            sys.exit("no firmware logo and no fallback logo found")
        white, grey = logos(src)
        px = FALLBACK_LOGO_PX * scale                    # device pixels
        white = white.scaledToHeight(px, Qt.SmoothTransformation)
        grey = grey.scaledToHeight(px, Qt.SmoothTransformation)
        valign = FALLBACK_VALIGN
        hold = 0                                        # nothing on screen to continue from
    elif os.path.exists(meta_path):
        # logo captured from the firmware framebuffer (capture_logo.py): scale
        # from the firmware's mode to the panel's native one
        meta = json.load(open(meta_path))
        white, grey = logos(src)
        sx = (pn[0] / meta["fb_w"]) if pn else 1
        sy = (pn[1] / meta["fb_h"]) if pn else 1
        nw, nh = round(white.width() * sx), round(white.height() * sy)
        white = white.scaled(nw, nh, Qt.IgnoreAspectRatio, Qt.SmoothTransformation)
        grey = grey.scaled(nw, nh, Qt.IgnoreAspectRatio, Qt.SmoothTransformation)
        valign = meta["y"] * sy / max(1, screen_h - nh)
    else:
        white, grey = logos(src)
        try:
            yoff = int(open("/sys/firmware/acpi/bgrt/yoffset").read())
        except Exception:
            yoff = 308
        valign = yoff / max(1, screen_h - white.height())

    # BGRT and the fallback are in device pixels; Plymouth multiplies images
    # by its device scale, so store them at 1/scale to land 1:1 on the panel.
    if scale > 1:
        white = white.scaled(white.width() // scale, white.height() // scale,
                             Qt.IgnoreAspectRatio, Qt.SmoothTransformation)
        grey = grey.scaled(grey.width() // scale, grey.height() // scale,
                           Qt.IgnoreAspectRatio, Qt.SmoothTransformation)

    white.save(os.path.join(out, "logo-white.png"))
    grey.save(os.path.join(out, "logo-grey.png"))
    for i in range(FRAMES):
        spinner_frame(i).save(os.path.join(out, f"throbber-{i + 1}.png"))
    for n in ("bullet.png", "entry.png", "lock.png"):
        p = os.path.join("/usr/share/plymouth/themes/spinner", n)
        if os.path.exists(p):
            shutil.copy(p, out)

    with open(os.path.join(out, "pinstripe-grey.script"), "w") as f:
        f.write(SCRIPT % {"bg": bg / 255, "valign": valign, "frames": FRAMES, "hold": hold,
                         "fade": fade, "spin_in": spin_in})
    with open(os.path.join(out, "pinstripe-grey.plymouth"), "w") as f:
        f.write("""[Plymouth Theme]
Name=Pinstripe Grey
Description=Fades from the firmware logo to a classic grey boot with a grey spinner
ModuleName=script

[script]
ImageDir=/usr/share/plymouth/themes/pinstripe-grey
ScriptFile=/usr/share/plymouth/themes/pinstripe-grey/pinstripe-grey.script
""")
    print(f"theme written to {out} (logo valign {valign:.4f}, scale {scale}, screen height {screen_h})")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Capture the firmware's boot logo on machines without ACPI BGRT (Macs).

The firmware leaves its logo in the EFI framebuffer. This copies it out during
a one-off boot in which nothing else draws on the screen first:

  capture_logo.py --arm       (root) install the capture service and add the
                              one-boot kernel arguments, then reboot
  capture_logo.py --capture   (run by pinstripe-capture-logo.service) copy the
                              framebuffer, crop the logo, undo --arm, reboot

The capture boot runs with Plymouth off, the GPU driver held back
(modprobe.blacklist) so the firmware picture stays untouched, and
iomem=relaxed so /dev/mem may read the framebuffer that simpledrm claimed.

Output: /var/lib/pinstripe/firmware-logo.png (white-on-black crop, firmware
pixels) and firmware-logo.json ({fb_w, fb_h, x, y, w, h}). make_theme.py
rescales both to the panel's native mode.
"""
import json
import mmap
import os
import re
import shutil
import struct
import subprocess
import sys

STATE = "/var/lib/pinstripe"
LOGO = os.path.join(STATE, "firmware-logo.png")
META = os.path.join(STATE, "firmware-logo.json")
UNIT = "/etc/systemd/system/pinstripe-capture-logo.service"
HELPER = "/usr/local/libexec/pinstripe-capture-logo"
MARK = "pinstripe.capture"


def gpu_modules():
    """Kernel modules driving the GPUs (i915, amdgpu, nouveau, ...)."""
    mods = set()
    for drv in os.listdir("/sys/class/drm"):
        if not re.fullmatch(r"card\d+", drv):
            continue
        link = f"/sys/class/drm/{drv}/device/driver/module"
        if os.path.islink(link):
            mods.add(os.path.basename(os.readlink(link)))
    mods.discard("simpledrm")
    return sorted(mods)


def kernel_args():
    args = [MARK, "iomem=relaxed", "plymouth.enable=0", "rd.plymouth=0"]
    args += [f"modprobe.blacklist={m}" for m in gpu_modules()]
    return " ".join(args)


def grubby(flag, args):
    subprocess.run(["grubby", "--update-kernel=DEFAULT", f"{flag}={args}"], check=True)


def arm():
    os.makedirs(os.path.dirname(HELPER), exist_ok=True)
    shutil.copy(os.path.abspath(__file__), HELPER)
    os.chmod(HELPER, 0o755)
    with open(UNIT, "w") as f:
        f.write(f"""[Unit]
Description=Pinstripe: capture the firmware boot logo (one boot only)
ConditionKernelCommandLine={MARK}
DefaultDependencies=no
After=local-fs.target
Before=display-manager.service systemd-user-sessions.service

[Service]
Type=oneshot
ExecStart=/usr/bin/python3 -I {HELPER} --capture
StandardOutput=journal

[Install]
WantedBy=sysinit.target
""")
    subprocess.run(["systemctl", "daemon-reload"], check=True)
    subprocess.run(["systemctl", "enable", "pinstripe-capture-logo.service"], check=True)
    args = kernel_args()
    grubby("--args", args)
    # remember exactly what we added so --capture can take it out again
    os.makedirs(STATE, exist_ok=True)
    with open(os.path.join(STATE, "capture-args"), "w") as f:
        f.write(args)
    print(f"armed: next boot runs with '{args}', captures the logo and reboots normally")


def screen_info():
    d = open("/sys/kernel/boot_params/data", "rb").read()
    w, h, depth = struct.unpack_from("<HHH", d, 0x12)
    base, = struct.unpack_from("<I", d, 0x18)
    stride, = struct.unpack_from("<H", d, 0x24)
    caps, = struct.unpack_from("<I", d, 0x36)
    ext, = struct.unpack_from("<I", d, 0x3a)
    if caps & 2:                                   # VIDEO_CAPABILITY_64BIT_BASE
        base |= ext << 32
    return w, h, depth, base, stride


def disarm():
    try:
        args = open(os.path.join(STATE, "capture-args")).read().strip()
    except OSError:
        args = kernel_args()
    grubby("--remove-args", args)
    subprocess.run(["systemctl", "disable", "pinstripe-capture-logo.service"])
    for f in (UNIT, os.path.join(STATE, "capture-args")):
        try:
            os.remove(f)
        except OSError:
            pass


def capture():
    try:
        w, h, depth, base, stride = screen_info()
        if depth != 32 or not base:
            raise RuntimeError(f"unsupported framebuffer ({w}x{h}, {depth} bpp, base {base:#x})")
        page = mmap.PAGESIZE
        start = base - base % page
        length = stride * h + (base - start)
        fd = os.open("/dev/mem", os.O_RDONLY | os.O_SYNC)
        try:
            mm = mmap.mmap(fd, length, mmap.MAP_SHARED, mmap.PROT_READ, offset=start)
            raw = bytes(mm[base - start:base - start + stride * h])
            mm.close()
        finally:
            os.close(fd)

        # bounding box of everything brighter than near-black (B, G, R, X bytes)
        x0, y0, x1, y1 = w, h, -1, -1
        for y in range(0, h, 2):
            row = raw[y * stride:y * stride + w * 4]
            lit = [x for x in range(0, w, 2) if max(row[x * 4:x * 4 + 3]) > 12]
            if lit:
                y0, y1 = min(y0, y), max(y1, y)
                x0, x1 = min(x0, lit[0]), max(x1, lit[-1])
        if x1 < 0:
            raise RuntimeError("framebuffer is black; nothing to capture")
        pad = 8
        x0, y0 = max(0, x0 - pad), max(0, y0 - pad)
        x1, y1 = min(w - 1, x1 + pad), min(h - 1, y1 + pad)

        os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
        from PySide6.QtGui import QGuiApplication, QImage
        app = QGuiApplication(sys.argv[:1])
        img = QImage(raw, w, h, stride, QImage.Format_RGB32).copy(x0, y0, x1 - x0 + 1, y1 - y0 + 1)
        os.makedirs(STATE, exist_ok=True)
        img.save(LOGO)
        with open(META, "w") as f:
            json.dump({"fb_w": w, "fb_h": h, "x": x0, "y": y0,
                       "w": x1 - x0 + 1, "h": y1 - y0 + 1}, f)
        print(f"captured {x1 - x0 + 1}x{y1 - y0 + 1} logo at {x0},{y0} of {w}x{h} -> {LOGO}")
    except Exception as e:
        print(f"capture failed: {e}", file=sys.stderr)
    finally:
        disarm()
        subprocess.run(["systemctl", "--no-block", "reboot"])


if __name__ == "__main__":
    if os.geteuid() != 0:
        sys.exit("run as root")
    {"--arm": arm, "--capture": capture, "--disarm": disarm}.get(
        (sys.argv[1:] or [""])[0], lambda: sys.exit(__doc__))()

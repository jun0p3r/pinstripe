#!/usr/bin/env python3
"""Regenerate the 4×4 pinstripe tile used by the card.

  python3 tools/make_assets.py [sddm/pinstripe]
"""
import os
import sys

from PySide6.QtGui import QColor, QGuiApplication, QImage

LIGHT, DARK = "#fcfcfc", "#e6e6e6"   # 2px light / 2px darker rows


def main():
    QGuiApplication(sys.argv)
    theme = sys.argv[1] if len(sys.argv) > 1 else "sddm/pinstripe"
    img = QImage(4, 4, QImage.Format_RGB32)
    for y in range(4):
        for x in range(4):
            img.setPixelColor(x, y, QColor(LIGHT if y < 2 else DARK))
    out = os.path.join(theme, "images", "stripes.png")
    img.save(out)
    print("wrote", out)


if __name__ == "__main__":
    main()

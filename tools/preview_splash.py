#!/usr/bin/env python3
"""Render a KSplash Splash.qml at a given stage to PNG (hidden window, GPU).
   python3 tools/preview_splash.py <Splash.qml> <out.png> [stage] [wait_ms]"""
import os, sys
os.environ.setdefault("QT_FORCE_STDERR_LOGGING", "1")
from PySide6.QtCore import QTimer, QUrl
from PySide6.QtGui import QGuiApplication
from PySide6.QtQuick import QQuickView

app = QGuiApplication(sys.argv)
src, out = sys.argv[1], sys.argv[2]
stage = int(sys.argv[3]) if len(sys.argv) > 3 else 2
wait = int(sys.argv[4]) if len(sys.argv) > 4 else 2000
v = QQuickView()
v.setResizeMode(QQuickView.SizeRootObjectToView)
v.resize(1920, 1080)
v.setSource(QUrl.fromLocalFile(os.path.abspath(src)))
for e in v.errors():
    print(e.toString(), file=sys.stderr)
if v.status() == QQuickView.Error:
    sys.exit(1)
v.rootObject().setProperty("stage", stage)
t = QTimer(v); t.timeout.connect(lambda: v.grabWindow()); t.start(50)
def done():
    t.stop(); v.grabWindow().save(out); print("saved", out); v.setSource(QUrl()); app.quit()
QTimer.singleShot(wait, done)
app.exec()

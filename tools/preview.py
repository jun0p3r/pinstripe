#!/usr/bin/env python3
"""Render an SDDM theme with mocked greeter objects and save a screenshot.

  python3 tools/preview.py lumen out.png [--size 1920x1080] [--wait 2500]
         [--set key=value ...] [--eval "js expression" ...] [--users 3]
         [--show]   # open an interactive window instead of saving a PNG

The real password in this mock is "test"; anything else triggers loginFailed.
PREVIEW_REALNAME / PREVIEW_HOST override the user and host name (for screenshots).
"""
import argparse
import configparser
import os
import pwd
import sys

from PySide6.QtCore import (QAbstractListModel, QByteArray, QModelIndex, QObject, Property,
                            Qt, QTimer, QUrl, Signal, Slot)
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlEngine, QQmlExpression
from PySide6.QtQuick import QQuickView


class ListModel(QAbstractListModel):
    def __init__(self, roles, rows, last_index=0):
        super().__init__()
        self._roles = roles
        self._rows = rows
        self._last = last_index

    def rowCount(self, parent=QModelIndex()):
        return len(self._rows)

    def roleNames(self):
        return {Qt.UserRole + 1 + i: QByteArray(r.encode()) for i, r in enumerate(self._roles)}

    def data(self, index, role):
        r = role - Qt.UserRole - 1
        if 0 <= r < len(self._roles) and 0 <= index.row() < len(self._rows):
            return self._rows[index.row()].get(self._roles[r])
        return None

    def _get_last(self):
        return self._last

    def _count(self):
        return len(self._rows)

    def _last_user(self):
        return self._rows[self._last].get("name", "") if self._rows else ""

    changed = Signal()
    lastIndex = Property(int, _get_last, notify=changed)
    count = Property(int, _count, notify=changed)
    lastUser = Property(str, _last_user, notify=changed)


class Layout(QObject):
    def __init__(self, short, long):
        super().__init__()
        self._s, self._l = short, long

    changed = Signal()
    shortName = Property(str, lambda self: self._s, notify=changed)
    longName = Property(str, lambda self: self._l, notify=changed)


class Keyboard(QObject):
    def __init__(self, caps=False):
        super().__init__()
        self._layouts = [Layout("us", "English (US)"), Layout("fr", "French")]
        self._current = 0
        self._caps = caps

    layoutsChanged = Signal()
    currentLayoutChanged = Signal()
    capsLockChanged = Signal()

    layouts = Property("QVariantList", lambda self: self._layouts, notify=layoutsChanged)

    def _set_current(self, v):
        self._current = v
        self.currentLayoutChanged.emit()

    currentLayout = Property(int, lambda self: self._current, _set_current, notify=currentLayoutChanged)

    def _set_caps(self, v):
        self._caps = v
        self.capsLockChanged.emit()

    capsLock = Property(bool, lambda self: self._caps, _set_caps, notify=capsLockChanged)
    numLock = Property(bool, lambda self: False, constant=True)


class Sddm(QObject):
    loginFailed = Signal()
    loginSucceeded = Signal()
    informationMessage = Signal(str)

    hostName = Property(str, lambda self: os.environ.get("PREVIEW_HOST", os.uname().nodename), constant=True)
    canPowerOff = Property(bool, lambda self: True, constant=True)
    canReboot = Property(bool, lambda self: True, constant=True)
    canSuspend = Property(bool, lambda self: True, constant=True)
    canHibernate = Property(bool, lambda self: True, constant=True)
    canHybridSleep = Property(bool, lambda self: False, constant=True)

    @Slot(str, str, int)
    def login(self, user, password, session):
        print(f"[mock] login user={user!r} session={session}", flush=True)
        ok = password == "test"
        QTimer.singleShot(700, self.loginSucceeded.emit if ok else self.loginFailed.emit)

    @Slot()
    def powerOff(self): print("[mock] powerOff", flush=True)

    @Slot()
    def reboot(self): print("[mock] reboot", flush=True)

    @Slot()
    def suspend(self): print("[mock] suspend", flush=True)

    @Slot()
    def hibernate(self): print("[mock] hibernate", flush=True)


class Config(QObject):
    def __init__(self, path, overrides):
        super().__init__()
        cp = configparser.ConfigParser(interpolation=None, strict=False)
        cp.optionxform = str
        cp.read(path)
        self._v = dict(cp["General"]) if cp.has_section("General") else {}
        for k, val in overrides.items():
            self._v[k] = val

    @Slot(str, result=str)
    def stringValue(self, key): return self._v.get(key, "")

    @Slot(str, result=bool)
    def boolValue(self, key): return self._v.get(key, "").lower() in ("true", "1", "yes", "on")

    @Slot(str, result=int)
    def intValue(self, key):
        try: return int(float(self._v.get(key, "0")))
        except ValueError: return 0

    @Slot(str, result=float)
    def realValue(self, key):
        try: return float(self._v.get(key, "0"))
        except ValueError: return 0.0


def session_names():
    names = []
    for d in ("/usr/share/wayland-sessions", "/usr/share/xsessions"):
        if not os.path.isdir(d):
            continue
        for f in sorted(os.listdir(d)):
            if f.endswith(".desktop"):
                cp = configparser.ConfigParser(interpolation=None, strict=False)
                try:
                    cp.read(os.path.join(d, f))
                    names.append(cp["Desktop Entry"]["Name"])
                except Exception:
                    pass
    return names or ["Plasma (Wayland)"]


def main():
    os.environ.setdefault("QT_FORCE_STDERR_LOGGING", "1")
    ap = argparse.ArgumentParser()
    ap.add_argument("theme")
    ap.add_argument("out", nargs="?", default="preview.png")
    ap.add_argument("--size", default="1920x1080")
    ap.add_argument("--wait", type=int, default=2500)
    ap.add_argument("--set", action="append", default=[])
    ap.add_argument("--eval", action="append", default=[])
    ap.add_argument("--eval-delay", type=int, default=1200)
    ap.add_argument("--users", type=int, default=1)
    ap.add_argument("--caps", action="store_true")
    ap.add_argument("--secondary", action="store_true")
    ap.add_argument("--show", action="store_true")
    a = ap.parse_args()

    app = QGuiApplication(sys.argv)
    theme = os.path.abspath(a.theme)
    overrides = dict(kv.split("=", 1) for kv in a.set)

    me = pwd.getpwuid(os.getuid())
    real = os.environ.get("PREVIEW_REALNAME", me.pw_gecos.split(",")[0])
    icon = f"/var/lib/AccountsService/icons/{me.pw_name}"
    if "PREVIEW_REALNAME" in os.environ:
        icon = ""      # sample user: initials instead of your picture
    users = [{"name": me.pw_name, "realName": real, "icon": icon if os.path.exists(icon) else "",
              "needsPassword": True, "homeDir": me.pw_dir}]
    for i, n in enumerate(["Alex Rivera", "Sam Chen", "Jordan Lee"][: max(0, a.users - 1)]):
        users.append({"name": n.split()[0].lower(), "realName": n, "icon": "", "needsPassword": True})

    user_model = ListModel(["name", "realName", "icon", "needsPassword", "homeDir"], users, 0)
    session_model = ListModel(["name", "file", "comment"], [{"name": n} for n in session_names()], 0)
    keyboard = Keyboard(caps=a.caps)
    sddm = Sddm()
    config = Config(os.path.join(theme, "theme.conf"), overrides)

    w, h = (int(x) for x in a.size.split("x"))
    view = QQuickView()
    ctx = view.rootContext()
    for name, obj in [("sddm", sddm), ("userModel", user_model), ("sessionModel", session_model),
                      ("keyboard", keyboard), ("config", config)]:
        ctx.setContextProperty(name, obj)
    ctx.setContextProperty("primaryScreen", not a.secondary)
    ctx.setContextProperty("screenModel", None)
    view.setResizeMode(QQuickView.SizeRootObjectToView)
    view.resize(w, h)
    view.setSource(QUrl.fromLocalFile(os.path.join(theme, "Main.qml")))
    if view.status() == QQuickView.Error:
        for e in view.errors():
            print(e.toString(), file=sys.stderr)
        return 1
    if a.show:
        view.show()
        view.requestActivate()
    else:
        # Never shown: grabWindow() renders the hidden window offscreen on the GPU.
        # (QT_QPA_PLATFORM=offscreen would fall back to the software renderer,
        # which silently skips every MultiEffect.) First grab warms up shaders.
        # Keep rendering every 100 ms so polish, layout and animations advance
        # while hidden; a single late grab can otherwise show a stale frame.
        ticker = QTimer(view)
        ticker.timeout.connect(lambda: view.grabWindow())
        ticker.start(100)

    def run_evals():
        # Evaluate inside Main.qml's own context so its ids (login, topBar…) resolve
        main_ctx = QQmlEngine.contextForObject(view.rootObject()) or ctx
        for js in a.eval:
            expr = QQmlExpression(main_ctx, view.rootObject(), js)
            val, err = expr.evaluate()
            if expr.hasError():
                print("eval error:", expr.error().toString(), file=sys.stderr)

    QTimer.singleShot(a.eval_delay, run_evals)

    if not a.show:
        def grab():
            img = view.grabWindow()
            img.save(os.path.abspath(a.out))
            print("saved", os.path.abspath(a.out), img.width(), "x", img.height(), flush=True)
            ticker.stop()
            # tear the scene down before the mock context objects go away
            view.setSource(QUrl())
            app.quit()
        QTimer.singleShot(a.wait, grab)

    return app.exec()


if __name__ == "__main__":
    sys.exit(main())

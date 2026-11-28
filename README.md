# Pinstripe

An early-2000s Aqua look for Fedora KDE, from power-on to desktop:

1. **Boot screen** (Plymouth) — your motherboard's own logo fades from the
   firmware's black to a classic light-grey boot screen, logo inverted to dark
   grey, with a 12-spoke grey spinner.
2. **Login screen** (SDDM) — a pinstriped card with a glassy Fedora emblem,
   a user list, glossy round buttons and a barber-pole "Logging In…" bar.
3. **Splash screen** (KSplash) — the card zooms out on login and a matching
   "Welcome" card with the barber pole carries on until the desktop appears.

![Login screen](docs/screenshots/full.png)

| User list | Password | Logging in |
|---|---|---|
| ![](docs/screenshots/list.png) | ![](docs/screenshots/password.png) | ![](docs/screenshots/logging-in.png) |

| Splash | Boot screen fade |
|---|---|
| ![](docs/screenshots/splash.png) | ![](docs/screenshots/boot-fade.png) |

## Requirements

- Fedora KDE (Plasma 6, Qt 6). The login screen is an **SDDM** theme; Fedora 43
  and later log in through Plasma Login Manager instead, which can't load SDDM
  themes (see *Login manager* below)
- `python3-pyside6` and `ImageMagick` (for the boot screen and the sync tool;
  the installer adds `plymouth-plugin-script` and PySide6 if missing)

## Install

```bash
./install.sh            # everything
./install.sh sddm       # login screen only       (sudo)
./install.sh splash     # splash + background sync (no sudo)
./install.sh plymouth   # boot screen              (sudo, rebuilds the initramfs)
./install.sh uninstall  # back to Fedora's defaults
./install.sh --switch-to-sddm        # everything, and swap Plasma Login Manager for SDDM
```

Then reboot.

## Login manager

On Fedora 43 and later the installer detects Plasma Login Manager, leaves it
alone and skips the login screen. `--switch-to-sddm` installs SDDM, disables
Plasma Login Manager and enables SDDM instead; `./install.sh uninstall`
switches back.

## Boot screen on HiDPI laptops and Macs

- **Size jump.** Plymouth guesses 1× on the early firmware framebuffer and
  recomputes 2× from the panel's real DPI once the GPU driver loads, so the
  boot screen doubled in size a couple of seconds in. The installer pins
  `DeviceScale=` in `/etc/plymouth/plymouthd.conf` to the scale Plymouth would
  settle on (uninstall removes it), and draws the logo at that scale.
- **Firmware drew in another mode.** The 2017 13" MacBook Pro's firmware
  runs at 2880×1800 while its panel is 2560×1600, so the splash also jumped
  when the GPU driver switched modes. When the two differ the installer sets
  `UseSimpledrm=0`: the firmware picture stays up until the GPU driver loads,
  and the splash starts in the native mode.
- **No firmware logo.** Macs don't hand their boot logo to the OS (no ACPI
  BGRT). Without one the theme fades in the distribution's white logo
  (`/usr/share/pixmaps/system-logo-white.png`). To continue the firmware's own
  logo, capture it once:

  ```bash
  ./install.sh capture-logo   # then reboot: one boot shows only the firmware logo,
                              # saves it to /var/lib/pinstripe and reboots by itself
  ./install.sh plymouth
  ```

  The capture boot holds back the GPU driver and Plymouth, reads the EFI
  framebuffer through `/dev/mem` (`iomem=relaxed`, that boot only) and removes
  its kernel arguments again before rebooting.
- **Hard cut.** `./install.sh plymouth --hard-white` skips the fade: after
  the firmware look it cuts straight to white with the logo in grey and the
  spinner already turning. `make_theme.py` also takes `--background` and
  `--cut` separately.
- **End of boot.** Fedora's `plymouth-quit.service` drops to the text console
  just before the login manager starts. The installer adds a drop-in so it
  quits with `--retain-splash`, keeping the last frame up until the login
  screen draws.
- **Your own artwork.** `./install.sh plymouth --logo some.svg` draws that
  shape (white, then the grey gradient) in the captured logo's place, or
  centred without a capture. No logo artwork ships with this repository.

## Changing the background

System Settings → **Login Screen (SDDM)** → hover Pinstripe → **Change
background**. The splash screen follows automatically: a small user service
(`pinstripe-splash-sync.path`) copies the login background into the splash
whenever that setting changes.

## Settings

Everything lives in [`sddm/pinstripe/theme.conf`](sddm/pinstripe/theme.conf),
each option commented: title/subtitle (defaults: "Fedora Linux" and the
computer's name), emblem, fonts, card position, which power buttons show,
the pulsing Log In button, shake on a wrong password, the barber pole, an
optional menu-bar clock, and more. Settings made in System Settings go to
`theme.conf.user` and win over `theme.conf`.

## Smoother transitions

- **Black gap after logging in.** Part of it is SDDM handing the display from
  its own compositor (tty1) to your session (tty2); that part is unavoidable.
  The long part is usually the monitor re-syncing because the login screen
  runs it at a different refresh rate. Fix: System Settings → Login Screen →
  **Apply Plasma Settings…**, which copies your display configuration to SDDM.
- **NVIDIA.** The boot fade runs on the firmware framebuffer before the
  NVIDIA driver loads, so it starts from exactly what the firmware showed.
  Expect one brief flicker a few seconds in when the driver takes over (and
  the second monitor turns on) — the same as with Fedora's own boot screen.

## Layout

```
sddm/pinstripe/      SDDM theme (Qt 6 QML)
splash/              KSplash theme; shares images, fonts and the barber pole
                     with the SDDM theme (assembled by install.sh)
plymouth/            boot-screen generator (builds the theme from the firmware
                     logo on the machine it's installed on)
sync/                pinstripe-splash-sync + its systemd user units
tools/               preview.py        render the SDDM theme with mocked SDDM
                     preview_splash.py render the splash at a given stage
                     make_assets.py    regenerate the pinstripe tile
```

### Previewing without logging out

```bash
python3 tools/preview.py sddm/pinstripe out.png                 # screenshot
python3 tools/preview.py sddm/pinstripe out.png --eval 'root.choose(0)' --eval 'root.busy = true'
python3 tools/preview.py sddm/pinstripe --show                  # interactive
sddm-greeter-qt6 --test-mode --theme "$PWD/sddm/pinstripe"      # the real greeter
```

`preview.py` renders on the GPU through a hidden Wayland window — Qt's
`offscreen` platform would fall back to the software renderer and silently
drop every `MultiEffect`. The mock password is `test`.

## Credits & licences

- Code, QML and artwork made for this project: MIT (see [LICENSE](LICENSE)).
- **EB Garamond** © Georg Duffner — SIL Open Font License 1.1.
- **DejaVu Sans** — Bitstream Vera / DejaVu licence.
- The glassy emblem is a rendition of the **Fedora** logo; the Fedora name
  and logo are trademarks of Red Hat, Inc.
- `sddm/pinstripe/backgrounds/water.jpg` is a personal wallpaper of unknown
  origin — **replace it before publishing this repository**.
- The boot screen uses whatever logo your firmware provides; none is included.

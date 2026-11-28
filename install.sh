#!/usr/bin/env bash
# Pinstripe installer
#
#   ./install.sh              install everything: login screen, splash, boot screen
#   ./install.sh sddm         login screen only        (asks for sudo)
#   ./install.sh splash       splash screen + background sync (no sudo)
#   ./install.sh plymouth     grey boot screen          (asks for sudo)
#   ./install.sh capture-logo Macs: copy the firmware's logo on the next boot
#                             (one extra reboot), then run ./install.sh plymouth
#   --logo FILE               boot screen draws FILE's shape (SVG or image) instead of
#                             the firmware/distribution logo, where the firmware logo was
#   --hard-white              boot screen cuts straight to white with the spinner
#                             instead of fading to grey
#   ./install.sh uninstall    back to Fedora's defaults (asks for sudo)
#
# Fedora 43+ KDE logs in through Plasma Login Manager, which can't load SDDM
# themes. The login screen is then skipped unless you add --switch-to-sddm,
# which installs SDDM and makes it the display manager (uninstall switches back).
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

SDDM_DIR=/usr/share/sddm/themes/pinstripe
SDDM_CONF=/etc/sddm.conf.d/kde_settings.conf
# Kept OUTSIDE sddm.conf.d: SDDM reads every file in that folder whatever its
# name, so a backup in there would override the setting.
SDDM_BACKUP=/etc/sddm-kde_settings.conf.bak-pinstripe
PLY_DIR=/usr/share/plymouth/themes/pinstripe-grey
PLY_CONF=/etc/plymouth/plymouthd.conf
PLY_SCALE_MARK="# pinstripe: pinned device scale"
PLY_DRM_MARK="# pinstripe: start on the GPU driver, not simpledrm"
CAPTURED_LOGO=/var/lib/pinstripe/firmware-logo.png
RETAIN_DROPIN=/etc/systemd/system/plymouth-quit.service.d/50-pinstripe-retain-splash.conf
DM_MARK=/etc/pinstripe-switched-from-plasmalogin
SPLASH_ID=org.pinstripe.splash
SPLASH_DIR="$HOME/.local/share/plasma/look-and-feel/$SPLASH_ID"
UNIT_DIR="$HOME/.config/systemd/user"

say() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mwarning:\033[0m %s\n' "$*" >&2; }

# ---------------------------------------------------------------- root parts
uses_plasmalogin() {
    [[ "$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null)" == */plasmalogin.service ]]
}

root_sddm() {
    if uses_plasmalogin; then
        if [[ "${PINSTRIPE_SWITCH_DM:-0}" != 1 ]]; then
            warn "this system logs in through Plasma Login Manager, which can't use SDDM themes;"
            warn "skipping the login screen. Rerun with --switch-to-sddm to install SDDM and use it."
            return 0
        fi
        # Fedora 43+ ships no X server: take SDDM's Wayland greeter (kwin), and
        # sddm-kcm for System Settings -> Login Screen (SDDM)
        dnf install -y sddm sddm-wayland-plasma sddm-kcm qt6-qtmultimedia
        systemctl disable plasmalogin.service
        systemctl enable sddm.service
        touch "$DM_MARK"
        say "Display manager switched from Plasma Login Manager to SDDM (takes effect on reboot)"
    fi
    local dest=$SDDM_DIR
    rm -rf "$dest.new"
    cp -r "$here/sddm/pinstripe" "$dest.new"
    # keep what System Settings saved, and the background picture it copied in
    if [[ -f "$dest/theme.conf.user" ]]; then
        cp "$dest/theme.conf.user" "$dest.new/"
        local bg
        bg=$(sed -n 's/^background=//p' "$dest/theme.conf.user" | tail -1)
        bg=${bg#file://}
        [[ -n "$bg" && "$bg" != /* ]] && bg="$dest/$bg"
        if [[ -n "$bg" && "$bg" == "$dest/"* && -f "$bg" ]]; then
            local rel=${bg#"$dest/"}
            mkdir -p "$dest.new/$(dirname "$rel")"
            cp -n "$bg" "$dest.new/$rel"
        fi
    fi
    rm -rf "$dest"
    mv "$dest.new" "$dest"
    chmod -R a+rX "$dest"
    command -v restorecon >/dev/null && restorecon -R "$dest" || true
    say "Login theme installed to $dest"

    mkdir -p /etc/sddm.conf.d
    touch "$SDDM_CONF"
    [[ -f "$SDDM_BACKUP" ]] || cp "$SDDM_CONF" "$SDDM_BACKUP"
    if grep -q '^\[Theme\]' "$SDDM_CONF"; then
        if sed -n '/^\[Theme\]/,/^\[/p' "$SDDM_CONF" | grep -q '^Current='; then
            sed -i '/^\[Theme\]/,/^\[/ s/^Current=.*/Current=pinstripe/' "$SDDM_CONF"
        else
            sed -i '/^\[Theme\]/a Current=pinstripe' "$SDDM_CONF"
        fi
    else
        printf '\n[Theme]\nCurrent=pinstripe\n' >> "$SDDM_CONF"
    fi
    say "Activated in $SDDM_CONF (original saved as $SDDM_BACKUP)"
    local others
    others=$(grep -lsE '^Current=' /etc/sddm.conf.d/* | grep -vx "$SDDM_CONF" || true)
    [[ -z "$others" ]] || warn "these files also set a theme and may override it: $others"
}

root_plymouth() {
    rpm -q plymouth-plugin-script >/dev/null || dnf install -y plymouth-plugin-script
    python3 -c 'import PySide6' 2>/dev/null || dnf install -y python3-pyside6

    local bgrt=/sys/firmware/acpi/bgrt logo=-
    if [[ -r $bgrt/image && "$(cat $bgrt/status 2>/dev/null)" == 1 ]]; then
        logo=$bgrt/image
    elif [[ -f $CAPTURED_LOGO ]]; then
        logo=$CAPTURED_LOGO
        say "Using the firmware logo captured in $CAPTURED_LOGO"
    else
        warn "no firmware boot logo (ACPI BGRT, e.g. on Macs); using the distribution logo instead."
        warn "To keep the firmware's own logo: ./install.sh capture-logo, reboot, then ./install.sh plymouth"
    fi

    # Pin Plymouth's device scale: on HiDPI panels it guesses 1x on the early
    # simpledrm framebuffer and switches to 2x when the GPU driver loads, which
    # makes the boot screen jump in size mid-animation.
    local scale
    scale=$(QT_QPA_PLATFORM=offscreen python3 "$here/plymouth/make_theme.py" --print-scale)
    mkdir -p "$(dirname "$PLY_CONF")"
    touch "$PLY_CONF"
    sed -i "/^$PLY_SCALE_MARK\$/,+1d" "$PLY_CONF"
    if ! grep -q '^DeviceScale=' "$PLY_CONF"; then
        grep -q '^\[Daemon\]' "$PLY_CONF" || printf '[Daemon]\n' >> "$PLY_CONF"
        sed -i "/^\[Daemon\]/a $PLY_SCALE_MARK\nDeviceScale=$scale" "$PLY_CONF"
        say "Plymouth device scale pinned to $scale in $PLY_CONF"
    else
        scale=$(sed -n 's/^DeviceScale=//p' "$PLY_CONF" | tail -1)
        say "Plymouth device scale already set to $scale in $PLY_CONF"
    fi

    # If the firmware drew in another mode than the panel's native one, the
    # splash would visibly change size when the GPU driver takes over from
    # simpledrm. Wait for the GPU driver instead; the firmware picture stays
    # on screen until then.
    sed -i "/^$PLY_DRM_MARK\$/,+1d" "$PLY_CONF"
    if [[ "$(python3 "$here/plymouth/make_theme.py" --fb-differs)" == 1 ]] && ! grep -q '^UseSimpledrm=' "$PLY_CONF"; then
        sed -i "/^\[Daemon\]/a $PLY_DRM_MARK\nUseSimpledrm=0" "$PLY_CONF"
        say "Firmware and panel modes differ; Plymouth will start on the GPU driver (UseSimpledrm=0)"
    fi

    local tmp
    tmp=$(mktemp -d)
    local extra=()
    [[ -n "${PINSTRIPE_LOGO:-}" ]] && extra+=(--logo "$PINSTRIPE_LOGO")
    [[ "${PINSTRIPE_HARD_WHITE:-0}" == 1 ]] && extra+=(--background white --cut)
    QT_QPA_PLATFORM=offscreen python3 "$here/plymouth/make_theme.py" "$logo" "$tmp/pinstripe-grey" --scale "$scale" "${extra[@]}"
    rm -rf "$PLY_DIR"
    cp -r "$tmp/pinstripe-grey" "$PLY_DIR"
    rm -rf "$tmp"
    chmod -R a+rX "$PLY_DIR"
    command -v restorecon >/dev/null && restorecon -R "$PLY_DIR" || true
    # plymouth-quit.service runs a plain "plymouth quit" just before the login
    # manager starts, which drops to the text console for a moment (a flash of
    # black or console garbage). Keep the last frame up until the login
    # manager's compositor takes the display over.
    mkdir -p "$(dirname "$RETAIN_DROPIN")"
    printf '[Service]\nExecStart=\nExecStart=-/usr/bin/plymouth quit --retain-splash\n' > "$RETAIN_DROPIN"
    systemctl daemon-reload
    say "Boot screen stays up until the login screen draws ($RETAIN_DROPIN)"

    say "Rebuilding the initramfs with the boot screen (about a minute)…"
    plymouth-set-default-theme -R pinstripe-grey
    say "Boot screen: $(plymouth-set-default-theme)"
}

root_capture-logo() {
    python3 -I "$here/plymouth/capture_logo.py" --arm
    say "Reboot now. The next boot shows only the firmware logo, saves it and reboots by itself;"
    say "then run ./install.sh plymouth"
}

root_uninstall() {
    local prev=breeze
    for b in "$SDDM_BACKUP" /etc/sddm-kde_settings.conf.bak-lumen; do
        if [[ -f $b ]]; then
            prev=$(sed -n '/^\[Theme\]/,/^\[/ s/^Current=//p' "$b" | tail -1)
            break
        fi
    done
    [[ -z "$prev" || "$prev" == pinstripe ]] && prev=breeze
    if [[ -f $SDDM_CONF ]]; then
        sed -i "/^\[Theme\]/,/^\[/ s/^Current=pinstripe$/Current=$prev/" "$SDDM_CONF"
        say "Login theme set back to $prev"
    fi
    rm -rf "$SDDM_DIR"
    if [[ -f $DM_MARK ]]; then
        systemctl disable sddm.service
        systemctl enable plasmalogin.service
        rm -f "$DM_MARK"
        say "Display manager switched back to Plasma Login Manager (takes effect on reboot)"
    fi
    rm -f "$RETAIN_DROPIN" && systemctl daemon-reload
    [[ -f $PLY_CONF ]] && sed -i -e "/^$PLY_SCALE_MARK\$/,+1d" -e "/^$PLY_DRM_MARK\$/,+1d" "$PLY_CONF"
    python3 "$here/plymouth/capture_logo.py" --disarm 2>/dev/null || true
    if [[ "$(plymouth-set-default-theme 2>/dev/null)" == pinstripe-grey ]]; then
        say "Restoring Fedora's boot screen (rebuilds the initramfs)…"
        plymouth-set-default-theme -R bgrt
    fi
    rm -rf "$PLY_DIR"
}

if [[ "${1:-}" == --as-root ]]; then
    [[ $EUID -eq 0 ]] || { echo "--as-root must run as root" >&2; exit 1; }
    "root_$2"
    exit 0
fi

as_root() { sudo PINSTRIPE_SWITCH_DM="${PINSTRIPE_SWITCH_DM:-0}" PINSTRIPE_LOGO="${PINSTRIPE_LOGO:-}" PINSTRIPE_HARD_WHITE="${PINSTRIPE_HARD_WHITE:-0}" bash "$here/install.sh" --as-root "$1"; }

# ---------------------------------------------------------------- user parts
user_splash() {
    rm -rf "$SPLASH_DIR"
    mkdir -p "$SPLASH_DIR/contents/splash/images" "$SPLASH_DIR/contents/splash/fonts"
    cp "$here/splash/metadata.json" "$SPLASH_DIR/"
    cp "$here/splash/Splash.qml" "$here/sddm/pinstripe/components/BarberPole.qml" "$SPLASH_DIR/contents/splash/"
    cp "$here/sddm/pinstripe/backgrounds/water.jpg" \
       "$here/sddm/pinstripe/images/emblem.png" \
       "$here/sddm/pinstripe/images/stripes.png" "$SPLASH_DIR/contents/splash/images/"
    cp "$here/sddm/pinstripe/fonts/"* "$SPLASH_DIR/contents/splash/fonts/"
    kwriteconfig6 --file ksplashrc --group KSplash --key Engine KSplashQML
    kwriteconfig6 --file ksplashrc --group KSplash --key Theme "$SPLASH_ID"
    say "Splash installed to $SPLASH_DIR and selected"

    install -Dm755 "$here/sync/pinstripe-splash-sync" "$HOME/.local/bin/pinstripe-splash-sync"
    mkdir -p "$UNIT_DIR"
    cp "$here/sync/pinstripe-splash-sync.service" "$here/sync/pinstripe-splash-sync.path" "$UNIT_DIR/"
    systemctl --user daemon-reload
    systemctl --user enable --now pinstripe-splash-sync.path >/dev/null
    systemctl --user enable pinstripe-splash-sync.service >/dev/null
    if [[ -d $SDDM_DIR ]]; then
        "$HOME/.local/bin/pinstripe-splash-sync" --force || true
    fi
    say "Splash background follows the login screen's (System Settings → Login Screen → Change background)"
}

user_uninstall() {
    systemctl --user disable --now pinstripe-splash-sync.path pinstripe-splash-sync.service >/dev/null 2>&1 || true
    rm -f "$UNIT_DIR/pinstripe-splash-sync."{path,service} "$HOME/.local/bin/pinstripe-splash-sync" \
          "$HOME/.cache/pinstripe-splash.stamp"
    systemctl --user daemon-reload
    if [[ "$(kreadconfig6 --file ksplashrc --group KSplash --key Theme)" == "$SPLASH_ID" ]]; then
        kwriteconfig6 --file ksplashrc --group KSplash --key Theme org.kde.breeze.desktop
    fi
    rm -rf "$SPLASH_DIR"
    say "Splash removed; Plasma's Breeze splash selected"
}

args=()
while (($#)); do
    case $1 in
        --switch-to-sddm) PINSTRIPE_SWITCH_DM=1 ;;
        --hard-white) PINSTRIPE_HARD_WHITE=1 ;;
        --logo) PINSTRIPE_LOGO=$(realpath -e "$2"); shift ;;
        *) args+=("$1") ;;
    esac
    shift
done
set -- "${args[@]}"

case "${1:-all}" in
    sddm)      as_root sddm ;;
    splash)    user_splash ;;
    plymouth)  as_root plymouth ;;
    capture-logo) as_root capture-logo ;;
    all)       as_root sddm; user_splash; as_root plymouth ;;
    uninstall) user_uninstall; as_root uninstall ;;
    *) sed -n '2,8p' "$0"; exit 2 ;;
esac
say "Done. Reboot to see it."

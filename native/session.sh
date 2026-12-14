#!/usr/bin/env bash
set -euo pipefail
umask 077
cd "$HOME"
export USER=desktop SHELL=/bin/bash XDG_RUNTIME_DIR=/run/desktop
export OMARCHY_PATH=/opt/native/omarchy
export PATH=/opt/native/bin:$OMARCHY_PATH/bin:/usr/bin
export XDG_SESSION_TYPE=wayland XDG_CURRENT_DESKTOP=Hyprland QT_QPA_PLATFORM=wayland
export LIBGL_ALWAYS_SOFTWARE=1 GALLIUM_DRIVER=llvmpipe LP_NUM_THREADS=3
export HYPRLAND_NO_SD_VARS=1 GDK_SCALE=1
state=.local/state/omarchy
mkdir -p "$state"/{current,indicators} .config
if [[ ! -e .XCompose && ! -L .XCompose ]]; then
    printf 'include "%s/default/xcompose"\n' "$OMARCHY_PATH" > .XCompose
fi
if [[ ! -f .config/hypr/hyprland.lua ]]; then
    cp -r "$OMARCHY_PATH"/config/{hypr,omarchy,foot} .config/
    # We supervise the shell and RDP here. Skip machine provisioning on login.
    sed -i '/^require("default.hypr.omarchy")/i package.loaded["default.hypr.autostart"] = true' .config/hypr/hyprland.lua
    cat >>.config/hypr/monitors.lua <<'LUA'
hl.env("GDK_SCALE", "1")
LUA
    cat >>.config/hypr/input.lua <<'LUA'
-- Allow time for key-up events on a busy, software-rendered remote desktop.
hl.config({ input = { repeat_delay = 500, repeat_rate = 25 } })
LUA
    cat >>.config/hypr/bindings.lua <<'LUA'
o.rebind("SUPER + RETURN", "Terminal", "foot")
o.rebind("ALT + RETURN", "Terminal", "foot")
o.rebind("ALT + SPACE", "Omarchy menu", { menu = "root" })
o.rebind("ALT + K", "Keybindings", "omarchy-menu-keybindings")
o.rebind("ALT + BackSpace", "Close window", hl.dsp.window.close())
o.rebind("SUPER + BackSpace", "Close window", hl.dsp.window.close())
o.rebind("ALT + F", "Full screen", hl.dsp.window.fullscreen({ mode = "fullscreen" }))
for i = 1, 4 do
  o.rebind("ALT + " .. i, "Workspace " .. i, hl.dsp.focus({ workspace = tostring(i) }))
end
LUA
    touch "$state/indicators/stay-awake"
fi
if [[ ! -d $state/current/theme ]]; then
    cp -rT "$OMARCHY_PATH/themes/tokyo-night" "$state/current/next-theme"
    omarchy-theme-set-templates
    mv "$state/current/"{next-theme,theme}
    echo tokyo-night > "$state/current/theme.name"
    ln -sfn /opt/native/background.webp "$state/current/background"
fi
if [[ ! -s $state/cert.pem || ! -s $state/key.pem ]]; then
    openssl req -newkey rsa:3072 -nodes -x509 -days 365 -subj /CN=omarchy \
        -keyout "$state/key.pem" -out "$state/cert.pem" -quiet
fi
openssl x509 -in "$state/cert.pem" -noout -fingerprint -sha256

Hyprland &
compositor=$!
trap 'kill "$compositor" ${shell_pid:-} ${rdp_pid:-} 2>/dev/null || true' EXIT
trap 'exit 0' TERM INT
for ((attempt=0; attempt<200; attempt++)); do
    kill -0 "$compositor"
    if instance=$(hyprctl -j instances 2>/dev/null | jq -er --argjson pid "$compositor" '.[] | select(.pid == $pid) | .instance' 2>/dev/null); then
        export HYPRLAND_INSTANCE_SIGNATURE="$instance"
        if hyprctl -j monitors | jq -e 'length == 1 and .[0].name == "DESKTOP"' >/dev/null 2>&1; then
            ready=1; break
        fi
    fi
    sleep .1
done
: "${ready:?Missing DESKTOP output}"
# Adopt a single managed output before starting the shell. Both --output
# and --resolution disable dynamic Wayland mode changes in hypr-rdp 0.1.10.
wait_for_output() {
    local end=$((SECONDS + 30))
    while (( SECONDS < end )); do
        kill -0 "$compositor"
        if hyprctl -j monitors | jq -e "$1" >/dev/null 2>&1; then return 0; fi
        sleep .2
    done
    echo "Timed out waiting for $2" >&2
    return 1
}
# A busy compositor can apply the command after hyprctl stops waiting for
# the response. Check the resulting state without repeating the mutation.
hyprctl output create headless hypr-rdp-1 || echo 'Checking delayed output creation' >&2
wait_for_output 'any(.[]; .name == "hypr-rdp-1")' 'RDP output creation'
hyprctl output remove DESKTOP || echo 'Checking delayed output removal' >&2
wait_for_output 'length == 1 and .[0].name == "hypr-rdp-1"' 'one RDP output'
touch "$XDG_RUNTIME_DIR/hypr/$instance/omarchy-software-rendering"
hyprctl reload
WAYLAND_DISPLAY=$(hyprctl -j instances | jq -er --arg id "$instance" '.[] | select(.instance == $id) | .wl_socket')
export WAYLAND_DISPLAY
dbus-update-activation-environment WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE
QS_DISABLE_FILE_WATCHER=1 QS_NO_RELOAD_POPUP=1 QS_DISABLE_CRASH_HANDLER=1 \
    OMARCHY_STARTUP_BACKGROUND="$(readlink -f "$state/current/background")" \
    quickshell -n -p "$OMARCHY_PATH/shell" &
shell_pid=$!
# The display belongs to the compositor and outlives every client connection.
hypr-rdp --bind "${RDP_BIND:-127.0.0.1:3389}" --username omarchy \
    --password-file /run/secrets/rdp-password --cert "$state/cert.pem" --key "$state/key.pem" \
    --capture-mode wlr --egfx-codec avc420 --h264-backend software \
    --fps 30 --audio-mode off --file-transfer-mode off &
rdp_pid=$!
wait -n "$compositor" "$shell_pid" "$rdp_pid"

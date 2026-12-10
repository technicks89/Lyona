#!/usr/bin/env bash
set -euo pipefail

# dwm-terminal (#552): the terminal the user chose, else the best one this
# machine's OpenGL can run (Ghostty with 4.3, kitty with 3.3, xfce4-terminal
# otherwise), the probe cached per GPU and driver; each terminal's own way of
# running a command; and tmux with DWM_TMUX=1 (DWM_HERDR=1 for one release).

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
HELPER="$repo/scripts/dwm-terminal"
BASH_BIN="${BASH:-/usr/bin/bash}"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

bin=$work/bin
mkdir -p "$bin" "$work/home/.config/lyona"
export HOME="$work/home"
export XDG_CONFIG_HOME="$HOME/.config"
export XDG_CACHE_HOME="$HOME/.cache"
cache=$XDG_CACHE_HOME/lyona/terminal-gl

# Only these commands: the stubs below, and what dwm-terminal needs besides.
for command_name in basename cat cksum cut mkdir mv readlink rm sed sort stat timeout uname; do
	ln -s "$(command -v "$command_name")" "$bin/$command_name"
done

# A fake GPU: one DRM card whose driver can change, and a GL library whose
# date can.
drm=$work/drm
mkdir -p "$drm/card0/device" "$work/drivers/amdgpu" "$work/drivers/radeon" "$work/lib"
printf '0x1002\n' >"$drm/card0/device/vendor"
printf '0x73bf\n' >"$drm/card0/device/device"
ln -s "$work/drivers/amdgpu" "$drm/card0/device/driver"
: >"$work/lib/libGLX_mesa.so.0"
export DWM_TERMINAL_DRM_ROOT=$drm DWM_TERMINAL_GL_LIBS=$work/lib/libGLX_mesa.so.0
export DISPLAY=:99

# glxinfo -B as Mesa prints it: GL_RENDERER and GL_CORE for the version.
write_glxinfo() { # RENDERER CORE-VERSION [COMPAT-VERSION]
	cat >"$bin/glxinfo" <<SCRIPT
#!/bin/sh
printf 'probe\n' >>"$work/glxinfo.calls"
[ "\$1" = -B ] || exit 2
printf '%s\n' 'name of display: :99' 'Extended renderer info (GLX_MESA_query_renderer):' \
	'    Vendor: AMD (0x1002)' \
	'OpenGL vendor string: AMD' \
	'OpenGL renderer string: $1' \
	${2:+"'OpenGL core profile version string: $2 (Core Profile) Mesa 26.0.1'"} \
	'OpenGL version string: ${3:-3.1} Mesa 26.0.1'
SCRIPT
	chmod +x "$bin/glxinfo"
}

for name in ghostty kitty xfce4-terminal xterm; do
	cat >"$bin/$name" <<'SCRIPT'
#!/bin/sh
printf '%s\n' "${0##*/}" "$@" >"$DWM_TERMINAL_TEST_OUT"
SCRIPT
	chmod +x "$bin/$name"
done

out=$work/out
run() { # ARGUMENTS...
	: >"$out"
	DWM_TERMINAL_TEST_OUT=$out PATH=$bin "$BASH_BIN" "$HELPER" "$@"
}
expect() { # LINES... : what the terminal was started with, one word a line
	local expected
	expected=$(printf '%s\n' "$@")
	[[ $(cat "$out") == "$expected" ]] || {
		printf 'expected:\n%s\ngot:\n%s\n' "$expected" "$(cat "$out")" >&2
		exit 1
	}
}
fresh() { rm -f "$cache" "$work/glxinfo.calls"; }
probes() { [[ -f $work/glxinfo.calls ]] && wc -l <"$work/glxinfo.calls" || printf '0\n'; }

# The shipped hotkeys.toml names dwm-terminal itself: the automatic choice.
printf '%s\n' '[vars]' 'terminal = "dwm-terminal"' >"$XDG_CONFIG_HOME/lyona/hotkeys.toml"

# OpenGL 4.6: Ghostty, -e kept.
write_glxinfo 'AMD Radeon RX 6800 (radeonsi, navi21, LLVM 21.1.0)' 4.6
fresh
run -e sh -c 'printf direct'
expect ghostty -e sh -c 'printf direct'
[[ $(probes) == 1 ]]
IFS=$'\t' read -r _ cached <"$cache"
[[ $cached == 406 ]]

# Cached: no second probe while the GPU and driver stay the same, and the
# cached value is used even when glxinfo would now say otherwise.
write_glxinfo 'AMD Radeon RX 6800 (radeonsi, navi21, LLVM 21.1.0)' 3.3
rm -f "$work/glxinfo.calls"
run
expect ghostty
[[ $(probes) == 0 ]]

# A driver change clears it: OpenGL 3.3 is kitty, which takes the command
# itself (no -e).
rm -f "$drm/card0/device/driver"
ln -s "$work/drivers/radeon" "$drm/card0/device/driver"
run -e htop
expect kitty htop
[[ $(probes) == 1 ]]
# So does a GL library update.
write_glxinfo 'AMD Radeon RX 6800 (radeonsi, navi21, LLVM 21.1.0)' 4.6
touch -d '2001-01-01' "$work/lib/libGLX_mesa.so.0"
run
expect ghostty
[[ $(probes) == 2 ]]

# OpenGL 2.1 (no core profile): xfce4-terminal, whose -x takes the command.
write_glxinfo 'Mesa DRI Intel(R) 945GM' '' 2.1
fresh
run -e sh -c 'printf direct'
expect xfce4-terminal -x sh -c 'printf direct'

# A software renderer counts as no OpenGL, whatever version it reports.
write_glxinfo 'llvmpipe (LLVM 21.1.0, 256 bits)' 4.5
fresh
run
expect xfce4-terminal
IFS=$'\t' read -r _ cached <"$cache"
[[ $cached == 0 ]]

# DWM_TERMINAL_GL forces a tier without probing; a bad value is said and
# ignored.
fresh
: >"$out"
DWM_TERMINAL_GL=3.3 run
expect kitty
[[ $(probes) == 0 ]]
DWM_TERMINAL_GL=high run 2>"$work/gl-err"
expect xfce4-terminal
grep -Fq 'DWM_TERMINAL_GL must be MAJOR.MINOR' "$work/gl-err"

# Down from the machine's tier when its terminal is missing; above it only as
# a last resort.
write_glxinfo 'AMD Radeon RX 6800 (radeonsi, navi21, LLVM 21.1.0)' 4.6
fresh
mv "$bin/ghostty" "$work/ghostty"
run
expect kitty
mv "$work/ghostty" "$bin/ghostty"
mv "$bin/kitty" "$work/kitty"
mv "$bin/xfce4-terminal" "$work/xfce4-terminal"
mv "$bin/xterm" "$work/xterm"
DWM_TERMINAL_GL=2.1 run
expect ghostty
mv "$work/kitty" "$work/xfce4-terminal" "$work/xterm" "$bin/"

# The display and the renderer choice are part of the key: another display,
# or PRIME offload, probes again.
write_glxinfo 'AMD Radeon RX 6800 (radeonsi, navi21, LLVM 21.1.0)' 4.6
fresh
run
[[ $(probes) == 1 ]]
run
[[ $(probes) == 1 ]]
DISPLAY=:98 run
[[ $(probes) == 2 ]]
DRI_PRIME=1 run
[[ $(probes) == 3 ]]

# Strict mode (DWM_TERMINAL_TRUSTED=1, Settings' password change): only a
# terminal whose program and folders are owned by root (here this user) and
# writable by no one else; Super+X itself is unchanged.
write_glxinfo 'AMD Radeon RX 6800 (radeonsi, navi21, LLVM 21.1.0)' 4.6
fresh
strict() { DWM_TERMINAL_TRUSTED=1 DWM_TERMINAL_TRUST_UID=$(id -u) run; }
strict
expect ghostty
chmod g+w "$bin/ghostty"
strict
expect kitty
run
expect ghostty
chmod g-w "$bin/ghostty"
# A link on PATH to a program in a folder anyone can write to.
mkdir -p "$work/unsafe"
chmod 0777 "$work/unsafe"
mv "$bin/ghostty" "$work/unsafe/ghostty"
ln -s "$work/unsafe/ghostty" "$bin/ghostty"
strict
expect kitty
rm "$bin/ghostty"
mv "$work/unsafe/ghostty" "$bin/ghostty"
# Owned by someone other than root: nothing qualifies.
status=0
DWM_TERMINAL_TRUSTED=1 run 2>"$work/err" || status=$?
[[ $status == 127 ]] || {
	printf 'strict mode used a terminal root does not own (status %s)\n' "$status" >&2
	exit 1
}

# Alacritty, the terminal before 2026.12, is the last resort: an updated
# system without the new terminals still opens one; any of them comes first.
cat >"$bin/alacritty" <<'SCRIPT'
#!/bin/sh
printf '%s\n' "${0##*/}" "$@" >"$DWM_TERMINAL_TEST_OUT"
SCRIPT
chmod +x "$bin/alacritty"
run
expect ghostty
mkdir -p "$work/aside"
mv "$bin/ghostty" "$bin/kitty" "$bin/xfce4-terminal" "$bin/xterm" "$work/aside/"
run -e top
expect alacritty -e top
mv "$work/aside/"* "$bin/"
rm "$bin/alacritty"

# No display, or no glxinfo: Ghostty first, and nothing cached.
fresh
DISPLAY='' run
expect ghostty
[[ ! -e $cache && $(probes) == 0 ]]
mv "$bin/glxinfo" "$work/glxinfo"
run
expect ghostty
[[ ! -e $cache ]]
mv "$work/glxinfo" "$bin/glxinfo"

# A failing probe is not cached either.
printf '#!/bin/sh\nexit 1\n' >"$bin/glxinfo"
fresh
run
expect ghostty
[[ ! -e $cache ]]

# A terminal the user chose wins, and never waits on glxinfo.
write_glxinfo 'AMD Radeon RX 6800 (radeonsi, navi21, LLVM 21.1.0)' 4.6
fresh
printf '%s\n' '[vars]' 'terminal = "kitty"' >"$XDG_CONFIG_HOME/lyona/hotkeys.toml"
run --class dwm-test
expect kitty --class dwm-test
[[ $(probes) == 0 ]]
run --print-command >"$work/command"
[[ $(cat "$work/command") == kitty ]]
cat >>"$XDG_CONFIG_HOME/lyona/hotkeys.toml" <<'EOF'
[malformed-section
terminal = "xterm"
EOF
run --print-command >"$work/command"
[[ $(cat "$work/command") == kitty ]]
printf '%s\n' '[vars]' 'terminal = not-quoted' >"$XDG_CONFIG_HOME/lyona/hotkeys.toml"
run
expect ghostty
# One that is not installed is passed over.
printf '%s\n' '[vars]' 'terminal = "alacritty"' >"$XDG_CONFIG_HOME/lyona/hotkeys.toml"
run
expect ghostty
DWM_TERMINAL=xterm run -e top
expect xterm -e top
printf '%s\n' '[vars]' 'terminal = "dwm-terminal"' >"$XDG_CONFIG_HOME/lyona/hotkeys.toml"

# tmux: only when asked for, only without a command; Lyona's configuration
# unless the user has their own.
printf '#!/bin/sh\nexit 0\n' >"$bin/tmux"
chmod +x "$bin/tmux"
run
expect ghostty
DWM_TMUX=1 run
expect ghostty -e "$bin/tmux" -f "$repo/scripts/../config/tmux/tmux.conf" new-session
DWM_TMUX=1 run -e htop
expect ghostty -e htop
DWM_TMUX=1 DWM_TERMINAL_GL=3.3 run
expect kitty "$bin/tmux" -f "$repo/scripts/../config/tmux/tmux.conf" new-session
DWM_TMUX=1 DWM_TERMINAL_GL=2.1 run
expect xfce4-terminal -x "$bin/tmux" -f "$repo/scripts/../config/tmux/tmux.conf" new-session
mkdir -p "$XDG_CONFIG_HOME/tmux"
: >"$XDG_CONFIG_HOME/tmux/tmux.conf"
DWM_TMUX=1 run
expect ghostty -e "$bin/tmux" new-session
rm -r "$XDG_CONFIG_HOME/tmux"
: >"$HOME/.tmux.conf"
DWM_TMUX=1 run
expect ghostty -e "$bin/tmux" new-session
rm "$HOME/.tmux.conf"
# DWM_HERDR=1 still opens it, with a warning, for one release; DWM_TMUX=0
# wins over it.
DWM_HERDR=1 run 2>"$work/herdr-err"
expect ghostty -e "$bin/tmux" -f "$repo/scripts/../config/tmux/tmux.conf" new-session
grep -Fq 'DWM_HERDR is replaced by DWM_TMUX=1' "$work/herdr-err"
DWM_TMUX=0 DWM_HERDR=1 run 2>"$work/herdr-err"
expect ghostty
[[ ! -s $work/herdr-err ]] || {
	cat "$work/herdr-err" >&2
	exit 1
}
# Without tmux installed, the plain terminal.
rm "$bin/tmux"
DWM_TMUX=1 run
expect ghostty

# The installed layout finds the shared copy, PREFIX/share/lyona/xdg.
prefix=$work/prefix
stage_helpers prefix "$prefix" dwm-terminal
mkdir -p "$prefix/share/lyona/xdg/tmux"
cp "$repo/config/tmux/tmux.conf" "$prefix/share/lyona/xdg/tmux/"
printf '#!/bin/sh\nexit 0\n' >"$bin/tmux"
chmod +x "$bin/tmux"
: >"$out"
DWM_TMUX=1 DWM_TERMINAL_TEST_OUT=$out PATH=$bin "$BASH_BIN" "$prefix/bin/dwm-terminal"
expect ghostty -e "$bin/tmux" -f "$prefix/lib/lyona/../../share/lyona/xdg/tmux/tmux.conf" new-session

# No terminal at all.
rm -f "$bin/ghostty" "$bin/kitty" "$bin/xfce4-terminal" "$bin/xterm"
status=0
run 2>"$work/err" || status=$?
[[ $status == 127 ]]
grep -Fq "no supported terminal emulator found" "$work/err"
grep -Fq "sudo pacman -S xfce4-terminal" "$work/err"

# The shipped configuration leaves the choice to dwm-terminal.
grep -Eq '^[[:space:]]*terminal[[:space:]]*=[[:space:]]*"dwm-terminal"' \
	"$repo/config/hotkeys.toml"
grep -Fq 'key="x",       desc="Terminal"' "$repo/config/hotkeys.toml"

printf 'dwm-terminal tests: PASS\n'

# shellcheck shell=bash
# The terminals lyona knows, in one place (#583): which ones, in what order,
# and how each is told to run a command, name its window and set its title.
# dwm-terminal, lyona-update-terminal, dwm-utils.sh, check-deps.sh,
# dwm-diagnostics, dwm-default-apps and install.sh read it; a script that
# lists terminals of its own fails test-lyona-terminals.sh.
#
# Sourced, never run. Defines only variables and functions.

# Every terminal, best first: the GPU ones (by the OpenGL they need, highest
# first), the CPU one, then the ones a user may have installed instead.
# Alacritty, the terminal before 2026.12 (#552), comes last, so a system
# updated without the new terminals (lyona-update installs no packages) still
# opens one.
LYONA_TERMINALS=(ghostty kitty xfce4-terminal st xterm warp-terminal alacritty)
# The ones lyona installs, and so recommends (read by the scripts that source
# this file).
# shellcheck disable=SC2034
LYONA_TERMINALS_INSTALLED=(ghostty kitty xfce4-terminal)

# gpu (needs desktop OpenGL), cpu (runs anywhere) or other.
lyona_terminal_tier() {
	case ${1##*/} in
	ghostty | kitty) printf '%s\n' gpu ;;
	xfce4-terminal) printf '%s\n' cpu ;;
	*) printf '%s\n' other ;;
	esac
}

# The desktop OpenGL a GPU terminal needs, as MAJOR*100+MINOR: Ghostty about
# 4.3, kitty 3.3. Nothing for the others.
lyona_terminal_min_gl() {
	case ${1##*/} in
	ghostty) printf '%s\n' 403 ;;
	kitty) printf '%s\n' 303 ;;
	esac
}

# The option after which the terminal runs the rest of the command line, or
# nothing when it takes the command itself (kitty). xfce4-terminal's -e takes a
# single string, so it gets -x.
lyona_terminal_exec_option() {
	case ${1##*/} in
	kitty) ;;
	xfce4-terminal) printf '%s\n' -x ;;
	*) printf '%s\n' -e ;;
	esac
}

# Whether the terminal can name its window's class, which dwm's window rules
# (a floating one, for instance) match.
lyona_terminal_sets_class() {
	case ${1##*/} in
	ghostty | kitty | xfce4-terminal | st | xterm | alacritty) return 0 ;;
	*) return 1 ;;
	esac
}

# lyona_terminal_argv TERMINAL CLASS TITLE COMMAND...: the command line, NUL
# separated, that opens TERMINAL with window class CLASS and title TITLE,
# running COMMAND. One that cannot name its class runs without (it tiles).
lyona_terminal_argv() {
	# Names of their own: the caller may have a readonly title or class.
	local lt_terminal=$1 lt_class=$2 lt_title=$3
	shift 3
	case ${lt_terminal##*/} in
	# Ghostty's class must be an application ID, with dots; dwm matches rule
	# classes as substrings, so a rule for CLASS still applies.
	ghostty) printf '%s\0' "$lt_terminal" "--class=org.lyona.$lt_class" "--x11-instance-name=$lt_class" "--title=$lt_title" -e "$@" ;;
	kitty) printf '%s\0' "$lt_terminal" --class "$lt_class" --title "$lt_title" "$@" ;;
	# Its own process, or --class is ignored when another window is open.
	xfce4-terminal) printf '%s\0' "$lt_terminal" --disable-server "--class=$lt_class" "--title=$lt_title" -x "$@" ;;
	st) printf '%s\0' "$lt_terminal" -c "$lt_class" -t "$lt_title" -e "$@" ;;
	xterm) printf '%s\0' "$lt_terminal" -class "$lt_class" -T "$lt_title" -e "$@" ;;
	# Instance and class both (#582).
	alacritty) printf '%s\0' "$lt_terminal" --class "$lt_class,$lt_class" --title "$lt_title" -e "$@" ;;
	*) printf '%s\0' "$lt_terminal" "$(lyona_terminal_exec_option "$lt_terminal")" "$@" ;;
	esac
}

# The desktop entries Settings > Defaults offers, as TERMINAL:DESKTOP-ID, in
# LYONA_TERMINALS' order. Alacritty has none: Lyona no longer installs it, so
# Settings does not offer it. A table, so the lookups below start no process.
LYONA_TERMINAL_DESKTOP_IDS=(
	ghostty:com.mitchellh.ghostty.desktop
	kitty:kitty.desktop
	xfce4-terminal:xfce4-terminal.desktop
	st:st.desktop
	xterm:xterm.desktop
	warp-terminal:dev.warp.Warp.desktop
	warp-terminal:warp-terminal.desktop
)

# The desktop entries for the terminal, one a line.
lyona_terminal_desktop_ids() {
	local lt_entry
	for lt_entry in "${LYONA_TERMINAL_DESKTOP_IDS[@]}"; do
		[[ ${lt_entry%%:*} != "${1##*/}" ]] || printf '%s\n' "${lt_entry#*:}"
	done
}

# The terminal a desktop entry opens; fails for any other entry.
lyona_terminal_for_desktop_id() {
	local lt_entry
	for lt_entry in "${LYONA_TERMINAL_DESKTOP_IDS[@]}"; do
		if [[ ${lt_entry#*:} == "$1" ]]; then
			printf '%s\n' "${lt_entry%%:*}"
			return 0
		fi
	done
	return 1
}

# The installed terminals, best first, one a line.
lyona_terminals_found() {
	local lt_name
	for lt_name in "${LYONA_TERMINALS[@]}"; do
		! command -v "$lt_name" >/dev/null 2>&1 || printf '%s\n' "$lt_name"
	done
}

# The best installed terminal, or xterm when none is (install.sh then
# installs one). Moved here from dwm-utils.sh (#583).
detect_terminal() {
	lyona_terminal_first_found || printf '%s\n' xterm
}

# The best installed terminal; fails when none is. (No pipe into head: under
# pipefail its early exit would fail the caller.)
lyona_terminal_first_found() {
	local lt_name
	for lt_name in "${LYONA_TERMINALS[@]}"; do
		if command -v "$lt_name" >/dev/null 2>&1; then
			printf '%s\n' "$lt_name"
			return 0
		fi
	done
	return 1
}

# WORDS joined as "a, b or c".
lyona_terminals_text() {
	local lt_out='' lt_i
	for ((lt_i = 1; lt_i <= $#; lt_i++)); do
		if ((lt_i == 1)); then
			lt_out=${!lt_i}
		elif ((lt_i == $#)); then
			lt_out+=" or ${!lt_i}"
		else
			lt_out+=", ${!lt_i}"
		fi
	done
	printf '%s\n' "$lt_out"
}

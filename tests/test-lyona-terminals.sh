#!/usr/bin/env bash
set -euo pipefail

# One list of terminals (#583): scripts/lyona-terminals.sh is the only place
# that lists them. A script that lists terminals of its own (two or more names
# on one code line, or a case arm for one) fails here, so a change to the list
# cannot miss one, as #552 missed Alacritty in the update terminal.
#
# Also the list itself: every terminal has a tier and a command line, the
# installed ones are known, and each desktop entry maps back to its terminal.

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
make_workspace

# shellcheck source=scripts/lyona-terminals.sh
. "$repo/scripts/lyona-terminals.sh"

# Code that is about one terminal's own features, not a list of terminals:
# the package lists (package names, not commands), and the theme files Ghostty
# and kitty import.
allowed='^scripts/(lyona-terminals\.sh|dwm-packages\.sh|dwm-settings-appearance|dwm-settings-theme):'

names=$(printf '%s ' "${LYONA_TERMINALS[@]}")
found=$(cd "$repo" && git ls-files install.sh 'scripts/*' | grep -v '\.md$' | while IFS= read -r file; do
	[[ -f $file ]] || continue
	awk -v file="$file" -v names="$names" '
		BEGIN { n = split(names, terminal, " ") }
		/^[[:space:]]*#/ { next }
		{
			hits = 0
			for (i = 1; i <= n; i++)
				if (match($0, "(^|[^A-Za-z0-9_.-])" terminal[i] "([^A-Za-z0-9_-]|$)")) hits++
			arm = 0
			for (i = 1; i <= n; i++)
				if ($0 ~ ("^[[:space:]]*" terminal[i] "([[:space:]]*\\|[^)]*)?\\)")) arm = 1
			if (hits >= 2 || arm) print file ":" FNR ": " $0
		}' "$file"
done | grep -Ev "$allowed" || :)
[[ -z $found ]] || fail "terminals listed outside scripts/lyona-terminals.sh:
$found"

# The guard catches what it should: a copy of the old list, and a case arm.
probe=$work/probe
mkdir -p "$probe"
printf 'for t in ghostty kitty xterm; do :; done\n' >"$probe/list"
# shellcheck disable=SC2016 # literal shell text
printf 'case $t in\n\talacritty) : ;;\nesac\n' >"$probe/arm"
printf '# ghostty kitty in a comment\nprintf "Install kitty\\n"\n' >"$probe/fine"
for file in list arm fine; do
	hit=$(awk -v names="$names" '
		BEGIN { n = split(names, terminal, " ") }
		/^[[:space:]]*#/ { next }
		{
			hits = 0
			for (i = 1; i <= n; i++)
				if (match($0, "(^|[^A-Za-z0-9_.-])" terminal[i] "([^A-Za-z0-9_-]|$)")) hits++
			for (i = 1; i <= n; i++)
				if ($0 ~ ("^[[:space:]]*" terminal[i] "([[:space:]]*\\|[^)]*)?\\)")) hits = 2
			if (hits >= 2) print
		}' "$probe/$file")
	case $file in
	fine) [[ -z $hit ]] || fail "the guard flagged a single mention: $hit" ;;
	*) [[ -n $hit ]] || fail "the guard missed $file" ;;
	esac
done

# The list.
for name in "${LYONA_TERMINALS_INSTALLED[@]}"; do
	[[ " ${LYONA_TERMINALS[*]} " == *" $name "* ]] || fail "$name is installed but not in LYONA_TERMINALS"
done
for name in "${LYONA_TERMINALS[@]}"; do
	tier=$(lyona_terminal_tier "$name")
	case $tier in
	gpu) [[ -n $(lyona_terminal_min_gl "$name") ]] || fail "$name is a GPU terminal with no OpenGL version" ;;
	cpu | other) [[ -z $(lyona_terminal_min_gl "$name") ]] || fail "$name needs OpenGL but is not a GPU terminal" ;;
	*) fail "$name has no tier" ;;
	esac
	mapfile -d '' -t argv < <(lyona_terminal_argv "/usr/bin/$name" my-class 'my title' cmd arg)
	[[ ${argv[0]} == "/usr/bin/$name" && ${argv[-2]} == cmd && ${argv[-1]} == arg ]] ||
		fail "$name: command line ${argv[*]}"
	if lyona_terminal_sets_class "$name"; then
		[[ " ${argv[*]} " == *my-class* && " ${argv[*]} " == *'my title'* ]] ||
			fail "$name names its class, but its command line has no class or title: ${argv[*]}"
	fi
	while IFS= read -r id; do
		[[ $(lyona_terminal_for_desktop_id "$id") == "$name" ]] || fail "$id does not map back to $name"
	done < <(lyona_terminal_desktop_ids "$name")
done
lyona_terminal_sets_class warp-terminal && fail 'warp-terminal cannot name its class'
[[ -z $(lyona_terminal_desktop_ids alacritty) ]] || fail 'Settings offers Alacritty, which Lyona no longer installs'
lyona_terminal_for_desktop_id firefox.desktop >/dev/null && fail 'firefox.desktop maps to a terminal'
[[ $(lyona_terminals_text a b c) == 'a, b or c' && $(lyona_terminals_text a) == a ]] ||
	fail "lyona_terminals_text joins wrongly: $(lyona_terminals_text a b c)"

printf 'lyona-terminals: PASS\n'

#!/bin/bash
# Seed fresh accounts with browser, media and image defaults; never replace existing preferences.
set -euo pipefail

[[ $(id -u) != 0 ]] || {
	printf 'seed-default-apps: refusing to run as root; it seeds one user account\n' >&2
	exit 1
}
[[ $# == 0 ]] || {
	printf 'usage: seed-default-apps.sh\n' >&2
	exit 2
}

# A checkout keeps the shared shell code beside the scripts; an install keeps it
# in PREFIX/lib/lyona, beside PREFIX/bin (Sync Sprint 12 S12-13).
lyona_lib=${BASH_SOURCE[0]%/*}
[[ -f $lyona_lib/dwm-xdg.sh ]] || lyona_lib=${lyona_lib%bin}lib/lyona
# shellcheck source=scripts/dwm-xdg.sh
. "$lyona_lib/dwm-xdg.sh"
lyona_xdg_dirs

# Desktop-specific files take precedence over the generic MIME file too.
shopt -s nullglob
for file in "$config_home/mimeapps.list" "$config_home/"*-mimeapps.list \
	"$data_home/applications/mimeapps.list" "$data_home/applications/"*-mimeapps.list \
	"$data_home/applications/defaults.list"; do
	if [[ -e $file || -L $file ]]; then
		printf 'Preserving existing application defaults: %s\n' "$file"
		exit 0
	fi
done

# Resolve installed XDG entries, validate all handlers before writing, and
# advertise only the media/image formats supported by those entries.
associations=$(
	python3 - <<'PY'
import configparser
import os
from pathlib import Path
import re
import shlex
import shutil
import sys

roots = [Path(os.environ.get('XDG_DATA_HOME', str(Path.home() / '.local/share')))]
roots += [Path(p) for p in os.environ.get('XDG_DATA_DIRS', '/usr/local/share:/usr/share').split(':') if p]

# Whether PROGRAM is installed: an absolute path that is executable, or a name
# on PATH (as dwm_desktop_entry_runnable decides).
def installed(program):
    if '/' in program:
        return os.path.isfile(program) and os.access(program, os.X_OK)
    return shutil.which(program) is not None

# Whether the entry's own program is installed: its TryExec, else the first
# word of its Exec. A user's copy of the entry may name another program than
# the package's.
def runnable(app):
    try_exec = app.get('TryExec', '').strip()
    if try_exec:
        return installed(try_exec)
    # The string escapes first (\s is a space), then the Exec quoting.
    escapes = {'s': ' ', 'n': '\n', 't': '\t', 'r': '\r', '\\': '\\\\'}
    exec_line = re.sub(r'\\(.)', lambda m: escapes.get(m.group(1), m.group(0)), app.get('Exec', ''))
    try:
        words = shlex.split(exec_line)
    except ValueError:
        return False
    return bool(words) and installed(words[0])

def entry(desktop, command, prefixes, required=True):
    path = next((root / 'applications' / desktop for root in roots
                 if (root / 'applications' / desktop).is_file()), None)
    if path is None or shutil.which(command) is None:
        if required:
            sys.exit(f'Missing default application: {desktop} ({command})')
        return False
    parser = configparser.ConfigParser(interpolation=None, strict=False)
    try:
        parser.read(path, encoding='utf-8')
        app = parser['Desktop Entry']
    except (configparser.Error, KeyError, OSError, UnicodeDecodeError):
        # Unreadable, malformed, or with no [Desktop Entry] group.
        app = None
    if (app is None or app.get('Hidden', 'false').lower() == 'true'
            or app.get('Type') != 'Application' or not runnable(app)):
        if required:
            sys.exit(f'Unusable default application: {desktop}')
        return False
    mimes = [m for m in app.get('MimeType', '').split(';') if m.startswith(prefixes)]
    if not mimes:
        if required:
            sys.exit(f'No supported MIME types advertised by {desktop}')
        return False
    for mime in mimes:
        print(f'{mime}={desktop};')
    return True

entry('io.github.celluloid_player.Celluloid.desktop', 'celluloid', ('audio/', 'video/', 'application/'))
entry('sxiv.desktop', 'sxiv', ('image/',))
entry('thunar.desktop', 'thunar', ('inode/directory',), required=False)
# The browser (#240), for the web types only: LibreWolf and Firefox also claim
# other types (PDF, images, audio, video), which stay with their handlers.
# LibreWolf (#595), else Firefox (aarch64, or an install from before #595),
# never both.
web = ('x-scheme-handler/http', 'x-scheme-handler/https', 'text/html', 'application/xhtml+xml')
entry('librewolf.desktop', 'librewolf', web, required=False) or \
    entry('firefox.desktop', 'firefox', web, required=False)
PY
)

# Atomic publication avoids leaving a partial MIME file after an error.
mkdir -p "$config_home"
target=$(mktemp "$config_home/.lyona-mimeapps.XXXXXX")
trap 'rm -f "$target"' EXIT
printf '[Default Applications]\n%s\n' "$associations" >"$target"

# Link the complete file without replacing a preference written since the
# initial check. A rename would silently overwrite that concurrent choice.
# ln's own message is shown only when publishing failed: a preference that
# appeared in the meantime is the expected case, and ln's "File exists" there
# read as an error just before the defaults were kept.
if ! ln_error=$(ln -T -- "$target" "$config_home/mimeapps.list" 2>&1); then
	if [[ -e $config_home/mimeapps.list || -L $config_home/mimeapps.list ]]; then
		printf 'Preserving existing application defaults: %s\n' "$config_home/mimeapps.list"
		exit 0
	fi
	printf 'Could not publish application defaults: %s\n' "$config_home/mimeapps.list" >&2
	[[ -z $ln_error ]] || printf '%s\n' "$ln_error" >&2
	exit 1
fi
printf 'Configured fresh-account browser, media, image, and file-manager defaults.\n'

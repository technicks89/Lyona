#!/usr/bin/env bash
# What a new account gets beside make install-user, in one place (#625):
# install.sh runs these steps for the user who runs it, and the Raspberry Pi
# image's first boot for the user it created. Sourced (bash), never run; the
# steps run as the user, with their HOME. A step added here reaches both.

# The wallpapers, pinned to a reviewed commit (Sync Sprint 16 R16-16): install.sh
# fetches them while sudo is cached. Re-pin after looking at what changed.
LYONA_WALLPAPERS_URL="https://github.com/technicks89/nord-background.git"
LYONA_WALLPAPERS_REF="8f3dc598c132eaabdba7e7af5dc0acb45fbaa2b3"

# The steps of an install profile, in order.
lyona_user_steps() { # PROFILE
	printf 'profile\n'
	case $1 in
	recommended) printf 'prompt\n' ;;
	full) printf '%s\n' prompt folders wallpapers ;;
	esac
}

# What a step does, for the progress line.
lyona_user_step_label() { # STEP
	case $1 in
	profile) printf 'Recording the install profile and the default applications' ;;
	prompt) printf 'Setting up the shell prompt (mybash)' ;;
	folders) printf 'Making the user folders' ;;
	wallpapers) printf 'Downloading the wallpapers' ;;
	esac
}

# What to say when a step failed. SOURCE is the lyona source to name.
lyona_user_step_warning() { # STEP SOURCE PROFILE
	case $1 in
	profile) printf "The account's defaults were not all reconciled; run %s/scripts/lyona-reconcile-user --profile %s to try again." "$2" "$3" ;;
	prompt) printf 'The shell prompt (mybash) was not set up, so the default bash prompt remains; run %s/scripts/install-mybash to try again.' "$2" ;;
	folders) printf 'The user folders (Pictures, Documents and so on) were not made; run xdg-user-dirs-update.' ;;
	wallpapers) printf 'The wallpapers were not downloaded; add your own to ~/Pictures/backgrounds.' ;;
	esac
}

# Runs one step.
lyona_user_step() { # STEP SOURCE PROFILE
	case $1 in
	profile) "$2/scripts/lyona-reconcile-user" --profile "$3" ;;
	prompt) "$2/scripts/install-mybash" ;;
	folders) ! command -v xdg-user-dirs-update >/dev/null 2>&1 || xdg-user-dirs-update ;;
	wallpapers) lyona_fetch_wallpapers ;;
	*) return 1 ;;
	esac
}

# ~/Pictures/backgrounds, unless it is there. Shallow, and without the
# repository itself: a full clone left ~139 MiB of history in the folder for
# every tool that walks it, and nothing here ever pulls updates. Fetched beside
# it and moved in whole, so a failed download leaves no folder behind.
lyona_fetch_wallpapers() {
	local folder=$HOME/Pictures/backgrounds tmp
	[[ ! -d $folder ]] || return 0
	mkdir -p "$HOME/Pictures" &&
		tmp=$(mktemp -d "$HOME/Pictures/.wallpapers.XXXXXX") || return 1
	if git -C "$tmp" init --quiet &&
		git -C "$tmp" fetch --quiet --depth 1 "$LYONA_WALLPAPERS_URL" "$LYONA_WALLPAPERS_REF" &&
		git -C "$tmp" -c advice.detachedHead=false checkout --quiet FETCH_HEAD &&
		rm -rf -- "$tmp/.git" && mv -- "$tmp" "$folder"; then
		return 0
	fi
	rm -rf -- "$tmp"
	return 1
}

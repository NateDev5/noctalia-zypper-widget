# Zypper Updates for Noctalia

A bar widget for [Noctalia](https://noctalia.dev) that shows how many zypper package updates are pending. It has three parts:

- **Bar widget:** the number of pending updates, with the last check time in the tooltip.
- **Panel:** the list of updates with old and new versions, a filter, and buttons to re-check or install everything.
- **Service:** refreshes the repositories and checks for updates in the background (every 30 minutes by default, set with the `check_interval` setting).

## Install

```sh
./install.sh        # widget goes after "media", or at the end of the bar
./install.sh tray   # widget goes before "tray" instead
```

Noctalia must be running. The script asks for `sudo` once to install two systemd units and a polkit rule:

- `zypper-updates-refresh.service` runs `zypper refresh`. The polkit rule lets your user start it without a password.
- `zypper-updates-upgrade.service` runs `zypper dup` on Tumbleweed and Slowroll, and `zypper update` elsewhere. Starting it asks for the admin password through polkit.

## Usage

- **Widget:** click to open the panel, right-click to check again.
- **Panel:** type to filter packages, use the download button to install all updates.

If an update fails, see `journalctl -u zypper-updates-upgrade.service`, or run the update in a terminal to resolve conflicts.

## AI disclosure

This plugin was written with Claude Opus 5.5, and then reviewed and tested by me.

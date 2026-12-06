#!/usr/bin/env bash
# Noctalia must be running. Safe to re-run.
# Asks for sudo once to install two root units: a repo refresh the current user
# can start without a password, and the update itself, which asks for the admin
# password through polkit.
#
#   ./install.sh                  # widget goes after "media" (or at the end)
#   ./install.sh tray             # widget goes before "tray" instead
set -euo pipefail

PLUGIN_ID="nate/zypper-updates"
WIDGET_ID="$PLUGIN_ID:widget"
SOURCE_NAME="local"
BAR_KEY="bar.default.end"
BEFORE="${1:-}"
REFRESH_UNIT="zypper-updates-refresh.service"
UNIT_PATH="/etc/systemd/system/$REFRESH_UNIT"
UPGRADE_UNIT="zypper-updates-upgrade.service"
RULE_PATH="/etc/polkit-1/rules.d/50-zypper-updates-refresh.rules"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

die() { echo "error: $*" >&2; exit 1; }

command -v zypper   >/dev/null || die "zypper not found"
command -v noctalia >/dev/null || die "noctalia not found (sudo zypper in noctalia)"
command -v python3  >/dev/null || die "python3 not found"
[[ -f "$REPO_DIR/zypper-updates/plugin.toml" ]] || die "zypper-updates/plugin.toml not found next to this script"
noctalia msg plugins list >/dev/null 2>&1 || die "noctalia is not running; start it and re-run"

unit="[Unit]
Description=Refresh zypper repositories
Wants=network-online.target
After=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/bin/zypper --non-interactive refresh
"
case "$(. /etc/os-release && echo "$ID")" in
  opensuse-tumbleweed|opensuse-slowroll) upgrade_cmd="dup" ;;
  *) upgrade_cmd="update" ;;
esac
upgrade_unit="[Unit]
Description=Install zypper updates
Wants=network-online.target
After=network-online.target

[Service]
Type=oneshot
TimeoutStartSec=infinity
SuccessExitStatus=100 101 102 103 106 107
ExecStart=/usr/bin/zypper --non-interactive $upgrade_cmd --auto-agree-with-licenses
"
rule="polkit.addRule(function (action, subject) {
  if (action.id == \"org.freedesktop.systemd1.manage-units\" &&
      action.lookup(\"unit\") == \"$REFRESH_UNIT\" &&
      action.lookup(\"verb\") == \"start\" &&
      subject.user == \"$USER\" && subject.local && subject.active) {
    return polkit.Result.YES;
  }
});
"
printf '%s' "$unit" | sudo tee "$UNIT_PATH" >/dev/null
printf '%s' "$upgrade_unit" | sudo tee "/etc/systemd/system/$UPGRADE_UNIT" >/dev/null
printf '%s' "$rule" | sudo tee "$RULE_PATH" >/dev/null
sudo chmod 644 "$RULE_PATH"
sudo systemctl daemon-reload
echo "installed $REFRESH_UNIT, $UPGRADE_UNIT (zypper $upgrade_cmd) and $RULE_PATH"

if grep -q "^$SOURCE_NAME " <<<"$(noctalia msg plugins source list)"; then
  echo "source '$SOURCE_NAME' already registered"
else
  noctalia msg plugins source add "$SOURCE_NAME" path "$REPO_DIR"
  echo "added source '$SOURCE_NAME' -> $REPO_DIR"
fi

line=""
for _ in {1..10}; do
  line="$(noctalia msg plugins list | grep "^$PLUGIN_ID " || true)"
  [[ -n "$line" ]] && break
  sleep 1
done
[[ -n "$line" ]] || die "$PLUGIN_ID did not appear in 'noctalia msg plugins list'"
if [[ "$line" == *" enabled"* ]]; then
  echo "$PLUGIN_ID already enabled"
else
  noctalia msg plugins enable "$PLUGIN_ID"
  echo "enabled $PLUGIN_ID"
fi

current="$(noctalia msg config-get "$BAR_KEY")"
new="$(python3 - "$current" "$WIDGET_ID" "$BEFORE" <<'EOF'
import ast, json, sys
cur, widget, before = sys.argv[1], sys.argv[2], sys.argv[3]
items = list(ast.literal_eval(cur.strip()))
if widget in items:
    sys.exit(0)
if before and before in items:
    items.insert(items.index(before), widget)
elif "media" in items:
    items.insert(items.index("media") + 1, widget)
else:
    items.append(widget)
print(json.dumps(items))
EOF
)"
if [[ -z "$new" ]]; then
  echo "widget already on the bar"
else
  noctalia msg config-set "$BAR_KEY" "$new"
  echo "added widget to $BAR_KEY"
fi

noctalia msg plugin "$PLUGIN_ID:service" all check >/dev/null
echo "done. Left-click the 📦 count to list updates, right-click to re-check."

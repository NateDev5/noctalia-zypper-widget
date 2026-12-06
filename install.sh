#!/usr/bin/env bash
# Install the zypper-updates Noctalia plugin and put its widget on the bar.
# Safe to run more than once. Noctalia must be running.
#
#   ./install.sh                  # widget goes after "media" (or at the end)
#   ./install.sh tray             # widget goes before "tray" instead
set -euo pipefail

PLUGIN_ID="nate/zypper-updates"
WIDGET_ID="$PLUGIN_ID:widget"
SOURCE_NAME="local"
BAR_KEY="bar.default.end"
BEFORE="${1:-}"

# The plugin source is this repo: the folder holding zypper-updates/.
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

die() { echo "error: $*" >&2; exit 1; }

command -v zypper   >/dev/null || die "zypper not found"
command -v noctalia >/dev/null || die "noctalia not found (sudo zypper in noctalia)"
command -v python3  >/dev/null || die "python3 not found"
[[ -f "$REPO_DIR/zypper-updates/plugin.toml" ]] || die "zypper-updates/plugin.toml not found next to this script"
noctalia msg plugins list >/dev/null 2>&1 || die "noctalia is not running; start it and re-run"

# 1. Plugin source
if grep -q "^$SOURCE_NAME " <<<"$(noctalia msg plugins source list)"; then
  echo "source '$SOURCE_NAME' already registered"
else
  noctalia msg plugins source add "$SOURCE_NAME" path "$REPO_DIR"
  echo "added source '$SOURCE_NAME' -> $REPO_DIR"
fi

# 2. Enable the plugin (it can take a moment to show up after adding the source)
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

# 3. Add the widget to the bar, if it is not there yet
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

echo "done. Left-click the 📦 count to list updates, right-click to re-check."

#!/bin/sh
set -e
if pgrep -xq iTerm2; then
    echo "Quit iTerm2 first (Cmd+Q), then run this from Terminal.app." >&2
    exit 1
fi
D=com.googlecode.iterm2
BACKUP="$HOME/.iterm2-prefs-backup-$(date +%Y%m%d-%H%M%S).plist"
PREFS="$(mktemp -d)/prefs.plist"
defaults export "$D" "$BACKUP"
cp "$BACKUP" "$PREFS"
python3 - "$PREFS" /Applications/iTerm.app/Contents/Resources/DefaultGlobalKeyMap.plist <<'EOF'
import plistlib, sys

path, default_global = sys.argv[1:3]
prefs = plistlib.load(open(path, "rb"))

prefs["PromptOnQuit"] = False
prefs["OnlyWhenMoreTabs"] = False
prefs["QuitWhenAllWindowsClosed"] = True

keys = prefs.get("GlobalKeyMap") or plistlib.load(open(default_global, "rb"))
for k in ("0xf702-0x300000", "0xf703-0x300000"):  # Cmd+Left/Right
    keys.pop(k, None)
v2 = {"Version": 2, "Apply Mode": 0, "Text": "", "Escaping": 1}
keys["0x9-0x40000-0x30-0x1"] = {**v2, "Action": 0}   # Ctrl+Tab: next tab
keys["0x19-0x60000-0x30-0x1"] = {**v2, "Action": 2}  # Ctrl+Shift+Tab: previous tab
prefs["GlobalKeyMap"] = keys

natural_text_editing = {
    "0xf702-0x280000": {"Action": 10, "Text": "b"},
    "0xf703-0x280000": {"Action": 10, "Text": "f"},
    "0xf702-0x300000": {"Action": 11, "Text": "0x1"},
    "0xf703-0x300000": {"Action": 11, "Text": "0x5"},
    "0x7f-0x80000": {"Action": 11, "Text": "0x1b 0x7f"},
    "0x7f-0x100000": {"Action": 11, "Text": "0x15"},
    "0xf728-0x0": {"Action": 11, "Text": "0x4"},
    "0xf728-0x80000": {"Action": 10, "Text": "d"},
}
guid = prefs.get("Default Bookmark Guid")
for profile in prefs.get("New Bookmarks", []):
    if profile.get("Guid") != guid:
        continue
    profile["Cursor Type"] = 1  # vertical bar
    profile["Keyboard Map"] = {**profile.get("Keyboard Map", {}), **natural_text_editing}
    for trigger in profile.get("Triggers", []):
        if (trigger.get("action") in ("iTermEnterWorkgroupTrigger", "iTermExitWorkgroupTrigger")
                and trigger.get("eventParams", {}).get("jobName") == "claude"):
            trigger["disabled"] = True

plistlib.dump(prefs, open(path, "wb"))
EOF
defaults import "$D" "$PREFS"
echo "Applied. Backup: $BACKUP"

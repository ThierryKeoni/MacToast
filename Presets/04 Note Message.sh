#!/bin/zsh
# Dialog with the note (info) icon.
osascript -e 'display dialog "Software Update is required to connect to your device." with title "Software Update" buttons {"Not Now", "Install"} default button "Install" with icon note'

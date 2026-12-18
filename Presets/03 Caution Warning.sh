#!/bin/zsh
# Dialog with the yellow caution icon.
osascript -e 'display dialog "Your startup disk is almost full. You need to make more space available on your startup disk by deleting files." with title "Startup Disk Full" buttons {"Manage…", "OK"} default button "OK" with icon caution'

#!/bin/zsh
# Dialog with the red stop icon.
osascript -e 'display dialog "The operation can’t be completed because an unexpected error occurred (error code -36)." with title "Finder" buttons {"OK"} default button "OK" with icon stop'

#!/bin/zsh
# Closes by itself after 5 seconds.
osascript -e 'display dialog "Your Mac will restart in 5 seconds because of a problem." with title "Kernel Panic" buttons {"Restart"} default button "Restart" with icon stop giving up after 5'

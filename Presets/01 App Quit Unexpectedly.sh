#!/bin/zsh
# Classic "quit unexpectedly" alert.
osascript -e 'display alert "“Finder” quit unexpectedly." message "Click Reopen to open the application again. Click Report to see more details or send a report to Apple." as critical buttons {"Ignore", "Report…", "Reopen"} default button "Reopen"'

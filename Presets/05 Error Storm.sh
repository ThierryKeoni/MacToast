#!/bin/zsh
# Opens 8 error dialogs one after another – the classic crazy error chain.
for i in {1..8}; do
  osascript -e "display dialog \"An unknown error occurred. (-$((i * 1000 + 43)))\" with title \"Error $i\" buttons {\"OK\"} default button \"OK\" with icon stop" &
  sleep 0.35
done
wait

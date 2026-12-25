#!/bin/bash
# Optional: gives Jarvis a real web search. Free key, no card, 1,000 searches a month: https://app.tavily.com
# What you paste is not shown, and is kept in a file only you can read. To go back to the free sources: ./searchkey.sh off
F="$HOME/Library/Application Support/Jarvis/search.key"
[ "$1" = off ] && { rm -f "$F"; echo "Removed. Jarvis uses Wikipedia and Google News again."; exit 0; }
read -rsp "Paste your Tavily key and press Return: " K; echo
[ -n "$K" ] || { echo "Nothing pasted, nothing changed."; exit 1; }
C=$(curl -s -o /dev/null -w '%{http_code}' -m 15 https://api.tavily.com/search -H "Content-Type: application/json" -H @- -d '{"query":"test","max_results":1}' <<< "Authorization: Bearer $K")
[ "$C" = 200 ] || { echo "Tavily did not accept that key (answer $C). Nothing changed."; exit 1; }
umask 077; mkdir -p "$(dirname "$F")"; printf '%s' "$K" > "$F"; echo "Works. Jarvis uses it from the next question on."

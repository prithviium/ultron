#!/bin/bash
# Optional: lets Ultron think with much bigger open models (gpt-oss 120B, then Qwen 3.8 27B) on Groq's free servers, for chat and questions about the world.
# Free key, no card: https://console.groq.com. It is never shown, and is kept in a file only you can read.
#   ./groqkey.sh              paste a key
#   ./groqkey.sh path/to/.env take GROQ_API_KEY from that file
#   ./groqkey.sh off          go back to thinking only on this Mac
F="$HOME/Library/Application Support/Jarvis/groq.key"
[ "$1" = off ] && { rm -f "$F"; echo "Removed. Ultron thinks only on this Mac again."; exit 0; }
if [ -n "$1" ]; then K=$(sed -n 's/^GROQ_API_KEY=//p' "$1" | tail -1 | tr -d "\"' \r"); else read -rsp "Paste your Groq key and press Return: " K; echo; fi
[ -n "$K" ] || { echo "No key found, nothing changed."; exit 1; }
C=$(curl -s -o /dev/null -w '%{http_code}' -m 15 https://api.groq.com/openai/v1/models -H @- <<< "Authorization: Bearer $K")
[ "$C" = 200 ] || { echo "Groq did not accept that key (answer $C). Nothing changed."; exit 1; }
umask 077; mkdir -p "$(dirname "$F")"; printf '%s' "$K" > "$F"; echo "Works. Ultron uses it from the next question on."

# Jarvis

A small, free voice assistant for the Mac that talks like a close friend, in English, Hindi and Hinglish. It hears, thinks and speaks on your Mac: no account, no API key, no cloud AI.

Press **Option+Space**, talk, and he answers in a small square in the corner. The microphone is open only after you press the key. You can also type.

## What he does

- **Talks**: "aaj boss ne bahut daanta", "tell me a joke"
- **Knows you**: he remembers your talks and lasting things you tell him ("meri behen doctor hai"), follows "and Messi?" or "how old is he", and forgets when you say "forget that ..."
- **Notes and reminders**: "yaad rakhna ki rent 18000 hai", "remind me at 6 to call Maa", "what are my plans tomorrow"
- **Messages** (WhatsApp, or iMessage when you say so): "Rahul ko bolo main late hoon", "koi naya message aaya?"
- **Opens and closes**: "YouTube kholo", "find my resume pdf", "close Safari"
- **Changes settings**: volume, brightness, dark mode, Wi-Fi, Bluetooth, music, lock, sleep, restart
- **Looks things up**: weather, news, "who is the prime minister of Japan"

He always asks before sending a message, deleting something, restarting or shutting down.

## What leaves your Mac

Only what you ask him to look up: a city (Open-Meteo), a news topic (Google News), a question (Google News and Wikipedia, or Google News and Tavily if you add a key) or a song (YouTube). Messages go through your own WhatsApp or Messages app. Notes and what he remembers about you are plain files, `~/Jarvis/Notes.md` and `~/Jarvis/Memory.md`, that you can read, change or delete; reminders and events go into Apple's own apps.

## Set up

You need an Apple silicon Mac with macOS 26 or later, Apple Intelligence turned on, Xcode, about 6 GB of free disk space and, ideally, 16 GB of memory. He uses about 4.3 GB of memory while chatting and gives it back after three quiet minutes.

```bash
./setup.sh         # downloads the voice (385 MB) and the chat model (5.2 GB)
./certificate.sh   # optional: macOS then keeps your permissions when you rebuild
./build.sh run
```

For better answers to questions about the world you can add a free [Tavily](https://app.tavily.com) key (1,000 searches a month, no card) with `./searchkey.sh`. Without it he reads Wikipedia and Google News.

macOS asks for each permission the first time it is needed. WhatsApp needs Accessibility: under "Choose Apps", picking only WhatsApp is enough.

## Limits

- He can't click or type inside other apps, and he can't read iMessages.
- He only sees the ten or so latest WhatsApp chats when reading, and never opens them, so nobody gets blue ticks.
- Web answers come from headlines and an encyclopedia. Check anything important.

## Tests

```bash
J=build/Jarvis.app/Contents/MacOS/Jarvis
$J --check     # times, names, orders, spelling
$J --flow      # whole conversations with made-up people; sends nothing
$J --route 0   # everyday lines through the sorter (and --route 1)
$J --hard 3    # sentences the rules never saw, through the real model (and 0, 2)
```

## Built with

Apple's on-device speech recognition and language model, [Gemma 4](https://huggingface.co/mlx-community/gemma-4-e4b-it-4bit) through [MLX Swift](https://github.com/ml-explore/mlx-swift-lm), and the [Supertonic 3](https://huggingface.co/Supertone/supertonic-3) voice through ONNX Runtime. The models are downloaded, not included, and come under their own licences.

## License

Jarvis is under the [MIT License](LICENSE).

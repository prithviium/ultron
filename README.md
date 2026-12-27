# Ultron

A small, free voice assistant for the Mac that talks like a close friend, in English, Hindi and Hinglish. It hears, thinks and speaks on your Mac: no account, no API key, no cloud AI. If you want him smarter, you can add a free key for a bigger model (below).

Press **Option+Space**, talk, and Wukong, the small Monkey King on your screen, answers out loud. The microphone is open only after you press the key.

## Wukong

Ultron has a body: a small Sun Wukong, the Monkey King, who lives on your screen.

- **When there is nothing to do** he sleeps, so he costs very little. He is gone while a film or game fills the screen
- **Grab him**, carry him, throw him. Click to pat him, double-click to talk
- **When you ask something** he wakes up, listens, works, and answers with his voice. No window opens
- **He points** with his staff, the only time he jumps across the screen: at the link when he opens a page, then at the first two results ("search DS unit 1 on YouTube in Safari"), at the button he is about to click, or at what you ask for ("point at the second video", "where is the share button")

For exact pointing let him see your browser: System Settings, Privacy & Security, Accessibility, Ultron, Choose Apps. He looks only at where things are, on your Mac, and sends none of it anywhere. "Wukong on the screen" in the menu bar turns him off; then he answers in a small square with a kolam, where you can also type.

## What he does

- **Talks**: "aaj boss ne bahut daanta", "tell me a joke"
- **Knows you**: he remembers your talks and lasting things you tell him ("meri behen doctor hai"), follows "and Messi?" or "how old is he", and forgets when you say "forget that ..."
- **Notes and reminders**: "yaad rakhna ki rent 18000 hai", "remind me at 6 to call Maa", "what are my plans tomorrow"
- **Messages** (WhatsApp, or iMessage when you say so): "Rahul ko bolo main late hoon", "koi naya message aaya?"
- **Opens and closes**: "YouTube kholo", "find my resume pdf", "close Safari"
- **Changes settings**: volume, brightness, dark mode, Wi-Fi, Bluetooth, music, lock, sleep, restart
- **Works inside apps you allow**: "click New Note", "type buy milk", "press command S", "Notes mein naya note bana aur likh doodh lana hai"
- **Guards your code**: "is my code safe", "check payday for security", "is my Mac secure", then "explain the second one", "how do I fix it", "open it". "Guard mode on" looks once a day and speaks up only about something new
- **Watches your GitHub**: "what happened on my GitHub", "latest issue", "check the jarvis repo", "any pull requests on noah", "how much did I use GitHub today", then "open it"
- **Looks things up** and tells you: weather, news, "who was the ruler of France in 1800". "Search running shoes on Amazon" searches there. Say the browser ("open GitHub in Safari", "search it in the browser") and he opens it there instead

He always asks before sending a message, restarting or shutting down, and before a click that sends, deletes, pays, posts or allows something. He never types in password fields and stays out of password apps.

## What leaves your Mac

Only what you ask him to look up: a city (Open-Meteo), a news topic (Google News), a question (Google News and Wikipedia, or Google News and Tavily if you add a key) or a song (YouTube). If you let him look at your GitHub, he asks GitHub for it through its own tool, `gh`. For the security check, package names and versions go to [osv.dev](https://osv.dev); your code does not. Messages go through your own WhatsApp or Messages app. Notes and what he remembers about you are plain files, `~/Jarvis/Notes.md` and `~/Jarvis/Memory.md`, that you can read, change or delete; reminders and events go into Apple's own apps.

## Set up

You need an Apple silicon Mac with macOS 26 or later, Xcode, about 8 GB of free disk space and, ideally, 16 GB of memory. He uses about 6 GB of memory while you talk to him and gives it back after ten quiet minutes, or at once when the Mac runs short.

```bash
./setup.sh         # downloads the voice (385 MB), the listening model (1.6 GB) and the chat model (5.2 GB)
./certificate.sh   # optional: macOS then keeps your permissions when you rebuild
./build.sh run
```

**Smarter chat (optional).** `./groqkey.sh` with a free [Groq](https://console.groq.com) key lets him use gpt-oss 120B (and Qwen 3.8 27B when that one is at its free limit), open models on Groq's servers, for chat and questions about the world. Your words for those, and earlier chat and searches, go to Groq. Commands, messages, your notes and what he remembers about you, GitHub and the security check stay on your Mac, and anything with a password or OTP in it too. Without a connection, or past the free limit, he thinks on your Mac as before. `./groqkey.sh off` removes it.

For better answers to questions about the world you can add a free [Tavily](https://app.tavily.com) key (1,000 searches a month, no card) with `./searchkey.sh`. Without it he reads Wikipedia and Google News.

The first time he runs, he asks whether he may look at your GitHub. Say yes and GitHub's own page opens: paste the short code he shows and approve. He never sees your password. The sign-in GitHub gives its tool could also change things; Ultron has no code that does, he only reads. Say "disconnect GitHub" to stop him, and `gh auth logout` to remove the sign-in itself.

macOS asks for each permission the first time it is needed. WhatsApp, and any app he should click or type in, needs Accessibility: under "Choose Apps", pick only the apps you want him in.

## Limits

- Inside apps he finds things by their names, so an app that gives its buttons no names is closed to him. He plans a few simple steps, not long jobs.
- He can't read iMessages.
- The security check looks for leaked keys ([Gitleaks](https://github.com/gitleaks/gitleaks)), packages with known holes ([OSV-Scanner](https://github.com/google/osv-scanner)) and a few Mac settings. It only looks, changes nothing, covers projects with your own commits, and "no known problems" does not mean perfectly safe.
- He only sees the ten or so latest WhatsApp chats when reading, and never opens them, so nobody gets blue ticks.
- Web answers come from headlines and an encyclopedia. Check anything important.

## Tests

```bash
J=build/Ultron.app/Contents/MacOS/Ultron
$J --check     # times, names, orders, spelling, what he points at
$J --flow      # whole conversations with made-up people; sends nothing
$J --route 0   # everyday lines through the sorter (and --route 1)
$J --hard 3    # sentences the rules never saw, through the real model (and 0, 2)
```

## Built with

[Qwen3-ASR](https://huggingface.co/mlx-community/Qwen3-ASR-1.7B-4bit) for listening (following the reference code of [mlx-qwen3-asr](https://pypi.org/project/mlx-qwen3-asr/), Apache 2.0) with Apple's on-device speech recognition beside it, [Gemma 4](https://huggingface.co/mlx-community/gemma-4-e4b-it-4bit) through [MLX Swift](https://github.com/ml-explore/mlx-swift-lm), and the [Supertonic 3](https://huggingface.co/Supertone/supertonic-3) voice through ONNX Runtime. The models are downloaded, not included, and come under their own licences.

## License

Ultron is under the [MIT License](LICENSE).

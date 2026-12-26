# How Jarvis handles a message conversation

Jarvis is a voice assistant for the Mac. You press a key, say one sentence, and it answers. A message to a friend on WhatsApp usually takes several sentences, each heard by a speech model that makes mistakes. This document says what Jarvis must do with each sentence.

A wrong message to a real person cannot be taken back. Asking once too often costs two seconds. When those two pull apart, Jarvis asks.

## What went wrong

These come from one evening of real use. Names are changed. "Heard" is what the speech model wrote, not always what was said.

| Situation | Heard | What Jarvis did | What it should have done |
|---|---|---|---|
| Asking "Send to Kavita Mam: ma'am?" | Send a WhatsApp message to Kavita. | Took it as a yes and tried to send "ma'am". An unfinished draft in the chat stopped it. | Started a new message to Kavita and asked for the words |
| Asking "Send to Kavita Mam: Right, that is it?" | Is it 22 new files, or is the total 22? | Dropped the message without a word and chatted about files | Taken the sentence as the new words and asked again |
| Next sentence after that | yes | Chatted: "Okay, I'll say yes" | Sent the message it had just asked about |
| Nothing open | Send Sunday morning WhatsApp. (said: "Kavita ma'am on WhatsApp") | Offered to send "Sunday morning" to the user's own notes chat | Asked who it is for |
| Asking "Did you mean Kavita Mam?" | Yes, and send her that, are those 22 new files? | "I can't find that name" | Accepted Kavita and kept the words |
| Nothing open | Message me on WhatsApp, that hi, how are you? | Used "on WhatsApp, that hi, how are you" as the words | Used "hi, how are you" |
| Asking to send | Just, hi, how are you? | Empty answer | Taken it as the new words |
| Nothing open | Search for | Looked up the words "search for" | Waited for the rest of the sentence |

## The four states

| State | What Jarvis knows | What it asks |
|---|---|---|
| Idle | nothing | nothing |
| Need person | maybe the words, maybe up to five possible people | "Who should I send it to?" or "Did you mean Kavita Mam?" |
| Need words | the person | "What should I write to Kavita Mam?" |
| Confirm | the person and the words | "Send to Kavita Mam? "I'll be back by five"" |

## Rules

1. **Only a clear yes sends, and only to the question on screen.** A clear yes is made only of yes words ("yes", "haan", "ok"), or of "send it" / "bhej do" with or without yes words, "please" and the exact name of the same person. "Haan?", "delete it", "haha", "yes but later" and anything that asks for a new message are not a yes.
2. **A question you never saw, or closed, cannot be answered.** Esc forgets it. An answer that was interrupted leaves no question behind. After 120 seconds a yes only brings the question back. Reminders and other notices wait until the question is answered.
3. **What is sent is exactly what was shown:** the person, the words and the app. Two people with one name are always told apart.
4. **While he asks "Send to ...?",** a sentence is tried in this order: a clear yes; a no; "what?" or "wait", which repeats the question; the same words for someone else ("no, send it to Maa"); "add ..."; announced new words ("no, say I'm late"); a new message, a reminder, a note or a switch on the Mac; half a yes, which repeats the question; otherwise it is the new words, and he says "Changed it" and asks again.
5. **While he asks "What should I write?",** everything is the message except a cancel, a switch on the Mac or an app you have, a new request for a message, a change of person ("nahi, Maa ko"), and talk about the address.
6. **While he asks "Did you mean ...?",** "yes, and tell her I'm late" is a yes to the person, and the rest is the message.
7. **A message is never dropped silently.** When something else ends it, he says it was not sent. When WhatsApp fails before sending, the message is kept. When it may have gone out, he says so and never tries again by himself.
8. **Your own chat is used only when you say so:** "me", "myself", "khud ko". A guess by the language model is not enough.
9. **Calling him or closing him stops a message** until the moment the send button is pressed.

## Hearing

- The speech model takes at most 70 names. The people in the newest WhatsApp chats come first, then contacts (40 in all), then sites, repositories and apps. Before, 108 apps and sites came first and no person was ever among the 70.
- He stops listening after 0.9 seconds of silence, 0.5 when the sentence is already a complete order or a no, and 1.6 while you dictate a message or after a word that cannot end a sentence ("for", "and", "the"). A yes gets the full 0.9: "yes... wait" must not send.

## Not covered

Group chats, files, voice messages, and editing a message after it was sent. "Click send" and "press enter" inside WhatsApp ask first, but do not repeat the person and the words.

## How it is tested

Each row of the table is a test with made-up people, checking exactly what was sent. `--dice 1` (any number) says random sentences in random order, with Esc, interruptions and waiting in between, and checks every message against its own list of clear yeses and against what was on screen just before.

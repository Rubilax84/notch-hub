# The voice

## What it does

The hub says aloud, in a natural woman's voice and in English, who waits for the user, what has ended and what has failed: "Claude is asking to run git push, in shop.", "Your Mac is low on memory. Chrome is using most of it." It is off until the user turns it on, in the settings under Voice.

- The voice is `af_heart` of [Kokoro 82M](https://huggingface.co/hexgrad/Kokoro-82M) v1.0. Nothing leaves the Mac.
- The app carries the programs and the voice, and not the model: 164 MB, fetched only by whoever turns the voice on and then clicks "Download".
- Apple silicon only, as the app that others get. An app that was built without the parts of the voice has no such tab.
- It only tells. Nothing is ever answered or allowed by voice, and nothing here knows how requests are answered.

### In the settings

| | |
| --- | --- |
| Say Aloud What Happens | The main switch. Without the model it says so, with the size and "Download", then how far that is, and "Cancel" |
| The line below it | How it stands now: ready, silent and why, or what went wrong, with "Try Again". It is as it was when the tab was opened or the user came back to the window |
| Play Example | Also where it is a time to be quiet, but not into a call |
| A switch for each topic | When You Are Needed, When Something Fails, When Something Is Done, When the Mac Is Overloaded, When a Limit Is Near: on. Other News: off |
| Say Names of Projects | One switch for all names: of projects, servers, apps, logins, and what a question is about |
| Remove the Voice from This Mac | Takes the model away and turns the voice off |

The menu of the hub has "Mute Voice" and "Unmute Voice" while the voice is on.

### What is said

Each thing has one sentence of our own, or two: what, where, and what is known of the reason.

| Topic | Sentences |
| --- | --- |
| Needed | "Claude is asking to run npm install", "wants to edit a file", "has a question about checkout", "has three questions", "has a plan ready", "Codex needs you", each with ", in shop"; an agent that envai holds back; a program that waits |
| Failed | "Claude has stopped, in shop. You need to sign in again.", a limit, billing, an error, "It was interrupted." where it was not the user who broke it off; "A build has failed, in shop."; a program |
| Done | "Codex is done, in shop."; a program |
| Load | What is wrong, and the app that uses the most, "most of it" only where that is more than half |
| Limits | From 90 percent and when it is used up, with the day or the time at which it starts over |
| News | Reviews, conflicts, changes wanted, quarantine, a new program, a new version |

**Nothing that somebody else has written is read out:** no question, title, command line, path, branch, plan or message. An agent, or whoever gave it its text, would else speak to everybody in the room through the hub.

- **A command** is named only when it is one of a short list (`SpokenCommand`) and nothing in the line could make another one of it: no quote, operator, redirection, substitution, line break, assignment or `sudo`, no flag before the word that says what is done, and none with which git runs another program (`--exec`, `-x`, `--upload-pack`, `--receive-pack`). Everything else is "a command". It is never said where something goes or that it is safe. `rm` is "to delete files".
- **A name** is a `SpokenName`: at most three words and 24 letters, Latin letters and digits, and no word that gives an order or an answer, such as "allow", "press" or "go ahead", also when they are written in one, and no "Siri" or "Alexa", who may hear it. What looks like a key, a code or the number of a commit is none either: digits between letters in a long word, or more than four digits by themselves. Anybody can call a folder "press allow", and who hears it cannot see where our words end. What does not pass is left out, and the sentence is right without it. A home folder is no project.

### When it is said

1. What has happened waits 0.8 s, and news about it does not start that anew. Then its sentence is made of what is known by then. What is over by then is not said. A card, which the hub opens by itself, is said at once.
2. Several at one time are one sentence: one alone as it is, two short ones both, of more the most important and "And two more agents need you." or "And three more things."
3. When the sound is ready everything is looked at once more: is it still so, still no time to be quiet, still wanted. If a part of it is over, the rest is made anew.
4. Between two there are 10 s, but for who waits for the user. What has not begun to be said 5 s after it happened is dropped.
5. A card of a session and the word of the list that it waits are one thing and said once, whichever comes first. Two requests of one session are two. A card that is over counts for 5 s more, also one that was not said: the list may be a moment behind the answer.
6. A request that is answered while it is said ends the sentence. Within 2.5 s of a click in the open hub the next card is not said: the user sees it.

**It is silent, and what was missed is never said later,** while the screen is locked, another user is on the screen, the Mac sleeps or has woken in the last 10 s, another program uses the microphone, the user has the hub open on any display, VoiceOver is on, the output is off or at zero, or the voice is muted. That the displays are dark is no reason. Opening the hub, a lock and sleep also end what is being said. A card that has opened by itself is not "the hub is open".

After a new start of the app nothing is said again: what is new is decided once, by `Novelty`, for the light and for the voice.

## How it is built

| Part | Its one job |
| --- | --- |
| `SpokenWords` | What may be said of something: topic, subject, the sentence with names and without, and which name may be said |
| The modules, `Spoken….swift` in each | The sentences, for a module alone knows what is so |
| `NotchShell` (`HubAudience`) | Tells whoever listens all that is new, how it stands, that the hub was opened, and a click in it. It does not know what they do with that |
| `Announcing` | What is said and when, merging, and the reasons to be quiet. Pure, but for the one task that goes through the list (`Announcer`) |
| `MacQuiet` | What the Mac says about being quiet. What a locked screen looks like it takes from `Presence` |
| `App` (`Voice….swift`) | Turning it on and off, the tab, the switches, and the above joined |
| `Speech` | The port: make a sentence ready, say it, start over. It names no program and no model |
| `VoiceProgram` | The port, answered by `notch-voice`: starts it, asks it, judges what it says, ends it |
| `VoiceTalk` | The lines between the two: one JSON object each |
| `notch-voice` (`Sources/Voice`) | Text to sounds to samples to the speaker |
| `VoiceModel` | The file of the model: whether it is there, fetching it, taking it away |
| `COnnxRuntime` | The part of a header of ONNX Runtime that is called |

**From an event to a sentence.** A module gives its `Happening` or `Attention` a `Spoken`. Its sentence is a closure that is asked when it is to be said, so it costs nothing before, and another sentence for the same thing is no change of the `HubSignal`: nothing is drawn for it. `NotchShell.show` opens the card, asks `Novelty` once what is new, lights up by that, and tells its audience. `VoiceAudience` makes `Telling`s of it, `Agenda` keeps them with their times, `SaidSubjects` remembers of whom something was said, and `Announcer` takes the next one: quiet? make it, look once more, say it. What a sentence needs and nobody knows yet is found out by its `gather`, called once: so the Mac is measured for a second when it begins to choke, and only if that is going to be said (`CulpritFinder`).

**Another topic** is a name beside the sentences of its module and a line in `VoiceTopic.all`. One that is missing there is never said, since nobody could turn it off.

### A sentence, step by step

1. `prepare(text)` starts `notch-voice` if it does not run, and sends the text with a fresh id.
2. The program looks at the text: at most 300 signs, no control characters. With its first sentence it maps the model, holds these very bytes against the SHA-256 and makes the network of them; the file is not opened a second time.
3. espeak-ng tells how the words sound. It is given them without their punctuation, which is put back between them afterwards (`Punctuation`), and each sign becomes a number (`Tokens`). Both as `kokoro_onnx` 0.6.1 does it: the model was trained on what comes of that.
4. The network makes 24 000 samples a second. The silence at both ends goes, and the loudest sample is put at 0.8.
5. "Ready", with the length. **`Announcer` decides now whether it may still be said.** One that is not wanted needs no word: the next one takes its place.
6. `play` opens the device, plays and closes it again. On Bluetooth a quarter of a second of silence goes first, for the headphones to wake.
7. After 20 s without anything to make or to say the program ends, and its memory goes back. It ends at once when the hub does. In the last second of that time the hub asks it nothing more and starts a new one: what it was asked would be lost with it.

To cancel, the task that waits is cancelled. While the sound is made the network stops between two steps; in mid-word the sound fades within 20 ms, and the call comes back once it is silent.

### When something goes wrong

- A crash, an answer nobody asked for, or none in time (30 s to make it, 5 s beyond the sound to say it, 2 s to cancel) is the failure of that sentence, `breakdown`. It is never tried again by itself: by then it may no longer be true. The program is ended and a new one started for the next sentence.
- After three in a row, with nothing said to its end in between, nothing more is started (`unusable`) until `reset`. That is also for turning the voice off.
- Another device chosen in the middle ends the sentence: what was meant for headphones is not for the room.
- The settings say so, and after the third failure, or with a model that cannot be used, nothing more is tried before the user clicks "Try Again" or has the model fetched anew.
- A model that is missing or damaged is told as such and counts as no breakdown. `ModelKeeper` takes a file of the right size for the model, without reading it; told that it is damaged, `check` reads it.

### The model

`scripts/make-voice-model.py` makes it of Kokoro's own file. Each weight is kept in 16 bits and turned back into 32 while it is loaded, so the file is half as large and the speech the same. Name, size and SHA-256 stand in `ModelFile`, and the script refuses to write anything else.

`ModelKeeper` fetches it to `~/Library/Application Support/NotchHub/voice/`, a folder with nothing else in it. The address is the one in the Info.plist (`NotchVoiceSource`, from `scripts/updates.conf`), https alone, and no other: a redirection is an error. What comes goes into a file beside the place, never more of it than the model has, and is moved there in one step once its size and SHA-256 are right. `scripts/release.sh` looks whether it lies at that address before a version is given out ([release.md](release.md)). Broken off, it begins anew the next time.

### In the app

`Contents/Helpers/notch-voice`, its two libraries in `Contents/Frameworks`, the voice and the English part of espeak's data in `Contents/Resources/voice`, the licences in `Contents/Resources`. The libraries are opened at run time by their full path, so the package builds and its tests run on a Mac without them. None of this is in git. To have the voice in a build:

```bash
scripts/voice-parts.sh <site-packages folder of a Python with kokoro_onnx 0.6.1> <voices-v1.0.bin>
```

lays them out in `voice-parts`, each held against its SHA-256. Without that folder the app is built without the voice and says so; the app to give away is then not built at all. For the tests that speak, `python3 -I scripts/make-voice-model.py <kokoro-v1.0.onnx> voice-parts` puts the model there as well.

## Performance

On an M5, 2027-01-01, quiet, with the program from a signed release build:

| | |
| --- | --- |
| From nothing to "ready", 1 s of speech | 0.6 s (1.0 to 1.6 s the first time after the app was built: macOS looks at the signature) |
| The next ones | 0.6 s for 2.6 s of speech, 1.0 s for 5 s |
| Processor | 1.3 s with the start, then about 0.3 s for each second of speech, on 4 threads |
| Memory | 430 MB at most while the model is loaded and for a short sentence, 460 MB for 5 s of speech, 530 MB for 7 s, 760 MB for one of 300 signs; all of it back 20 s after the last |
| The app | 36 MB more on the disk, 11 MB more in the image |

macOS keeps large pieces of memory that a program gives back, for the next time it asks. Of loading the model 240 MB stayed so for as long as the program ran, so the hub starts it with `MallocLargeCache=0`. That is no documented name: a macOS that does not know it lets the program be as large as before, and nothing else changes. The weights are laid out for the processor on all threads (`session.prepack.enable_parallel`), which makes up for the time. Tried as well, with the same samples but no gain: no arena (more at the peak, and slower), no memory pattern, an arena that shrinks after each sentence. Not taken, for the samples are others: 2 threads, and a graph that is not optimized, which would need 370 MB for 5 s of speech. 6 threads are a seventh faster for an eighth more of the processor.

So short sentences are better, and two said one after the other cost one start.

**While the voice is off** the shell has nobody to tell, no sentence is made, no notice is listened to and no timer runs; of the model only the size is asked, once the tab is opened. **While it is on** and nothing happens it is the same but for four notices of macOS (sleep, waking, another user, the lock). An event costs one timer, two looks at the reasons to be quiet and one sentence. The microphone and the output are asked only then, or when the user looks at the tab: about 10 ms, and 70 the first time, never on the main thread. 30 sessions of which 20 change twice a second cost the same with the voice on and off, within a tenth of a percent of a core, and after hours of events nothing more is kept than after one.

## Security

- **ONNX Runtime is built to tell Microsoft how it is used**, and is on by default. It is switched off before the library is opened (`ORT_DISABLE_TELEMETRY`) and once more by its own function.
- Beyond that the program gives up, before it loads anything, the right to reach a network, to write a file and to start another program (`Confinement`). macOS holds it to that, whatever a library or a spoiled model would have it do. Should macOS not take the rules, the program does not go on. The function for it, `sandbox_init`, is marked as deprecated by Apple, with no other for a program that is no app.
- The model is data from a server and is believed for its SHA-256 alone, which is checked when it comes and again each time it is loaded.
- The hub starts only its own program, by its full path, without a shell and without its environment. The text goes over a pipe, never on the command line. Nobody writes it down, in no log and no file.
- Signed with a certificate of our own instead of a team of Apple's, the program needs the entitlement `disable-library-validation` to load its libraries; it has that one alone. With an Apple certificate it goes without.

- **The sentences have no text of anybody else,** see above: what is said to a room cannot be taken back, and nobody can check it by looking twice.
- The microphone is never opened. Which programs record is asked of Core Audio (`kAudioProcessPropertyIsRunningInput`), which needs no permission. It is asked by program and not by device, for a headset that only plays counts as recording too. What listens for "Siri" is left out.
- The settings keep switches only. What was said is kept nowhere.

## Licences

The hub is under the GPL 3, and so is espeak-ng (version 3 or later), whose source is at [its tag 1.52.0](https://github.com/espeak-ng/espeak-ng/tree/1.52.0). ONNX Runtime is under the MIT licence, Kokoro under Apache 2.0. Their texts lie in the app, and `Voice.txt` beside them says what was changed.

## Tests

`swift test --filter 'SpokenWordsTests|AnnouncingTests|MacQuietTests|AppVoiceTests|SpokenPhrasesTests'` for what is said and when, with time in the hand of the test. `NOTCH_PHRASES=<folder> swift test --filter SpokenPhrasesTests` writes all sentences down with their sounds, `NOTCH_PICTURES=<folder> swift test --filter VoiceDeskTests` draws the tab in each state.

`swift test --filter 'VoiceTests|VoiceProgramTests|VoiceModelTests'` for the rest. None of them makes a sound. Those that need the libraries or the model are skipped without them. 36 sentences are held against the sounds that `kokoro_onnx` gives for them, and one against its loudness; compared by hand, eight sentences had the same samples to the last bit. With `NOTCH_VOICE_DEVICE=1` the real device is opened too, and given silence.

## Known gaps

- English only. A Cyrillic word is spelled out as "Cyrillic letter" and a number, so a name in another alphabet is left out.
- Some words sound odd: "nginx" as "engine x" with the stress elsewhere, and a time such as "17:30" has a pause at the colon, so times are written "5 30 PM" for the voice.
- `git commit -m "…"` has quotes, so it is "a command", as most commits of an agent are.
- Of a request that waits behind another card only that its session needs the user is said.
- The reasons to be quiet in the settings are those of the last look, and do not change while one looks.
- Not tried: what macOS says of the microphone while it listens for "Siri", and a locked screen or another user with the real notices.
- Not tried: a real change of the device in the middle, and Bluetooth headphones.
- The program would need a new build of ONNX Runtime without the part that tells of its use to be rid of it altogether.

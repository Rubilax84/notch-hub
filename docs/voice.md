# The voice

## What it does

The hub is to say aloud, in a natural woman's voice, who waits for the user, what has ended and what has failed: [roadmap.md](roadmap.md), 31. This document tells of what is built so far: a sentence in English becomes speech on this Mac and is played. **Nothing in the app uses it yet.** What is said and when, when to be silent, and the settings come next.

- The voice is `af_heart` of [Kokoro 82M](https://huggingface.co/hexgrad/Kokoro-82M) v1.0. Nothing leaves the Mac.
- The app carries the programs and the voice, and not the model: 164 MB, fetched only by whoever turns the voice on.
- Apple silicon only, as the app that others get.

## How it is built

| Part | Its one job |
| --- | --- |
| `Speech` | The port: make a sentence ready, say it, start over. It names no program and no model |
| `VoiceProgram` | The port, answered by `notch-voice`: starts it, asks it, judges what it says, ends it |
| `VoiceTalk` | The lines between the two: one JSON object each |
| `notch-voice` (`Sources/Voice`) | Text to sounds to samples to the speaker |
| `VoiceModel` | The file of the model: whether it is there, fetching it, taking it away |
| `COnnxRuntime` | The part of a header of ONNX Runtime that is called |

### A sentence, step by step

1. `prepare(text)` starts `notch-voice` if it does not run, and sends the text with a fresh id.
2. The program looks at the text: at most 300 signs, no control characters. With its first sentence it maps the model, holds these very bytes against the SHA-256 and makes the network of them; the file is not opened a second time.
3. espeak-ng tells how the words sound. It is given them without their punctuation, which is put back between them afterwards (`Punctuation`), and each sign becomes a number (`Tokens`). Both as `kokoro_onnx` 0.6.1 does it: the model was trained on what comes of that.
4. The network makes 24 000 samples a second. The silence at both ends goes, and the loudest sample is put at 0.8.
5. "Ready", with the length. **Whoever asked decides now whether it may still be said.** One that is not wanted needs no word: the next one takes its place.
6. `play` opens the device, plays and closes it again. On Bluetooth a quarter of a second of silence goes first, for the headphones to wake.
7. After 20 s without anything to make or to say the program ends, and its memory goes back. It ends at once when the hub does.

To cancel, the task that waits is cancelled. While the sound is made the network stops between two steps; in mid-word the sound fades within 20 ms, and the call comes back once it is silent.

### When something goes wrong

- A crash, an answer nobody asked for, or none in time (30 s to make it, 5 s beyond the sound to say it, 2 s to cancel) is the failure of that sentence, `breakdown`. It is never tried again by itself: by then it may no longer be true. The program is ended and a new one started for the next sentence.
- After three in a row, with nothing said to its end in between, nothing more is started (`unusable`) until `reset`. That is also for turning the voice off.
- Another device chosen in the middle ends the sentence: what was meant for headphones is not for the room.
- A model that is missing or damaged is told as such and counts as no breakdown. `ModelKeeper` takes a file of the right size for the model, without reading it; told that it is damaged, `check` reads it.

### The model

`scripts/make-voice-model.py` makes it of Kokoro's own file. Each weight is kept in 16 bits and turned back into 32 while it is loaded, so the file is half as large and the speech the same. Name, size and SHA-256 stand in `ModelFile`, and the script refuses to write anything else.

`ModelKeeper` fetches it to `~/Library/Application Support/NotchHub/voice/`, a folder with nothing else in it. The address is the one in the Info.plist (`NotchVoiceSource`, from `scripts/updates.conf`), https alone, and no other: a redirection is an error. What comes goes into a file beside the place, never more of it than the model has, and is moved there in one step once its size and SHA-256 are right. Broken off, it begins anew the next time.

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
| Memory | 590 MB for a short sentence, 670 MB for 5 s of speech, 910 MB for one of 300 signs; all of it back 20 s after the last |
| The app | 36 MB more on the disk, 11 MB more in the image |

So short sentences are better, and two said one after the other cost one start. While the voice is off nothing runs, and of the model only the size is asked. Nothing here is done on the main thread.

## Security

- **ONNX Runtime is built to tell Microsoft how it is used**, and is on by default. It is switched off before the library is opened (`ORT_DISABLE_TELEMETRY`) and once more by its own function.
- Beyond that the program gives up, before it loads anything, the right to reach a network, to write a file and to start another program (`Confinement`). macOS holds it to that, whatever a library or a spoiled model would have it do. Should macOS not take the rules, the program does not go on. The function for it, `sandbox_init`, is marked as deprecated by Apple, with no other for a program that is no app.
- The model is data from a server and is believed for its SHA-256 alone, which is checked when it comes and again each time it is loaded.
- The hub starts only its own program, by its full path, without a shell and without its environment. The text goes over a pipe, never on the command line. Nobody writes it down, in no log and no file.
- Signed with a certificate of our own instead of a team of Apple's, the program needs the entitlement `disable-library-validation` to load its libraries; it has that one alone. With an Apple certificate it goes without.

## Licences

The hub is under the GPL 3, and so is espeak-ng (version 3 or later), whose source is at [its tag 1.52.0](https://github.com/espeak-ng/espeak-ng/tree/1.52.0). ONNX Runtime is under the MIT licence, Kokoro under Apache 2.0. Their texts lie in the app, and `Voice.txt` beside them says what was changed.

## Tests

`swift test --filter 'VoiceTests|VoiceProgramTests|VoiceModelTests'`. None of them makes a sound. Those that need the libraries or the model are skipped without them. 36 sentences are held against the sounds that `kokoro_onnx` gives for them, and one against its loudness; compared by hand, eight sentences had the same samples to the last bit. With `NOTCH_VOICE_DEVICE=1` the real device is opened too, and given silence.

## Known gaps

- The model is not on the server yet.
- English only. A Cyrillic word is spelled out as "Cyrillic letter" and a number, so names in other alphabets have to be left out by whoever makes the sentence.
- Some words sound odd: "nginx" as "engine x" with the stress elsewhere, and a time such as "17:30" has a pause at the colon.
- Not tried: a real change of the device in the middle, and Bluetooth headphones.
- The program would need a new build of ONNX Runtime without the part that tells of its use to be rid of it altogether.

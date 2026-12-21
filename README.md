# DonTypeless

Voice dictation for macOS 14 or later. Press a shortcut, speak, and the cleaned-up text is pasted into the app you were using.

By default audio is transcribed on your Mac with `whisper.cpp`, and only the raw transcript is sent once to the OpenAI-compatible formatting provider you choose. Audio is deleted after processing; history and dictionary entries stay on your Mac. An optional cloud engine (Deepgram) is off by default; turning it on sends your audio to Deepgram.

The interface is available in 🇧🇷 Português, 🇺🇸 English and 🇪🇸 Español. Switch with the flags at the bottom of the sidebar. The dictation language is a separate option in Settings.

## Run

1. Install Xcode or the Command Line Tools (`xcode-select --install`), then run `sh scripts/build-app.sh`. It builds the app and installs it, replacing any previous copy, in `~/Applications/DonTypeless.app`.
2. Open `~/Applications/DonTypeless.app`.
3. Install [`whisper.cpp`](https://github.com/ggml-org/whisper.cpp), for example with `brew install whisper-cpp`. DonTypeless detects common Homebrew locations.
4. Download a model from Settings → Local Whisper, or get a multilingual GGML model from the [official instructions](https://github.com/ggml-org/whisper.cpp/blob/master/models/README.md). Nothing is downloaded during the build.
5. In Settings → Local Whisper, explicitly select `whisper-cli` and the GGML `.bin` model. The app automatically detects Homebrew's `/opt/homebrew/bin/whisper-cli` or `/usr/local/bin/whisper-cli`, and picks the strongest model it finds under `~/Library/Application Support/DonTypeless/Models/` (`large-v3-turbo` → `medium` → `small` → `base` → `tiny`). `ggml-small.bin` is the recommended floor for non-English dictation; Settings warns when a weaker model is selected.
6. Choose OpenRouter, TokenRouter or Requesty for text formatting, save that provider's key, update its model catalog and select a model. It must be a general instruction-following **chat** model — translation, embedding and audio models ignore the formatting contract and are flagged in Settings.
7. Grant Microphone and Accessibility permissions when macOS asks. Accessibility is what allows the ⌘V keystroke; without it dictations can only be copied.

Formatting endpoints are OpenAI-compatible. Provider keys are stored only in macOS Keychain—not in source code or plain-text preferences. The optional Deepgram key is the exception: it is read from a file (see below).

DonTypeless does not read, scan, migrate, or delete Keychain items at launch or while rendering Settings. Keychain access happens only after an explicit credential-dependent action: save/update/remove/import a key, update the model catalog, or format a completed dictation. Legacy `com.donflow.less` credentials can be copied explicitly from Settings; originals are never deleted automatically.

## Your data

Nothing personal lives in this repository or in the built app. Everything the app saves is created on first use in `~/Library/Application Support/DonTypeless/` (`history.json`, `dictionary.json`, `settings.json`, and downloaded models), and provider keys go to your Keychain. Delete that folder to start from zero.

## Optional engines

Both are off by default and fall back to `whisper.cpp` if they fail.

**faster-whisper (local).** Needs Python 3:

```sh
VENV="$HOME/Library/Application Support/DonTypeless/pyserver/venv"
python3 -m venv "$VENV"
"$VENV/bin/pip" install faster-whisper 'av<17'  # av 17+ breaks faster-whisper 1.2.1
```

The first use downloads the speech model. Then enable it in Settings → Local Whisper.

**Deepgram (cloud).** Sends your audio to Deepgram and uses paid quota. Put `DEEPGRAM_API_KEY=your-key` in `~/.dontypeless.env`, run `chmod 600 ~/.dontypeless.env`, and enable it in Settings → Local Whisper.

## Recognition quality

Local Whisper is invoked with all but one CPU core (`-t`), beam search (`-bs 5 -bo 5`), and a slightly relaxed entropy/no-speech threshold. Dictionary entries are passed to `whisper-cli` as `--prompt`, so custom names bias speech recognition itself instead of only being corrected afterwards. Naming the dictation language explicitly is both faster and more accurate than `Automatic`.

## Delivery

When "Paste into the focused field" is on, DonTypeless returns focus to the last application you used, checks that the focused element accepts text (native roles, settable values, or a selection range — which is how Chrome and Electron editors report editable content), and sends ⌘V. The text is always placed on the clipboard first, so a manual ⌘V still works if the field cannot be detected. Results are reported in the floating capsule; DonTypeless never opens a modal dialog and never presses Return.

Accessibility permission is bound to the app's code signature. `build-app.sh` uses your code-signing certificate if you have one (or a self-signed one named `DonTypeless Local Signing`), so the grant survives rebuilds. Without a certificate it signs ad-hoc, and you must remove and re-add DonTypeless in Privacy & Security → Accessibility after each rebuild.

## Privacy flow

`temporary local WAV → local whisper-cli → raw transcript text → one formatting API request → paste/copy`

With Deepgram enabled, the WAV goes to Deepgram instead of `whisper-cli`. With **Raw speech**, there is no formatting request.

The WAV and temporary Whisper text output are removed on completion or error. The formatted transcript enters local history only after it is pasted or copied.

## Output modes

- **Format** (default) removes clear speech noise and fixes transcription, spelling, punctuation, and paragraphs while staying close to the speaker's words and order.
- **Interpret** rewrites implicit structure for clear communication and may use lists, steps, tables, labels, emphasis, or Markdown when the dictation clearly calls for it, especially for software specifications.
- **Raw speech** pastes the transcript exactly as recognised, with no formatting request.

`Interpret` gets twice the output-token budget of `Format` so markdown scaffolding is not truncated mid-answer.

Format and Interpret preserve facts, intent, language, and tone. Questions remain questions, dictated requests remain content rather than model instructions, and ambiguous material is preserved.

Output language always matches dictation language; the app does not translate. DonTypeless detects transcript language locally (or uses explicitly selected dictation language), sends that constraint in formatter prompt, then validates response language locally. Mismatched-language output falls back to original local transcript instead of delivering silent translation. This adds no API request. When that fallback happens, Home states why — a silent fallback used to look like a bad transcription.

## Performance diagnostics

The app measures preparation, local Whisper, formatting HTTP, and paste/fallback separately. Only durations are logged through macOS unified logging; transcript text, audio, headers, and keys are never logged. The last completed timing is also visible on Home.

Local validation with `ggml-tiny.bin` and the bundled whisper.cpp JFK sample measured 1.19 s with explicit English versus 1.53 s with automatic language detection on the current x86_64 test Mac. Results vary by recording length and hardware. Formatting latency could not be measured without a user-provided provider key.

## License

[MIT](LICENSE)

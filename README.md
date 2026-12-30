# Smudge

**Type fast and messy on your Mac. Smudge fixes it the way your phone's swipe keyboard does.**

```
i wll type on teh keybord   →   I will type on the keyboard
depends om it               →   depends on it
becausr im late             →   because I'm late
WHy is that/                →   Why is that?
```

A swipe keyboard never asks which exact keys you touched. It looks at the whole path and picks the word that fits best.
Smudge does the same with ordinary typing, in almost any app, each time you press space or return.

It lives in the menu bar and runs entirely on your Mac.

## Set it up with Claude Code

Paste this into [Claude Code](https://claude.com/claude-code):

```text
Set up Smudge on this Mac for me: https://github.com/HarshavardhanNetha/smudge

1. Clone it, read the README, and look through Sources/Smudge. Tell me in a few plain lines what it can see,
   what it saves and where, and whether anything leaves my Mac. Wait for my OK before you build it.
2. Check that `swift --version` is 6.0 or newer. If it isn't, tell me what to install and wait.
3. Run `swift test`, then `./scripts/build-app.sh --install`, and open /Applications/Smudge.app.
4. Tell me to turn on Smudge under System Settings > Privacy & Security > Accessibility. I'll do that part myself.
5. Ask me for the names and unusual words I type a lot, and add them, one per line, to
   "~/Library/Application Support/Smudge/my-words.txt".
6. Ask if I want any shortcuts, such as `omw = on my way`, and add them to my-rules.txt in the same folder.
7. Ask me to type "i wll type on teh keybord" in Notes. If it isn't fixed, help me find out why.
```

## Or do it yourself

You need macOS 14 or later and Swift 6 (Xcode, or its command line tools).

```bash
git clone https://github.com/HarshavardhanNetha/smudge && cd smudge
./scripts/build-app.sh --install
open /Applications/Smudge.app
```

Then turn on Smudge under **System Settings > Privacy & Security > Accessibility**. Turn off the Mac's own autocorrect too
(Keyboard > Text Input > Edit), or the two will argue.

## What it can see, and what it keeps

To fix a word, Smudge has to see the keys you press. So, plainly:

- There is no network code in it. Nothing you type leaves your Mac.
- What you type is held in memory for the current line only, and never written down.
- It saves the words you teach it, and unknown words you've used three times, in `~/Library/Application Support/Smudge/`.
- Its log holds timings and counts, never words.
- macOS hides password fields from it.

## Keep a word exactly as typed

- **Shift+Space** instead of Space leaves that word alone. So do quotes around a single word: `"teh"`.
- **Backspace right after a fix** brings back what you typed, this once. Undo the same word again and it is kept for good.
- **My words…** in the menu lists words that are never changed.
- **My rules…** lists replacements that always happen, such as `i = I` or `omw = on my way`.

## Where it works

- **Most apps:** on. Turn it off for any app from the menu.
- **Terminals:** only inside Claude Code's prompt box, and not on lines starting with `/` or `!`. Shell commands are left alone.
- **Code editors and password managers:** off until you turn them on.

Used daily in Claude Code in iTerm. Other apps have had little testing, so tell me what breaks. English and US-style keyboards only.

## How it decides

Each word is read as noisy finger positions and compared with about 84,000 words:

- how far each key is from the one that was probably meant
- swapped, doubled, missed and stray letters, and missed spaces
- how common the word is, and how well it follows the previous word
- the first letter is trusted most
- shift held too long: `WHy` becomes `Why`, while `PRs` and `IDs` stay
- `/` or `>` typed for `?`: `what say/` at the end of a line becomes `what say?`

See one decision with `swift run -c release smudge-eval . --why imporve we`.

### Your typing profile (optional)

`~/Library/Application Support/Smudge/my-typing.tsv`, read at launch, tells Smudge which words and pairs you use, so typos are
fixed into them. Tab-separated: `w word count`, `p first second count`, and `c cost value` to change a cost. In my own typing this
cut the good words it wrongly changed from 264 to 75, out of about 38,500.

## Measure it

```bash
swift test
swift run -c release smudge-eval <data dir> [--no-apple] [--show] [--tune]
```

`<data dir>` holds the word lists below, two typo lists (`wiki.txt`, `birk.txt`, from
[Roger Mitton's corpora](https://www.dcs.bbk.ac.uk/~ROGER/corpora.html)) and `big.txt` from [norvig.com](https://norvig.com).
It scores Smudge next to Apple's own correction. `scripts/build-lexicon.py` rebuilds the bundled word data.

## Licence

The code is [MIT](LICENSE). The word data in `Sources/SmudgeCore/Resources` is
[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/), because it is built from:

- [SymSpell](https://github.com/wolfgarbe/SymSpell) frequency dictionaries by Wolf Garbe (MIT)
- [FrequencyWords](https://github.com/hermitdave/FrequencyWords) by Hermit Dave (CC BY-SA 4.0), from OpenSubtitles

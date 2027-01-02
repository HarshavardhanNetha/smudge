# Contributing to Smudge

Smudge is early and mostly tested by one person, so small reports help a lot.

## What Smudge is

**Messy words to right words.** You type fast, your fingers miss, and the word you meant comes out. That is the whole job, and
every idea gets held against that line. Smudge stays good by staying small.

### Rules

1. **Think like a swipe.** Ask which word best explains the keys that were hit. Never ask how well someone writes.
2. **When unsure, leave the word alone.** Spoiling a good word is worse than missing a typo.
3. **⌘Z takes a fix back, and no other key changes its meaning.** Backspace once did both jobs and ate people's last letters.
4. **Learn from what people already do** before adding a setting.
5. **What it learned is theirs.** Plain text they can open, read and edit.
6. **Nothing leaves the Mac.** No network code, no analytics.
7. **Never write down what someone types.** Logs hold timings and counts, not words. What it learned is single words with a
   number, after three uses, and the slips someone put right themselves (`kep`, `keep`). No sentences, no order, no times.
8. **Never hold up a key.** Anything asked of another app runs in the background.

### Anti-rules: what we say no to, even when it's done well

- Grammar, tone, style, or rewriting a sentence
- Picking between two real words, unless the words around them settle it ("send it form the"). Never grammar ("skill", "skills") or
  spelling ("favor", "favour")
- Suggesting the next word, or finishing one you haven't typed
- Translating, or pushing one "right" spelling on a language that has many
- Accounts, sync, or a model in the cloud
- Phones and tablets. The swipe keyboard already does this well there. Smudge is for real keyboards
- Becoming the app for everything: clipboard, snippets, dictation

### Two close calls, decided

- **Shortcuts.** `omw = on my way` works because **My rules** is a plain text file of replacements. It stays that way: no editor,
  no templates, nothing built on top.
- **A small AI model on the Mac.** Only for close calls, such as "allied" or "allowed", where the keys can't settle it. It has to
  beat the current scores, run on the Mac, and never slow typing down.

Have a rule or an anti-rule in mind? [Open an issue](https://github.com/HarshavardhanNetha/smudge/issues) and make the case. These
can change, but by talking first. Do the same before writing code that changes what Smudge does; a small bug fix can skip it.
One behaviour per pull request.

(Keeping a product small this way is borrowed from [CapsJump](https://github.com/whysosuresh/capsjump).)

## Tell me about a word it got wrong

[Open an issue](https://github.com/HarshavardhanNetha/smudge/issues) with:

- what you typed, what it became, and what you meant
- the word before it, since that changes the answer
- the app you were in

Issues are public. Leave out names and anything private.

To see why Smudge chose a word:

```bash
swift run -c release smudge-eval . --why imporve we      # the word, then the word before it
```

If only you use the word, put it in **My words…** in the menu instead.

## Change the code

You need macOS 14 or later and Swift 6.

```bash
swift test
./scripts/build-app.sh --install
```

Without an Apple Development certificate, macOS asks for the Accessibility permission again after each rebuild.

| Where | What |
|---|---|
| `Sources/SmudgeCore` | Every decision about words. No access to the screen or the keyboard, so all of it can be tested |
| `Sources/Smudge` | The app: reading keys, putting fixes in, the menu, which apps it works in |
| `Sources/smudge-eval` | Scores a change |
| `scripts` | Build the app and the word lists, and learn from past prompts |
| `docs` | The page at [turntbloke.me/smudge](https://turntbloke.me/smudge/). `engine.js` is a small copy of the decoder, and `scripts/build-demo.py` makes its words |

## Show that it helps

A change to how words are chosen can fix one word and break fifty. Score it before and after, and put both in the pull request:

```bash
mkdir -p /tmp/smudge-data && cd /tmp/smudge-data
curl -Lo wiki.txt https://www.dcs.bbk.ac.uk/~ROGER/wikipedia.dat
curl -Lo birk.txt https://www.dcs.bbk.ac.uk/~ROGER/missp.dat
curl -Lo big.txt  https://norvig.com/big.txt
cd - && swift run -c release smudge-eval /tmp/smudge-data --telugu bundled
```

Watch the last line, good words wrongly changed. If it goes up, say why that is worth it. Add the line that started it to
`Tests/SmudgeCoreTests/ReportedTests.swift`, which holds every mistake ever reported, so none of them comes back.

## Other languages in English letters

Telugu works like this: a list of words with their spellings folded together, and a check of whether an unknown word *looks* Telugu.
Smudge uses both only to leave words alone. Hindi, Tamil and others could work the same way. Start from `scripts/build-telugu.py`
and `Sources/SmudgeCore/Telugu.swift`, and use word data whose licence allows sharing.

## Licence

Code you send is shared under the [MIT licence](LICENSE), and word data under
[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).

# Contributing to Smudge

Smudge is early and mostly tested by one person, so small reports help a lot.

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
| `scripts` | Build the app and the word lists |
| `docs` | The page at [turntbloke.me/smudge](https://turntbloke.me/smudge/) |

## Four rules

1. **Nothing leaves the Mac.** No network code, no analytics.
2. **Never write down what someone types.** Logs hold timings and counts, not words.
3. **Never hold up a key.** Anything asked of another app runs in the background.
4. **When unsure, leave the word alone.** Spoiling a good word is worse than missing a typo.

## Show that it helps

A change to how words are chosen can fix one word and break fifty. Score it before and after, and put both in the pull request:

```bash
mkdir -p /tmp/smudge-data && cd /tmp/smudge-data
curl -Lo wiki.txt https://www.dcs.bbk.ac.uk/~ROGER/wikipedia.dat
curl -Lo birk.txt https://www.dcs.bbk.ac.uk/~ROGER/missp.dat
curl -Lo big.txt  https://norvig.com/big.txt
cd - && swift run -c release smudge-eval /tmp/smudge-data --telugu bundled
```

Watch the last line, good words wrongly changed. If it goes up, say why that is worth it. Add a test with the word that started it.

## Other languages in English letters

Telugu works like this: a list of words with their spellings folded together, and a check of whether an unknown word *looks* Telugu.
Smudge uses both only to leave words alone. Hindi, Tamil and others could work the same way. Start from `scripts/build-telugu.py`
and `Sources/SmudgeCore/Telugu.swift`, and use word data whose licence allows sharing.

## Licence

Code you send is shared under the [MIT licence](LICENSE), and word data under
[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).

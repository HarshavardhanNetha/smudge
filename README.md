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

It lives in the menu bar and runs entirely on your Mac. [See how it decides, with pictures](https://turntbloke.me/smudge/).

## What it isn't

Messy words to right words. That is the whole job. It doesn't check grammar, rewrite sentences, suggest the next word or
translate, and it leaves a real word alone when it fits, even if you meant another. [Why, and what we say no to](CONTRIBUTING.md#what-smudge-is).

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
7. Offer to learn my words from my past Claude Code prompts, and do it only if I say yes. Tell me first: it reads them
   on this Mac, saves only words and counts, and you will see the list of unusual words. Then run
   `python3 scripts/learn-from-prompts.py`, show me the list, and ask which are real words. Words I often mistype look
   just like words I use a lot, so don't decide for me. Run it again with --real "those words", then reopen Smudge.
8. Ask me to type "i wll type on teh keybord" in Notes. If it isn't fixed, help me find out why.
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
- It saves the words and fixes it learned from you, and how often you use each word, in `~/Library/Application Support/Smudge/`.
  Single words with a number, after three uses. Never sentences, word order or times. Delete `my-counts.tsv` to start over.
- It also saves its own misses in `my-misses.tsv`: the slip, the word you meant, and how often (`kep`, `keep`, `2`). Delete it any time.
- Its log holds timings and counts, never words.
- macOS hides password fields from it.

## Keep a word exactly as typed

- **Shift+Space** instead of Space leaves that word alone. So do quotes around a single word: `"teh"`.
- **⌘Z right after a fix** brings back what you typed, and it stays. Do that twice and the word is kept for good. Any other time ⌘Z
  belongs to the app.
- **Backspace** is just backspace. It deletes what is on the screen, one character at a time, fix or no fix.
- **My words…** in the menu lists words that are never changed.
- **My rules…** lists replacements that always happen, such as `i = I` or `omw = on my way`.

It also learns as you type. A word it doesn't know, used three times, joins your words, and from then on slips are fixed into it.
The words you use most win close calls, and old ones fade as new ones take over. A word counts only once you've typed the next one,
so a slip you go back and fix teaches it nothing. Nothing is learned in a terminal outside Claude Code's prompt.

It learns from your own corrections too. Put the same slip right by hand twice and it becomes a rule. Fix a kept word by hand and
it comes off your list.

## Where it works

- **Most apps:** on. Turn it off for any app from the menu.
- **Browsers:** only inside web pages. The address bar is left alone.
- **Terminals:** only inside Claude Code's prompt box, and not on lines starting with `/` or `!`. Shell commands are left alone.
- **Code editors and password managers:** off until you turn them on.

Used daily in Claude Code in iTerm. Other apps have had little testing, so tell me what breaks. US-style keyboards only.

## Telugu in English letters

`nenu ippudu vastunna` stays as you typed it, and a slip in an English word on the same line is still fixed:
`nenu meetign ki vastunna` becomes `nenu meeting ki vastunna`. Smudge never fixes a slip *in* a Telugu word, because people
spell the same word in many ways. On chat sentences kept out of the word list it changes 0.6% of words, against 26% before
and 17% for Apple's autocorrect.
A word it still gets wrong can go in **My words…**.

## How it decides

Each word is read as noisy finger positions and compared with about 84,000 words:

- how far each key is from the one that was probably meant
- swapped, doubled, missed and stray letters, and missed spaces
- how common the word is, and how well it follows the previous word
- once you finish the next word, it looks back: `send it form the` becomes `send it from the`. ⌘Z takes that back too
- a very rare word gives way to a common one right beside it: `kep` becomes `keep`
- about 1,100 words from code and commands, such as `smtp`, `django` and `kwargs`, are left alone, and a slip becomes one only when it is very close
- the first letter is trusted most
- shift held too long: `WHy` becomes `Why`, while `PRs` and `IDs` stay
- `/` or `>` typed for `?`: `what say/` at the end of a line becomes `what say?`

See one decision with `swift run -c release smudge-eval . --why imporve we`.

### Your typing profile (optional)

If you use Claude Code, `python3 scripts/learn-from-prompts.py` makes one from your past prompts. It lists the unusual words first
and saves nothing until you say which are real.

`~/Library/Application Support/Smudge/my-typing.tsv`, read at launch, tells Smudge which words and pairs you use, so typos are
fixed into them. Tab-separated: `w word count`, `p first second count`, and `c cost value` to change a cost. In my own typing this
cut the good words it wrongly changed from 264 to 75, out of about 38,500.

## Next to Apple's autocorrect

Both got exactly the same words. Share turned into the right word:

| | Smudge | Apple |
|---|---|---|
| Common misspellings, from Wikipedia (1,637) | 82.3% | 79.7% |
| Very bad spelling, from the Birkbeck list (4,000) | 41.1% | 33.7% |
| One slip in a word, made by a program (4,000) | 85.8% | 77.0% |
| Two slips in a word, made by a program (4,000) | 81.8% | 62.4% |
| Good words wrongly changed, lower is better (10,000) | 0.4% | 0.4% |

So: about even on common misspellings and on leaving good words alone, and ahead when typing gets messy. Two cautions. The program
that makes the slips copies fast typing, not yours. And Apple's answers come from its spell checker (`NSSpellChecker`), which may
not match what autocorrect does as you type. Measured on macOS 27 without a typing profile.

## Measure it

```bash
swift test
swift run -c release smudge-eval <data dir> [--show] [--tune]
swift run -c release smudge-eval <data dir> --telugu bundled --apple    # the table above, takes a few minutes
```

`<data dir>` holds the word lists below, two typo lists (`wiki.txt`, `birk.txt`, from
[Roger Mitton's corpora](https://www.dcs.bbk.ac.uk/~ROGER/corpora.html)) and `big.txt` from [norvig.com](https://norvig.com).
`scripts/build-lexicon.py`, `scripts/build-tech.py` and `scripts/build-telugu.py` rebuild the bundled word data;
add `--telugu bundled` to score with Telugu on.

Smudge keeps a list of the slips you put right by hand. See which ones it would get right now:

```bash
swift run -c release smudge-eval . --misses
```

## Contributing

Words it got wrong are the most useful thing you can send. See [CONTRIBUTING.md](CONTRIBUTING.md).

## Licence

The code is [MIT](LICENSE). The word data in `Sources/SmudgeCore/Resources` is
[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/), because it is built from:

- [SymSpell](https://github.com/wolfgarbe/SymSpell) frequency dictionaries by Wolf Garbe (MIT)
- [FrequencyWords](https://github.com/hermitdave/FrequencyWords) by Hermit Dave (CC BY-SA 4.0), from OpenSubtitles
- [Dakshina](https://github.com/google-research-datasets/dakshina) by Google Research (CC BY-SA 4.0), for Telugu spellings
- [Stack Overflow](https://stackoverflow.com/tags) tags (CC BY-SA 4.0), for words from code
- [tenglish-collo](https://huggingface.co/datasets/sril32996/tenglish-collo) by sril32996 (MIT), for everyday Telugu

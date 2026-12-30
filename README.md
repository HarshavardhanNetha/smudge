# Smudge

Type fast and messy on a normal Mac keyboard; words are fixed the way a phone swipe keyboard fixes them.
Runs in the menu bar, entirely on your Mac: no network code, no log of what you type.

When a word ends (space or return), the keys you hit are read as noisy finger positions and matched against 84,000 words:

- how far each key is from the one that was probably meant, and keys your finger passed over but didn't press
- swapped letters, doubled letters, brushed neighbours (likelier when two keys land within 35 ms), missed spaces
- how common the word is, and how well it follows the previous word
- the first letter is trusted most
- shift held too long: `WHy` becomes `Why`, while `PRs` and `IDs` stay
- `/` or `>` typed for `?`: `what say/` at the end of a line becomes `what say?`

It leaves alone: real words, words with digits/symbols/inner capitals, paths, flags, acronyms, most names, password fields.

## Keep a word exactly as typed

- **Shift+Space** instead of Space leaves that word alone. So do quotes around a single word: `"teh"`.
- **Backspace right after a fix** brings back what you typed, this once. Undo the same word again and it is kept for good.
- *My words…* in the menu lists words that are never changed. An unknown word typed three times is added by itself.
- *My rules…* lists fixed replacements such as `i = I` or `omw = on my way`.

## Your typing profile

`~/Library/Application Support/Smudge/my-typing.tsv`, read at launch, tells Smudge which words and pairs you use, so that
typos are fixed into them. Tab-separated: `w word count`, `p first second count`, and `c cost value` to change a cost.
It is personal: keep it out of this repo.

## Where it works

- **Terminals:** only while the cursor is in Claude Code's `❯` prompt box; lines starting with `/` or `!` are left alone.
- **Code editors and password managers:** off until you turn them on from the menu.

## Build

    ./scripts/build-app.sh --install    # then allow Smudge under Privacy & Security > Accessibility
    swift test
    open -n -W --stdout /tmp/out.txt /Applications/Smudge.app --args --self-test   # real key events; quit Smudge first

## Measure

    swift run -c release smudge-eval . --why imporve we      # how one word was decided
    swift run -c release smudge-eval <data dir> [--no-apple] [--show] [--tune]

`<data dir>` holds `uni.txt`, `bi.txt` (SymSpell dictionaries, MIT), `subs.txt` (FrequencyWords en_50k, CC BY-SA 4.0),
`wiki.txt` and `birk.txt` (Birkbeck/Wikipedia typo lists) and `big.txt` (norvig.com). `scripts/build-lexicon.py`
turns the first three into the bundled word data. That data is partly CC BY-SA: keep the credit if you share the app.

#!/usr/bin/env python3
"""Make a typing profile from your past Claude Code prompts, so Smudge knows your words from day one.

  learn-from-prompts.py                        look only: list the unusual words you use a lot
  learn-from-prompts.py --real "foo bar baz"   save the profile, with these words counted as real

A slip you make often looks just like a word you use often, so the list needs a human eye before anything is saved.
Reads ~/.claude/history.jsonl. Works on this Mac only and keeps no copy of the prompts. Saves words and word pairs with
their counts in ~/Library/Application Support/Smudge/my-typing.tsv. Restart Smudge to use it.
"""
import argparse, collections, json, os, re, subprocess, sys, tempfile, time
home = os.path.expanduser("~"); repo = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
a.add_argument("--real", help="words from the list that are real, separated by spaces")
a.add_argument("--replace", action="store_true", help="replace a profile that is already there (the old one is kept beside it)")
a.add_argument("--history", default=f"{home}/.claude/history.jsonl")
a.add_argument("--out", default=f"{home}/Library/Application Support/Smudge/my-typing.tsv")
a = a.parse_args()

if not os.path.exists(a.history): sys.exit("No Claude Code prompts found on this Mac, so there is nothing to learn from.")
if a.real is not None and os.path.exists(a.out) and not a.replace:
    sys.exit("There is already a typing profile. Add --replace to make a new one; the old one is kept beside it.")

rows, seen = [], set()                       # (word before, word)
for line in open(a.history, encoding="utf-8"):
    try: text = json.loads(line).get("display") or ""
    except ValueError: continue
    text = re.sub(r"\[(Pasted text|Image|\.\.\.Truncated)[^\]]*\]", " \n ", text)
    # Commands, code and very long prompts are mostly not typing.
    if text.lstrip()[:1] in "/!#" or "```" in text or len(text.split()) > 150 or text in seen: continue
    seen.add(text)
    for part in text.split("\n"):
        before = ""
        for chunk in part.split():
            word = chunk.lstrip("([\"'“‘").rstrip(".,!?;:)]\"'”’…")
            if re.fullmatch(r"[A-Za-z][A-Za-z']+", word) and not (word.isupper() and len(word) > 1): rows.append((before, word))
            before = "" if chunk[-1] in ".!?:" else re.sub(r"[^A-Za-z']", "", word)
if not rows: sys.exit("Found no typed prompts to learn from.")

with tempfile.TemporaryDirectory() as tmp:   # gone when this block ends
    with open(f"{tmp}/pairs.tsv", "w") as f: f.writelines(f"{p}\t{w}\n" for p, w in rows)
    build = subprocess.run(["swift", "build", "-c", "release", "--product", "smudge-eval"], cwd=repo, capture_output=True, text=True)
    if build.returncode: sys.exit(build.stdout + build.stderr)
    out = subprocess.run([f"{repo}/.build/release/smudge-eval", ".", "--telugu", "bundled", "--pairs", f"{tmp}/pairs.tsv"],
                         capture_output=True, text=True, check=True).stdout
read = [l.split("\t") for l in out.rstrip("\n").split("\n")]          # before, typed, fix, known

odd, becomes = collections.Counter(), {}
for _, w, fix, known in read:
    if known == "0": odd[w.lower()] += 1; becomes.setdefault(w.lower(), fix)
often = [(w, n) for w, n in odd.most_common() if n >= 3]
if a.real is None:
    print(f"Read {len(seen)} prompts, {len(rows)} words. Used 3 times or more, and not in Smudge's word list:\n")
    for w, n in often: print(f"{n:5}  {w}" + (f"  (would become {becomes[w]})" if becomes[w] else ""))
    print('\nNothing is saved yet. Pick the ones that are real words or names, then run this again with --real "word word".')
    sys.exit()

real = set(a.real.lower().split()); often = {w for w, _ in often}
words, pairs, last = collections.Counter(), collections.Counter(), None
for before, w, fix, known in read:
    low = w.lower()
    if known == "1" and not fix or low in real: meant = low
    elif fix and low not in often: meant = fix.lower()                # a one-off slip counts for the word that was meant
    else: meant = None                                                # often used but not confirmed: count nothing
    if meant is None or " " in meant: last = None; continue
    words[meant] += 1
    if last and before and last[0] == before.lower(): pairs[(last[1], meant)] += 1
    last = (low, meant)
os.makedirs(os.path.dirname(a.out), exist_ok=True)
if os.path.exists(a.out): os.replace(a.out, f"{a.out}.{time.strftime('%Y%m%d-%H%M%S')}.old")
with open(a.out, "w") as f:
    f.writelines(f"w\t{w}\t{n}\n" for w, n in words.most_common())
    f.writelines(f"p\t{x}\t{y}\t{n}\n" for (x, y), n in pairs.most_common() if n >= 2)
print(f"Saved {len(words)} words and {sum(n >= 2 for n in pairs.values())} word pairs. Restart Smudge to use them.")

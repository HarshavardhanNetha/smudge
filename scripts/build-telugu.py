#!/usr/bin/env python3
"""Build telugu.tsv (word, -ln P): Telugu as people type it in English letters, with spellings folded together.

usage: build-telugu.py <dir> <output dir> [--hold-out]
<dir> holds lexicon.tsv (native, spelling, votes: Dakshina's three te.translit.sampled files joined), aligned.tsv
(te.romanized.rejoined.aligned.cased_nopunct.tsv), subs.txt (FrequencyWords te_full.txt) and chat.txt (the Telugu
column of tenglish-collo, one sentence a line). --hold-out leaves the last 30% of the sentences out, for testing.
"""
import collections, math, os, re, sys
src, out = sys.argv[1], sys.argv[2]
part = 0.7 if "--hold-out" in sys.argv else 1.0

def fold(w):
    """Must match Telugu.fold in Telugu.swift."""
    w = w.lower().replace("w", "v").replace("z", "j")
    for a, b in (r"aa+", "a"), (r"ee+|ii+", "i"), (r"oo+|uu+", "u"), (r"([tdbgkpcj])h", r"\1"), (r"sh", "s"), (r"([^aeiou])\1+", r"\1"):
        w = re.sub(a, b, w)
    return w

english = {l.split("\t")[0] for l in open(os.path.join(os.path.dirname(__file__), "../Sources/SmudgeCore/Resources/lexicon.tsv"))}
lines = lambda name: [l.rstrip("\n") for l in open(f"{src}/{name}", encoding="utf-8")]
WORD = re.compile(r"[a-z]{2,24}")
def telugu(native, spelling):
    # Telugu words end in a vowel or "m". One that ends in a bare consonant is English written in Telugu letters.
    return not native.endswith("\u0c4d") and WORD.fullmatch(spelling)

said = collections.Counter()
for l in lines("subs.txt"):
    p = l.split()
    if len(p) == 2: said[p[0]] += int(p[1])
spelt = collections.defaultdict(list)
for l in lines("lexicon.tsv"):
    native, spelling, votes = l.split("\t"); spelt[native].append((spelling, int(votes)))
def share(d):
    t = sum(d.values()); return {k: v / t for k, v in d.items()}

films, wiki, chat = collections.Counter(), collections.Counter(), collections.Counter()
for native, ways in spelt.items():
    votes = sum(v for _, v in ways)
    for spelling, v in ways:
        if telugu(native, spelling): films[fold(spelling)] += (said[native] + 0.1) * v / votes
known = set(films)
rows = [l.split("\t") for l in lines("aligned.tsv")]
for r in rows[:int(len(rows) * part)]:
    if len(r) == 2 and r[0] != "</s>" and telugu(r[0], r[1].lower()): wiki[fold(r[1])] += 1
talk = lines("chat.txt")
for l in talk[:int(len(talk) * part)]:
    for w in re.findall(r"[a-z]+", l.lower()):
        # Chat mixes both languages: an English word counts as Telugu only if it is a Telugu one too.
        if WORD.fullmatch(w) and (w not in english or fold(w) in known): chat[fold(w)] += 1
films, wiki, chat = share(films), share(wiki), share(chat)
p = {w: 0.6 * chat.get(w, 0) + 0.2 * films.get(w, 0) + 0.2 * wiki.get(w, 0) for w in {*films, *wiki, *chat}}
p = {w: v for w, v in p.items() if v >= 5e-7 and re.search("[aeiou]", w)}      # "nd" is a slip or an abbreviation
total = sum(p.values())
with open(f"{out}/telugu.tsv", "w") as f:
    for w, v in sorted(p.items(), key=lambda x: (-x[1], x[0])): f.write(f"{w}\t{-math.log(v / total):.1f}\n")
print(len(p), "words")

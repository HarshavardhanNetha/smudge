#!/usr/bin/env python3
"""Write docs/words.js: the commonest words from the bundled lists, for the try-it box on the page. usage: build-demo.py"""
import os
here = os.path.dirname(os.path.abspath(__file__)); res = f"{here}/../Sources/SmudgeCore/Resources"
RUDE = ("fuck", "shit", "bitch", "cunt", "nigg", "fag", "whore", "slut", "porn", "rape", "dick", "cock", "pussy", "penis", "vagina", "sex", "asshole", "bastard")
def top(name, n):
    out = []                                  # everyday software words sit just past the commonest ones
    for line in open(f"{res}/{name}.tsv"):
        w, c = line.rstrip("\n").split("\t")
        if not any(r in w for r in RUDE): out.append(f"{w} {float(c):.1f}")
        if len(out) == n: break
    return ",".join(out)
tech = ",".join(f"{w} 18" for w in open(f"{res}/tech.txt").read().split())
with open(f"{here}/../docs/words.js", "w") as f:
    f.write("// Made by scripts/build-demo.py. Word data: CC BY-SA 4.0, credits in the README.\n")
    f.write(f'const WORDS="{top("lexicon", 24000)},{tech}";\nconst TELUGU="{top("telugu", 3000)}";\n')

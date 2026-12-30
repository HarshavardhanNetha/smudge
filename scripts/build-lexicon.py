#!/usr/bin/env python3
"""Build lexicon.tsv (word, -ln P) and bigrams.tsv (a, b, -ln P(b|a)).

usage: build-lexicon.py <dir with uni.txt bi.txt subs.txt> <output dir>
"""
import math, re, sys
src, out = sys.argv[1], sys.argv[2]
OK = re.compile(r"^[a-z][a-z']*$")

def counts(path):
    d = {}
    for line in open(path, encoding="utf-8-sig"):
        p = line.split()
        if len(p) == 2 and OK.match(p[0]):
            d[p[0]] = d.get(p[0], 0) + int(p[1])
    return d

web, subs = counts(f"{src}/uni.txt"), counts(f"{src}/subs.txt")
# Pieces of contractions, and spellings that are really a missed apostrophe.
FRAGMENTS = set("ll ve re don didn doesn isn wasn aren couldn wouldn shouldn hasn haven hadn weren ain mustn needn".split())
MISSED = set("""cant wont dont didnt doesnt isnt wasnt arent couldnt wouldnt shouldnt hasnt havent hadnt werent im ive
heres theres wheres hows itll thatll youll youd theyll youre theyre weve youve theyve thats whats hes shes lets""".split()) - {"lets"}
JUNK_ONE = set("bcdefghjklmnopqrstvwxyz")

CONTRACTIONS = {  # share of running English, per million words (chat-weighted estimates)
 "don't":4500,"i'm":5000,"it's":5200,"that's":3000,"you're":3000,"can't":1800,"didn't":1500,"i'll":1800,"i've":1300,
 "what's":1300,"he's":1500,"we're":1300,"there's":1000,"she's":900,"let's":900,"they're":800,"doesn't":800,"i'd":800,
 "won't":600,"isn't":600,"we'll":600,"you'll":600,"wasn't":500,"you've":600,"we've":500,"wouldn't":500,"couldn't":450,
 "haven't":400,"who's":300,"you'd":300,"he'll":200,"he'd":250,"aren't":300,"shouldn't":200,"they'll":150,"they've":150,
 "where's":250,"here's":350,"how's":150,"hasn't":150,"she'll":100,"she'd":120,"weren't":120,"hadn't":100,"it'll":120,
 "we'd":120,"they'd":100,"that'll":60,"ain't":300,"y'all":40,"o'clock":40,"could've":20,"should've":25,"would've":25}
CHAT = """ok okay lol lmao btw idk imo imho pls plz thx ty np fyi asap omg brb tbh wdym rn ngl afaik iirc tmrw abt bcz bcoz coz
cuz acc accd wrt etc eta ooo wfh hmm hm haha hahaha yep nope yup nah ya yaar bro dude hey hii gonna wanna gotta kinda sorta
lemme gimme dunno fr hr""".split()
TECH = """api apis url urls http https json yaml html css js ts sql db repo repos github gitlab git npm pnpm yarn config configs env
auth async await backend frontend fullstack localhost docker kubernetes redis mongo mongodb postgres nginx webhook webhooks
websocket regex cli sdk ide ui ux pdf csv png jpg svg gif mp3 vercel nextjs nodejs react typescript javascript python
golang swift swiftui macos ios ipados iphone ipad android linux ubuntu xcode vscode iterm tmux zsh bash claude anthropic openai
chatgpt gpt llm llms ai ml rag mcp aws gcp azure s3 dev prod qa pr prs mr todo todos dropdown navbar tooltip checkbox
popup signup login logout dashboard whatsapp instagram linkedin youtube google slack jira figma notion linear upi otp jwt oauth
sso admin metadata timestamp boolean enum struct refactor codebase changelog middleware endpoint endpoints dataset plugin plugins
autocorrect autocorrects autocorrected autocorrection autocorrections autocomplete screenshot screenshots emoji emojis wifi bluetooth startup startups devops saas mvp crm erp kpi roi
macbook airpods params param args stdout stdin stderr sudo ssh vpn dns ip tcp ssl tls cron uuid utc ist""".split()

# Everyday software and chat words the web lists miss.
MORE = """abc accdly addl aiff airbnb analytics analyze analyzed analyzes analyzing apk artifact artifacts asr audioplayer
authorizer autofocus autosave backfill backfilled backfills backtap bday bg bluesky bullmq calc callsites canva cetera
chatbot checkboxes checkmark checkmarks classnames clipchamp cloudflare cloudwatch cmd codebase collab combobox convo
copilot copilots cpu creds cta ctas ctrl cutover datapoints dbs debloating deliverables denoise denoised denoiser
denoising deps deserialization diarization diarized dirs dmg dox dp dropdowns dryrun dups earpods ebs ecr ecs eks
elevenlabs engg enggs enrollment envs esc eval evals exe fde fe feedbacks filesystem flashlite fn fp freefall freeflow
fullstack func gcloud gcs gh gitignore gke globals gmail gmeet gps gpu handrolled haptic haptics hardcoded hatchet
hocuspocus hotfix hovercard hr ideate ideating iframe img insta installable interactable intl ipa jupyter kanban kb
kdenlive keystore krisp kube kubectl laggy learnings lightup linkedin logics lookups lsp lucide macapp macdroid mcps
md mic minimizable mins mono monorepo moto mrng msg msgs multipart mw namespace namespaces natively newline ngrok
notetaker notetaking notif notifs npx num oauths ofc onboard onboarded onboarding ondemand openrouter os paddings
plaintext pmset poc pocs pocus pre prefs preload prereqs presigned prewedding proactiveness pwa pwd px rca readme
readonly realtime rebase rebased rebasing recalc recents reddit refetch refetching regen reimplement relogged rerender
reselecting resizable retrigger reupload reusability rica roadmap roleplay rollout runbook runtime salesy sanitization
schema schemas scm scrollable scrollbar sed selfie selfies semibold shadcn sidepanel signin siri skimmability
skimmable stt stylings subagent subagents subtask subtasks tcc teammember teammembers tomo toolset tooltips touchpoint
touchpoints ttl turbopack tweet tweets twilio typeof unbuilt undeployed unhiding unmute unmuted unmuting unpair
updation uptodate usb utils valkey voiceover voiceovers wakeup wav webapp webapps websockets webui wework whitespace
wispr worktree worktrees wtf yjs zshrc""".split()

def prob(d):
    t = sum(d.values()); return {w: c / t for w, c in d.items()}
pw, ps = prob(web), prob(subs)
words = {}
for w in web: words[w] = 0.5 * pw[w] + 0.5 * ps.get(w, 0.0)
for w, c in subs.items():
    if w not in web and c >= 3000 and "'" not in w: words[w] = 0.5 * ps[w]
for w in FRAGMENTS | MISSED: words.pop(w, None)
for w in JUNK_ONE: words.pop(w, None)
for w, m in CONTRACTIONS.items(): words[w] = m / 1e6
for w in CHAT + TECH + MORE:
    if OK.match(w): words[w] = max(words.get(w, 0), 4e-6)
words["i"] = max(words.get("i", 0), 0.02)
# The web list leans British; accept the American spelling of the same word too.
OUR = """ard arm behavi cand clam col endeav fav ferv flav harb hon hum lab neighb od parl ranc rig rum savi sav splend
tum val vap vig""".split()
STRESSED = "control compel propel expel repel excel rebel patrol enrol cal fil kil pul rol sel tel wil".split()
for w in list(words):
    us = []
    for stem in OUR:
        if stem + "our" in w: us.append(w.replace(stem + "our", stem + "or"))
    m = re.match(r"^(.{3,}[aeiou]l)l(ed|ing|er|ers|or|ors)$", w)
    if m and (m[1] in words or m[2].startswith("or")) and m[1] not in STRESSED: us.append(m[1] + m[2])
    for v in us:
        if v not in words: words[v] = words[w]
try: ENGLISH = set(open("/usr/share/dict/words").read().lower().split())
except OSError: ENGLISH = set()
for w in list(words):
    m = re.match(r"^(.{3,})(is|ys)(e|ed|es|er|ers|ing|ation|ations|ational)$", w)
    if m:
        z = m[2][0] + "z"
        if m[1] + z + m[3] not in words and (m[1] + z + "e" in ENGLISH or m[1] + z + "e" in words): words[m[1] + z + m[3]] = words[w]
    for gb, us in ("artefact", "artifact"), ("enrolment", "enrollment"), ("fulfilment", "fulfillment"), ("instalment", "installment"):
        if w.startswith(gb): words.setdefault(us + w[len(gb):], words[w])
for w in "maneuver maneuvers maneuvered maneuvering maneuverable".split(): words.setdefault(w, 1e-6)
t = sum(words.values())
with open(f"{out}/lexicon.tsv", "w") as f:
    for w, p in sorted(words.items(), key=lambda x: -x[1]): f.write(f"{w}\t{-math.log(p / t):.2f}\n")
# Pair counts and word counts come from different samples, so divide by the pairs' own total where that is larger.
pairs = []
for line in open(f"{src}/bi.txt", encoding="utf-8-sig"):
    p = line.split()
    if len(p) == 3 and p[0] in words and p[1] in words and web.get(p[0]): pairs.append((p[0], p[1], int(p[2])))
total = {}
for a, b, c in pairs: total[a] = total.get(a, 0) + c
with open(f"{out}/bigrams.tsv", "w") as f:
    for a, b, c in pairs: f.write(f"{a}\t{b}\t{-math.log(c / max(web[a], total[a] / 0.8)):.2f}\n")
n = len(pairs)
print(len(words), "words", n, "bigrams")

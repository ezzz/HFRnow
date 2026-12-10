#!/usr/bin/env python3
"""Builds App/SwiftHFR/CaptureMode/CapturePages.swift from the anonymized capture corpus (#1826).

The pages the Debug capture mode serves are cut from real, already anonymized captures (docs/FIXTURES.md, user1..userN),
never typed by hand, so they keep the markup the parsers know. Titles, subjects and message bodies are replaced by
invented text for the App Store screenshots; pseudos stay `userN`. Run from the repository root:

    python3 tooling/capture-mode/build_pages.py            # rewrites the Swift file
    python3 tooling/capture-mode/build_pages.py --check    # exits 1 when the Swift file is out of date
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CAPTURES = ROOT / "Packages/HFRKit/Tests/HFRParsingTests/Fixtures/captures"
OUTPUT = ROOT / "App/SwiftHFR/CaptureMode/CapturePages.swift"


def read(name):
    return (CAPTURES / name).read_text(encoding="utf-8", errors="replace")


def rows_of(page, marker):
    return re.findall(r'<tr[^>]*class="[^"]*' + marker + r'[^>]*>.*?</tr>', page, re.S)


def body_start(page):
    return page[page.index("<body"):]


def strip_scripts(text):
    return re.sub(r"<script.*?</script>|<noscript>.*?</noscript>|<!--.*?-->", "", text, flags=re.S)


# MARK: home (R02, logged in, unread MP)

def home():
    page = read("R02-home-logged-in-unread-mp.html")
    start = page.index("<body")
    first = page.index('<tr class="cat ', start)
    kept = []
    private = None
    for row in rows_of(page, 'cat(?: |")'):
        if re.search(r'class="cCatTopic red" href="[^"]*cat=prive', row):
            private = row
        elif len(kept) < 13:
            kept.append(row)
    rows = kept + ([private] if private else [])
    head = page[start:first]
    return strip_scripts(head + "".join(rows) + "</table></body></html>")


# MARK: topic list (R121e, logged in)

TOPICS = [
    ("Le forum de 1997, vingt-neuf ans après", "user2", 48, "09-12-2026", "user3", "unread"),
    ("[Topic unique] Notre setup de bureau, et le vôtre ?", "user1", 212, "09-12-2026", "user2", "read"),
    ("Passer d'un NAS maison à un mini-PC : retours", "user3", 31, "08-12-2026", "user1", "unread"),
    ("Clavier mécanique : quel switch pour le soir ?", "user2", 67, "08-12-2026", "user4", "read"),
    ("Écran 4K 32\" : dalle IPS ou QD-OLED ?", "user4", 143, "07-12-2026", "user2", "unread"),
    ("[Topic unique] Photos de vos montages", "user5", 389, "07-12-2026", "user3", "read"),
    ("Imprimante laser : laquelle pour la maison ?", "user6", 12, "06-12-2026", "user1", "read"),
    ("Fibre à la maison : routeur d'opérateur ou le vôtre", "user3", 54, "06-12-2026", "user5", "read"),
    ("Retro-computing : remettre en service un vieux Pentium", "user1", 26, "05-12-2026", "user6", "read"),
    ("Casque audio fermé pour le télétravail", "user7", 18, "05-12-2026", "user2", "read"),
]


def slugify(title):
    table = str.maketrans("àâäçéèêëîïôöùûüÿ", "aaaceeeeiioouuuy")
    words = re.sub(r"[^a-z0-9 ]", "", title.lower().translate(table)).split()
    return "-".join(words[:3]) or "sujet"


def topic_list():
    page = read("R121e-list-cat22-p1-logged-in.html")
    rows = rows_of(page, "ligne_booleen")
    unread = [r for r in rows if "Followed topic 6<" in r][0]
    # The read state is the same cell with the image of R08-2 (`closed.gif`, alt "Off", HFR's own markup).
    read_row = unread.replace(
        'images/defaut/closedb_new.gif" title="Nouveau message" alt="On"',
        'images/defaut/closed.gif" title="Pas de nouveau message" alt="Off"')
    assert read_row != unread
    first = page.index(rows[0])
    last_end = page.index(rows[-1]) + len(rows[-1])
    head = page[page.index("<body"):first]
    tail = page[last_end:]
    tail = tail[: tail.index("</body>")] + "</body></html>"
    built = []
    for index, (title, author, pages, date, last, state) in enumerate(TOPICS):
        row = unread if state == "unread" else read_row
        number = 9800100 + index
        row = row.replace("Followed topic 6", title.replace("&", "&amp;").replace('"', "&quot;"))
        row = re.sub(r"followed-topic-6-sujet_9800006_(\d+)", lambda m: f"{slugify(title)}-sujet_{number}_{pages}", row)
        row = row.replace("9800006", str(number)).replace("Sujet n°" + str(number), "Sujet n°" + str(number))
        row = re.sub(r'class="cCatTopic">\d+</a>', f'class="cCatTopic">{pages}</a>', row)
        row = row.replace("user9", author).replace("user10", last)
        row = re.sub(r'(<td class="sujetCase7">)\d+', lambda m: m.group(1) + str(pages * 40 + index * 3), row)
        row = re.sub(r'(<td class="sujetCase8">)\d+', lambda m: m.group(1) + str(pages * 900 + index * 111), row)
        row = re.sub(r"\d\d-\d\d-\d{4}(&nbsp;|\s)à(&nbsp;|\s)\d\d:\d\d", f"{date}&nbsp;à&nbsp;{18 - index % 9:02d}:{10 + index * 4 % 50:02d}", row)
        built.append(row)
    return strip_scripts(head + "".join(built) + tail)


# MARK: topic page (R1658a, logged in) and private thread (R123b)

MESSAGES = [
    ("user2", "Bonjour à tous, je lance ce sujet pour recenser vos configurations : écran, clavier, bureau. Je commence : écran 32\" 4K, clavier mécanique, bureau réglable en hauteur."),
    ("user3", "Chez moi c'est plus modeste : un portable posé sur un support, un clavier externe et une souris. Mais je ne changerais pas pour autant."),
    ("user1", "Pour le clavier, je suis passé aux switchs silencieux : le soir, la famille me remercie. Photos à venir quand j'aurai rangé les câbles."),
    ("user4", "Bien vu pour les câbles. Un bras d'écran a changé ma vie : bureau dégagé, hauteur réglable, plus de torticolis."),
    ("user2", "Merci pour vos retours. Je mets à jour le premier message avec les idées les plus citées."),
]
THREAD_MESSAGES = [
    ("user1", "Salut, on se retrouve samedi pour monter la tour de Marc ? Je prends les vis et le pistolet à colle."),
    ("user2", "Partant. J'apporte la pâte thermique et de quoi grignoter."),
    ("user3", "Je passe en fin d'après-midi, gardez-moi un tournevis."),
]


def message_blocks(page):
    starts = [m.start() for m in re.finditer(r'<table[^>]*class="messagetable"', page)]
    ends = starts[1:] + [None]
    blocks = []
    for index, begin in enumerate(starts):
        end = ends[index]
        blocks.append(page[begin:end] if end else None)
    return starts, blocks


def rewrite_block(block, old_pseudo, new_pseudo, text, number, old_number):
    block = block.replace(old_pseudo, new_pseudo).replace(old_number, str(number))
    # No id of the source topic survives, and each message has its own author id and time.
    seq = (number % 97) + 1
    block = block.replace("1711", "9800101").replace("910001", str(910000 + int(new_pseudo[4:] or 0)))
    block = block.replace("22:13:23", f"{20 + seq % 3:02d}:{seq % 60:02d}:{(seq * 7) % 60:02d}")
    block = re.sub(r'<div id="para' + str(number) + r'">.*?</div></td></tr></table>',
                   f'<div id="para{number}"><p>{text}<div style="clear: both;"> </div></p></div></td></tr></table>', block, flags=re.S)
    # No remote image and no mood in a capture: the avatar cell and the mood line go.
    block = re.sub(r'<div class="avatar_center".*?</div>', "", block, flags=re.S)
    block = re.sub(r'<span class="MoodStatus">.*?</span>', "", block, flags=re.S)
    return block


def topic_page():
    page = read("R1658a-topic-no-subcat-last-page-logged-in.html")
    starts, _ = message_blocks(page)
    head = page[page.index("<body"):starts[0]]
    head = re.sub(r"Super HFR\+ l'app du forum pour iOS - 4\.0\.2 released", "Notre setup de bureau, et le vôtre ?", head)
    head = head.replace("[Topic Unique]", "[Topic unique]").replace("unique-forum-released-sujet_1711", "notre-setup-bureau-sujet_9800101")
    head = head.replace("post=1711", "post=9800101").replace('value="1711"', 'value="9800101"').replace("1711", "9800101")
    first_end = starts[1] if len(starts) > 1 else page.index("</body>")
    template = page[starts[0]:first_end]
    old_pseudo = re.findall(r'<b class="s2">(.*?)</b>', template)[0]
    old_number = re.findall(r'<div id="para(\d+)">', template)[0]
    # The tail is the page footer: the pager, "Aller à", the answer link (`#repondre_form`, which the reply button needs, #1878)
    # and the quick-reply form, from the end of the last message's table; the related-topics table, which names real topics,
    # is left out, then the copyright.
    footer_start = page.index("</table>", starts[-1]) + len("</table>")
    related_start = page.index('<table class="main" id="sujetrelatif"')
    related_end = page.index("</table>", related_start) + len("</table>")
    footer = page[footer_start:related_start] + page[related_end:page.index("</body>")]
    footer = footer.replace("[Topic Unique] Super HFR+ l'app du forum pour iOS - 4.0.2 released",
                            "[Topic unique] Notre setup de bureau, et le vôtre ?")
    footer = footer.replace("unique-forum-released-sujet_1711", "notre-setup-bureau-sujet_9800101")
    footer = footer.replace("/repondre-1711-", "/repondre-9800101-").replace('name="post" value="1711"', 'name="post" value="9800101"')
    blocks = []
    numbers = []
    for offset, (pseudo, text) in enumerate(MESSAGES):
        numbers.append(9801000 + offset * 7)
        blocks.append(rewrite_block(template, old_pseudo, pseudo, text, numbers[-1], old_number))
    footer = re.sub(r'name="numrep" value="\d+"', f'name="numrep" value="{numbers[-1]}"', footer)
    return strip_scripts(head + "".join(blocks) + footer + "</body></html>")


def private_thread():
    page = read("R123b-mp-thread-group-owner.html").replace("Private subject", "Montage de samedi")
    starts, _ = message_blocks(page)
    head = page[page.index("<body"):starts[0]]
    end = page.index("</table>", starts[0]) + len("</table>")
    template = page[starts[0]:end]
    old_pseudo = re.findall(r'<b class="s2">(.*?)</b>', template)[0]
    old_number = re.findall(r'<div id="para(\d+)">', template)[0]
    tail = page[end:page.index("</body>")] + "</body></html>"
    tail = tail.replace(old_number, "9802001")
    blocks = []
    for offset, (pseudo, text) in enumerate(THREAD_MESSAGES):
        block = rewrite_block(template, old_pseudo, pseudo, text, 9802001 + offset * 3, old_number)
        # Each message has its own author id and time (the source thread's are 900001 and one instant).
        block = block.replace("900001", str(900000 + int(pseudo[4:])))
        blocks.append(block.replace("19:51:36", f"19:{51 + offset}:{36 + offset * 5}"))
    return strip_scripts(head + "".join(blocks) + tail)


# MARK: private message list (R123a: a group thread and one-to-one threads, user1 is the account)

SUBJECTS = ["Montage de samedi", "Idée de cadeau pour Marc", "Retour sur la commande groupée", "Re : tuto soudure",
            "Prêt de la perceuse", "Sortie vélo dimanche"]


def private_list():
    page = read("R123a-mp-list-group-owner.html")
    rows = rows_of(page, "ligne_booleen")
    group = [r for r in rows if "Interlocuteurs multiples" in r][0]
    singles = [r for r in rows if "Interlocuteurs multiples" not in r][:5]
    chosen = [group] + singles
    first = page.index(rows[0])
    last_end = page.index(rows[-1]) + len(rows[-1])
    head = page[page.index("<body"):first]
    tail = page[last_end:]
    tail = tail[: tail.index("</body>")] + "</body></html>"
    built = []
    for index, row in enumerate(chosen):
        row = row.replace("Private subject", SUBJECTS[index])
        built.append(row)
    return strip_scripts(head + "".join(built) + tail)


PAGES = [("home", home), ("topicList", topic_list), ("topicPage", topic_page),
         ("privateList", private_list), ("privateThread", private_thread)]


def render():
    out = ["""#if DEBUG
// GENERATED by tooling/capture-mode/build_pages.py (#1826): do not edit by hand. Cut from anonymized captures of the corpus
// (R02, R121e, R1658a, R123a, R123b; docs/FIXTURES.md, members user1..userN) with invented titles, subjects and messages.

/// The pages the capture mode serves, as HFR sent them (anonymized, cut, invented text).
enum CapturePages {"""]
    for name, build in PAGES:
        text = build()
        assert '"""#' not in text
        out.append(f'    static let {name} = #"""\n{text}\n"""#\n')
    out.append("}\n#endif\n")
    return "\n".join(out)


if __name__ == "__main__":
    rendered = render()
    if "--check" in sys.argv:
        sys.exit(0 if OUTPUT.exists() and OUTPUT.read_text() == rendered else 1)
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(rendered)
    print(f"wrote {OUTPUT} ({len(rendered)} bytes)")

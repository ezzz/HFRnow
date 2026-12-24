#!/usr/bin/env python3
"""Anonymize captured HFR pages before they are committed as fixtures (docs/FIXTURES.md).

    anonymize.py --config local.json [--private] in.html out.html
    anonymize.py check [--config local.json] [--private] file.html [...]
    anonymize.py check --corpus DIR        # every <id>.meta.json and its file, --private from the meta

Member pseudos are replaced where HFR prints them (structural positions, DISCOVER), then in free
text when the name is long and specific enough (never in tag or attribute names, URLs or scripts).
`check` runs a second, independent verifier (StructuralVerifier, html.parser based) over the same
positions, so a position missing from DISCOVER is reported instead of silently kept.

Python 3 stdlib only. Output is English; colors are disabled without a TTY or with NO_COLOR.
"""
import argparse
import datetime
import email.utils
import html
import html.entities
import html.parser
import json
import os
import re
import sys
import unicodedata
import urllib.parse

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _ui  # noqa: E402
import mpstorage_doc  # noqa: E402

REDACTED = "REDACTED"
PRIVATE_PLACEHOLDER = "Private message content removed."
EMAIL_PLACEHOLDER = "redacted@example.invalid"
IP_PLACEHOLDER = "192.0.2.1"  # RFC 5737 documentation range
FAKE_ID_OPERATOR = 900001
FAKE_ID_OTHER = 910001

# Alphabet of the HFR link obfuscation: index in this string == nibble value.
ALPHABET = "0A12B34C56D78E9F"
# Legacy: RangeOfCharacters.m:92-114 (decodeSpanUrlFromString, prefix 20) and :117+ (…2, prefix 12);
# prefix names and lengths: docs/HFR-PROTOCOL.md §7 row E7.
PREFIXES = ("md_noclass_cryptlink", "md_blank_cryptlink", "md_cryptlink")
TOKEN_RE = re.compile(
    r"(?<![\w-])(%s)([0-9A-F]{2,})(?![0-9A-Za-z])" % "|".join(PREFIXES))

# md_passs / md_id: the cookie names HFR actually sets on login (live, LOT-001 fixture W03);
# md_data: set by bddpost.php answers (live, W14).
COOKIE_NAMES = r"md_user|md_passs|md_pass|md_id|md_data|md_forum|md_session|PHPSESSID|session_?id|sessid|sid"
COOKIE_RE = re.compile(r"(?<![\w])(%s)=([^;&\s\"'<>]+)" % COOKIE_NAMES, re.I)
COOKIE_OK = {"", REDACTED.lower(), "deleted"}
# codehex: per-session logout token of the authenticated `unlog.php` link (live, fixture R21).
HASH_RE = re.compile(
    r"((?:hash_check|codehex)(?:%3D|=|[\"']?\s*:\s*[\"']?))([^&\"'\s<>;)\\,]+)", re.I)
EMAIL_RE = re.compile(
    r"[A-Za-z0-9._+-]+(?:@|%40)[A-Za-z][A-Za-z0-9-]*(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}")
_OCTET = r"(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)"
IP_RE = re.compile(r"(?<![\d.])%s(?:\.%s){3}(?!\d|\.\d)" % (_OCTET, _OCTET))
INPUT_RE = re.compile(r"<input\b[^>]*>", re.I | re.S)
VALUE_RE = re.compile(r"(\bvalue\s*=\s*)(?:([\"'])(.*?)\2|([^\s>\"']+))", re.I | re.S)
PROFIL_RE = re.compile(r"(profil-)(\d+)", re.I)
TOKEN_NAME_RE = re.compile(r"hash|token|csrf|nonce|sess|secret|pass|auth|sid|key", re.I)
TOKEN_VALUE_RE = re.compile(r"[A-Za-z0-9+/=_-]{20,}")
FIXED_INPUT_NAMES = {"hash_check", "md_user", "md_pass"}
# Personal fields of the profile edit form (editprofil.php page 1, fixture R55-p1).
PERSONAL_INPUT_NAMES = {"email", "emailconfirm", "homepage", "custom_ville", "custom_occupation", "custom_hobby"}
# Keyword inputs of the personal smiley page (`keyword<slot>` of uploadsmil.php, R601b): member-written text.
SMILEY_KEYWORD_INPUT_RE = re.compile(r"keyword\d+$", re.I)
SMILEY_KEYWORD_PLACEHOLDER = "Keywords removed."
PERSONAL_SELECT_RE = re.compile(
    r"(<select\b[^>]*\bname=[\"'](?:bday|bmonth|byear|custom_sexe)[\"'][^>]*>)(.*?)(</select>)", re.I | re.S)
SELECTED_RE = re.compile(r"\s+selected(?:\s*=\s*(?:[\"'][^\"']*[\"']|[^\s>]+))?", re.I)
# Operator ids also appear as bare numbers ([quotemsg=…,…,<id>], md_id, user_id=): ids this long only.
MIN_BARE_ID_DIGITS = 5

# MP list subjects are private too (live R13u1). A subject is the `a.cCatTopic` of the title cell
# `td.sujetCase3`; the page links of a long thread (`td.sujetCase4 a.cCatTopic`) are not subjects.
# The position decides, never the content: a subject may be digits only (live R13u1).
SUBJECT_RE = re.compile(
    r"(<td\b[^>]*\bclass=[\"'][^\"']*\bsujetCase3\b[^\"']*[\"'][^>]*>(?:(?!</td>).)*?"
    r"<a\b[^>]*\bclass=[\"']cCatTopic[\"'][^>]*>)(.*?)(</a>)", re.I | re.S)
PRIVATE_SUBJECT = "Private subject"
# Kept subjects: the operator's fixture threads, and the title of the MPStorage thread, a public
# constant of the legacy app (Classes/MPStorage.m:23 `MP_NAME`, the same for every user), which
# LOT-038 needs to locate the storage MP.
MPSTORAGE_SUBJECT = "a2bcc09b796b8c6fab77058ff8446c34"
KEEP_SUBJECT_RE = re.compile(r"\s*(?:fixture-test-\d+|%s|%s)\s*$" % (MPSTORAGE_SUBJECT, re.escape(PRIVATE_SUBJECT)))
# The thread's own subject is printed again in the header of its thread page and of its reply/edit form:
# the page `<title>`, the `h1` breadcrumb (`open.gif`, then the subject, plain or as the `a.Ext` link), the
# `th` "Sujet : <h3>…</h3>" and the form's "Sujet : …" row. `--private` replaces each one, whatever the
# subject, unless it is a kept subject (KEEP_SUBJECT_RE). Positions, never content (LESSONS 39).
_H1_THREAD = r"<h1\b[^>]*\bid=[\"']md_arbo_tree_(?:b_)?3[\"'][^>]*>"
THREAD_SUBJECT_RES = tuple(re.compile(rx, re.I | re.S) for rx in (
    r"(<title>)([^<]*?)( - Messages priv(?:é|&eacute;|&#0*233;)s - FORUM HardWare\.fr</title>)",
    # The level-3 h1: the subject is its text, plain (after any icons) or the text of its `a.Ext` link.
    r"(%s(?:\s|&nbsp;|<[^>]*>)*?)([^<>]+?)(\s*</h1>)" % _H1_THREAD,
    r"(%s(?:(?!</h1>).)*?<a\b[^>]*\bclass=[\"']Ext[\"'][^>]*>)([^<]*)(</a>\s*</h1>)" % _H1_THREAD,
    r"(Sujet\s*:\s*<h3>)([^<]*)(</h3>)",
    r"(<th\b[^>]*>\s*Sujet\s*:\s*)([^<]+?)(\s*</th>)",
    # The hidden (or visible) `sujet` input of a reply, edit or new-MP form; empty stays empty.
    r"(<input\b(?=[^>]*\bname=[\"']sujet[\"'])[^>]*?\bvalue=\")([^\"]+)(\")",
    r"(<input\b(?=[^>]*\bname=[\"']sujet[\"'])[^>]*?\bvalue=')([^']+)(')"))


def private_thread_subjects(text):
    """Replace the thread subject in every header position of a thread or form page; returns (text, count)."""
    count = 0

    def sub(m):
        nonlocal count
        if KEEP_SUBJECT_RE.match(_strip_tags(html.unescape(m.group(2)))):
            return m.group(0)
        count += 1
        return m.group(1) + PRIVATE_SUBJECT + m.group(3)
    for rx in THREAD_SUBJECT_RES:
        text = rx.sub(sub, text)
    return text, count


def body_is_mp(body):
    """True for a recorded POST body that writes an MP: `cat=prive` (any case) or a `dest` field."""
    if not isinstance(body, str):
        return False
    return any((k.lower() == "cat" and v.strip().lower() == "prive") or k.lower() in ("dest", "newdest")
               for k, v in urllib.parse.parse_qsl(body, keep_blank_values=True))


def meta_is_private(meta):
    """A capture is private when its meta says so, its URL is in the MP category (`cat=prive`) or its request
    body writes an MP: the manifest flag alone is not trusted, a thread page or a refused write marked public
    must not escape the private checks."""
    return bool(meta.get("private")) or body_is_mp(meta.get("request_body")) or any(
        "cat=prive" in str(meta.get(k) or "").lower() for k in ("url", "final_url", "url_template"))


# A refused write answers with a replay form that carries the MP's category as a hidden `cat` input.
_PAGE_MP_RE = re.compile(
    r"<input\b(?=[^>]*\bname=[\"']cat[\"'])(?=[^>]*\bvalue=[\"']prive[\"'])[^>]*>", re.I)


def page_is_private(text):
    """True when the page itself says it belongs to the MP category (hidden `cat` input = prive)."""
    return bool(_PAGE_MP_RE.search(text))


API_KEY_RE = re.compile(r"api_key(?:=|%3D|[\"']\s*:\s*[\"'])([^&\"'\s<]*)", re.I)


def api_key_matches(text):
    """A third-party `api_key` value outside the placeholder, in a query string or JSON (ADR 0007)."""
    return [m for m in API_KEY_RE.finditer(text) if m.group(1) not in ("", REDACTED)]


def meta_subject_findings(text):
    """[(line, col, reason)] for a `sujet` field of a meta's `request_body` that is not kept. Independent of
    REQUEST_SUBJECT_RE: the body is parsed as a query string."""
    if not looks_json(text):
        return []
    try:
        doc = json.loads(text)
    except ValueError:
        return []
    body = doc.get("request_body") if isinstance(doc, dict) else None
    if not isinstance(body, str):
        return []
    line = next((i + 1 for i, l in enumerate(text.split("\n")) if '"request_body"' in l), 1)
    fields = urllib.parse.parse_qsl(body, keep_blank_values=True)
    # Only MP writes: the subject of a public topic is public (its body says `cat=<number>`).
    if not meta_is_private(doc):
        return []
    subject = next((v.strip() for k, v in fields if k.lower() == "sujet"), None)
    kept_thread = subject is not None and subject != PRIVATE_SUBJECT and (
        _V_FIXTURE_SUBJECT.fullmatch(subject) or subject == MPSTORAGE_SUBJECT)
    content = [(line, 0, "request body message text not replaced")
               for k, v in fields if k.lower() == "content_form" and v.strip() and v.strip() != PRIVATE_PLACEHOLDER
               and not kept_thread]
    return content + [(line, 0, "request body subject not replaced")
            for k, v in fields
            if k.lower() == "sujet" and v.strip() and not (
                v.strip() in (PRIVATE_SUBJECT, MPSTORAGE_SUBJECT, OWN_SUBJECT) or _V_FIXTURE_SUBJECT.fullmatch(v.strip()))]


def _subject_kept(value):
    return bool(KEEP_SUBJECT_RE.match(value))


def private_request_body(body):
    """Recorded POST body of an MP write: the message text (`content_form`) is replaced unless the write goes to a
    kept thread (fixture thread or MPStorage, whose bodies are the operator's own neutral text), then the subject."""
    if body_is_mp(body):
        fields = urllib.parse.parse_qsl(body, keep_blank_values=True)
        subject = next((v for k, v in fields if k.lower() == "sujet"), None)
        if subject is None or not _subject_kept(urllib.parse.unquote_plus(subject).strip()) or subject.strip() == PRIVATE_SUBJECT:
            body = re.sub(r"((?:^|&)content_form=)([^&]*)",
                          lambda m: m.group(1) + urllib.parse.quote_plus(PRIVATE_PLACEHOLDER), body, flags=re.I)
        return private_request_subject(body)
    return body


REQUEST_SUBJECT_RE = re.compile(r"((?:^|&)sujet=)([^&]*)", re.I)


def private_request_subject(body):
    """The `sujet` field of a recorded POST body, replaced unless it is a kept subject (see KEEP_SUBJECT_RE)."""
    return REQUEST_SUBJECT_RE.sub(
        lambda m: m.group(0) if (KEEP_SUBJECT_RE.match(urllib.parse.unquote_plus(m.group(2)))
                                 or urllib.parse.unquote_plus(m.group(2)) == OWN_SUBJECT)
        else m.group(1) + urllib.parse.quote_plus(PRIVATE_SUBJECT), body)


# The MPStorage thread page (live R60a): its first post is the storage JSON document LOT-038 parses, so
# --private keeps that one body when the thread header (`th.padding` "Sujet : <h3>MP_NAME</h3>") says it
# is the storage thread and the document only holds what is known to be impersonal. Fail closed: a
# document with any other key or string (blacklisted pseudos, another client's data) stops the run, so
# the anonymizer gets aliasing for that position first. Every other body of the page is replaced.
MPSTORAGE_HEADER_RE = re.compile(
    r"<th\b[^>]*\bclass=[\"'][^\"']*\bpadding\b[^\"']*[\"'][^>]*>(?:\s|&nbsp;)*Sujet\s*:\s*<h3>\s*%s\s*</h3>"
    % MPSTORAGE_SUBJECT, re.I)
# Signatures and mood statuses are a member's own words (names, handles, links): always replaced.
PERSONAL_BLOCKS = (
    (re.compile(r"<(span)\b[^>]*\bclass=[\"']signature[\"'][^>]*>", re.I), "Signature removed."),
    (re.compile(r"<(span)\b[^>]*\bclass=[\"']MoodStatus[\"'][^>]*>", re.I), "Mood removed."),
)
SIGNATURE_PLACEHOLDER = "Signature removed."
# HFR opens every signature span with its own separator (#267, `R267a`): fifteen dashes, a line break, `<br />`; and
# closes it with its clear div. Both are HFR's markup, not the member's words, so they are kept around the placeholder.
SIGNATURE_HEAD_RE = re.compile(r"\A\s*-{15}(?!-)\s*<br\s*/?>", re.I)
SIGNATURE_TAIL_RE = re.compile(r"<div style=\"clear: both;\">\s*</div>\s*\Z", re.I)
SIGNATURE_TEXT_RE = re.compile(r"(?:-{15}\s*)?Signature removed\.")


def signature_placeholder(inner):
    """The placeholder for a signature span's content, with HFR's separator head and clear-div tail kept."""
    head = SIGNATURE_HEAD_RE.match(inner)
    tail = SIGNATURE_TAIL_RE.search(inner)
    if not head:
        return SIGNATURE_PLACEHOLDER
    return head.group(0) + SIGNATURE_PLACEHOLDER + (tail.group(0) if tail and tail.start() >= head.end() else "")
# Public profile page (R56): the value cell of these rows is the member's own data. Personal rows get a
# placeholder; dates and counters keep their format with fixed values (with the pseudo and id aliased, a
# real arrival date or post count would still single the member out).
PROFILE_PLACEHOLDER = "Profile field removed."
PROFILE_NO_ACCESS = "Vous n'avez pas accès à cette information"  # Email row when logged out (live R56a)
PROFILE_PERSONAL_LABELS = (r"Email", r"Date de naissance", r"Sexe", r"Ville", r"Profession", r"Loisirs",
                           r"Site (?:web|perso|internet)", r"Homepage", r"Citation personnelle[^<:]*",
                           r"Signature des messages")
PROFILE_STAT_LABELS = (r"Nombre de messages post(?:é|&eacute;)s", r"Date d(?:'|&#0*39;)arriv(?:é|&eacute;)e[^<:]*",
                       r"Date du dernier message")
PROFILE_ROW_RE = re.compile(
    r"(<td\b[^>]*\bclass=[\"']profilCase2[\"'][^>]*>\s*(%s)(?:&nbsp;|\s)*:\s*</td>\s*"
    r"<td\b[^>]*\bclass=[\"']profilCase3[\"'][^>]*>)(.*?)(</td>)"
    % "|".join(PROFILE_PERSONAL_LABELS + PROFILE_STAT_LABELS), re.I | re.S)
PROFILE_STAT_RE = re.compile(r"^(?:%s)$" % "|".join(PROFILE_STAT_LABELS), re.I)
PROFILE_DATE_RE = re.compile(r"\d{1,2}([/-])\d{1,2}\1\d{4}|\d{1,2}:\d{2}(?::\d{2})?|\d+")
# Only on the public profile page: the profile edit form (R55-p1) uses the same row labels around its inputs.
PROFILE_PAGE_RE = re.compile(r"<body\b[^>]*\bid=[\"']unique__user_page__view_user_profile[\"']", re.I)
PROFILE_TRANSACTIONS_RE = re.compile(r"(>\s*Transactions\s*\()(\d+)(\)\s*<)", re.I)

# Operator-owned public topics (`own_topics` in local.json, live R63a-R63e, W34, W35): the topic id, its
# message ids, subject, slug, texts and dates would tie the operator's alias to the real account (anyone can
# open the topic and read its author). On a page of such a topic all of them are replaced; the structure,
# field names and line breaks stay. Ids keep a fixed range, so the verifier knows an own-topic page.
OWN_TOPIC_FIRST = 9900001
OWN_MESSAGE_FIRST = 9910000001
OWN_ALERT_FIRST = 9920001
OWN_ALERT_TITLE = "Alert title"
OWN_CATEGORY = "own-category"
OWN_SUBCATEGORY = "own-subcategory"
OWN_SUBJECT = "Own topic subject"
OWN_SLUG = "own-topic-subject"
OWN_TEXT = "Own topic text removed."
OWN_LINE = "Text removed."
OWN_DATE = "01-01-2000"
OWN_HTTP_DATE = "Sat, 01 Jan 2000 00:00:00 GMT"
OWN_MESSAGE_ID_RES = tuple(re.compile(rx, re.I) for rx in (
    r"numreponse=(\d{5,})", r"\bid=[\"']para(\d{5,})", r"<a\s+name=[\"']t(\d{5,})", r"#t(\d{5,})", r"n°(\d{5,})",
    r"\bnumrep=(\d{5,})", r"\[quotemsg=(\d{5,}),", r"\bpost_id=(\d{5,})", r"%23t(\d{5,})",
    r"\bname=[\"'](?:numreponse|numrep|firstnum)[\"']\s*value=[\"'](\d{5,})",
    r"\bvalue=[\"'](\d{5,})[\"']\s*name=[\"'](?:numreponse|numrep|firstnum)[\"']",
    r"(?:quoter|edit_in)\(\s*'[^']*'\s*,\s*'[^']*'\s*,\s*'?\d+'?\s*,\s*'?(\d{5,})'?"))
OWN_SUBJECT_INPUT_RE = re.compile(
    r"<input\b(?=[^>]*\bname=[\"']sujet[\"'])[^>]*\bvalue=([\"'])(.*?)\1", re.I | re.S)
OWN_TEXTAREA_RE = re.compile(r"(<textarea\b[^>]*\bname=[\"']content_form[\"'][^>]*>)(.*?)(</textarea>)", re.I | re.S)
OWN_DESCRIPTION_RE = re.compile(r"(<meta\b[^>]*\bname=[\"']Description[\"'][^>]*\bcontent=)([\"'])(.*?)\2", re.I | re.S)
OWN_TITLE_RE = re.compile(r"(<title>)(?!\s*FORUM HardWare)(.*?)(\s+-\s+)", re.I | re.S)
# The "Sujets relatifs" table lists topics with similar titles, numbered close to the own topic: its links
# point nowhere and read OWN_RELATED. The review under an edit form (`td.messCase1bis` + body cell) is text.
OWN_RELATED = "Related topic"
OWN_RELATED_LINK = "/forum1.php?config=hfr.inc"
OWN_RELATED_RE = re.compile(r"(<table\b[^>]*\bid=[\"']sujetrelatif[\"'][^>]*>)(.*?)(</table>)", re.I | re.S)
OWN_REVIEW_OPEN_RE = re.compile(r"<td\b[^>]*\bclass=[\"']messCase1bis[\"'][^>]*>[^<]*</td>\s*<(td)\b[^>]*>", re.I)
OWN_TITLE_CELL_RE = re.compile(
    r"(<td\b[^>]*\bclass=[\"'][^\"']*\bsujetCase3\b[^\"']*[\"'][^>]*>)((?:(?!</td>).)*)(</td>)", re.I | re.S)
OWN_DATE_RE = re.compile(r"\b\d{2}-\d{2}-\d{4}\b")
OWN_TIME_RE = re.compile(r"(à(?:&nbsp;|\s|\u00a0)*)\d{2}:\d{2}(:\d{2})?")
OWN_BODY_TEXT_RE = re.compile(r"((?:^|&)content_form=)([^&\"<>\s]*)")
OWN_BODY_SUBJECT_RE = re.compile(r"((?:^|&)(?:sujet|topic_titre)=)([^&\"<>\s]*)")
# An AQ create body names the alert by its free-text title (public in AQ's feed, linked to the post): placeholder.
OWN_BODY_ALERT_TITLE_RE = re.compile(r"((?:^|&)nom=)([^&\"<>\s]*)")
OWN_HTTP_DATE_RE = re.compile(r"\b[A-Z][a-z]{2}, \d{2} [A-Z][a-z]{2} \d{4} \d{2}:\d{2}:\d{2} GMT\b")


def own_topics_in(text, topics):
    """The operator-owned topic ids (strings) this page or URL belongs to."""
    # `numeropost=` is the poll vote body's topic field (R32a).
    return [t for t in topics if re.search(r"(?:\b(?:numero)?post=|\btopic_id=|sujet_|\bname=[\"']post[\"']\s*value=[\"'])%s(?!\d)" % t, text)]


def own_message_ids(texts, topics):
    """Message ids printed on the pages of operator-owned topics (one table for a whole batch)."""
    ids = set()
    for text in texts:
        if own_topics_in(text, topics):
            for rx in OWN_MESSAGE_ID_RES:
                ids.update(rx.findall(text))
    return ids


def _own_related(inner):
    """The related-topics table with every link pointing at the forum list and every link text replaced."""
    inner = re.sub(r"(\bhref=)([\"'])[^\"']*\2", lambda m: m.group(1) + m.group(2) + OWN_RELATED_LINK + m.group(2), inner)
    inner = re.sub(r"(?<![\w-])(%s)([0-9A-F]{2,})(?![0-9A-Za-z])" % "|".join(PREFIXES),
                   lambda m: m.group(1) + encode_payload(OWN_RELATED_LINK), inner)
    head = re.compile(r"(<th\b[^>]*>)([^<]*)(</th>)", re.I)
    out, last = [], 0
    for m in re.finditer(r"(<(?:a|span)\b[^>]*>)([^<]+)(?=</)", inner):
        if m.group(2).strip():
            out += [inner[last:m.start()], m.group(1), OWN_RELATED]
            last = m.end()
    inner = "".join(out) + inner[last:]
    return head.sub(lambda m: m.group(0), inner)


def _own_cell_tail(cell):
    """A list title cell with every text after its title link (a search hit's excerpt) replaced."""
    end = cell.find("</a>")
    if end < 0:
        return cell
    head, tail = cell[:end + 4], cell[end + 4:]
    return head + re.sub(r">([^<>]*\S[^<>]*)<", ">%s<" % OWN_TEXT, tail)


def _own_lines(inner):
    """The textarea text with each non-empty line replaced, line breaks kept as they are."""
    return "".join(OWN_LINE if part and part not in ("\r\n", "\n", "\r") else part
                   for part in re.split(r"(\r\n|\n|\r)", inner))


# List rows are aliased by position so fixtures stay stable and carry no live data (`forum1f.php?owntopic=1|2|3`, a
# category list with `owntopic=`, or any list row with a flag cell, in the `forum2.php` or the rewritten
# `/hfr/…-sujet_N_P.htm` link form): topic and message ids, title and slug, sub-category, page numbers, counts and
# dates of every such row. Kept: row shape, flag and topic icons, link forms, category structure, `page=1`,
# `numreponse=0`, a zero count. `verify_followed_lists` is the independent check: any number of such a row that is not
# an alias fails.
# Three digits at most for `cat`: legacy's `wordAfterString:@"cat="` looks for the closing `&` within 4 characters.
FOLLOWED_TOPIC_FIRST = 9800001
FOLLOWED_MESSAGE_FIRST = 9810000001
FOLLOWED_SUBCAT_FIRST = 960001
FOLLOWED_CAT_FIRST = 101
FOLLOWED_TITLE = "Followed topic %d"
FOLLOWED_SLUG = "followed-topic-%d"
FOLLOWED_SUBCAT_SLUG = "subcategory-%d"
FOLLOWED_CATEGORY = "Category %d"
FOLLOWED_LAST_PAGE_BASE = 200
FOLLOWED_READ_PAGE_BASE = 100
FOLLOWED_REPLIES_BASE = 5000
FOLLOWED_VIEWS_BASE = 300000
FOLLOWED_BLOCK_RE = re.compile(
    r"<tr\b[^>]*\bclass=\"(?:[^\"]*\bfondForum1fCat\b[^\"]*|sujet\b[^\"]*)\"[^>]*>.*?</tr>", re.S)
FOLLOWED_LINK_RE = re.compile(r"[?&;]owntopic=[123](?!\d)")
FOLLOWED_FLAG_CELL_RE = re.compile(r"<td\b[^>]*\bclass=\"sujetCase5\b[^\"]*\"[^>]*>\s*<(?:a|img)\b", re.S)
FOLLOWED_CELL_RE = re.compile(r"(<td\b[^>]*\bclass=\"sujetCase(\d+)\b[^\"]*\"[^>]*>)(.*?)(</td>)", re.S)
FOLLOWED_DATE_RE = re.compile(r"\b\d{2}-\d{2}-\d{4}((?:&nbsp;|\s| )+à(?:&nbsp;|\s| )+)\d{2}:\d{2}")
FOLLOWED_NOT_ONE = r"(?!1(?!\d))\d+"
FOLLOWED_SUJET_URL_RE = re.compile(
    r"(/hfr/)((?:[^/\"'\s<>#?]+/)+)([^/\"'\s<>#?]*?)-?sujet_(\d+)_(\d+)(\.htm)")
FOLLOWED_EPOCH = datetime.datetime(2000, 1, 1)


def followed_date(i):
    """(day, hour) of the alias date of row i (1-based): unique and ordered, so a sort by last post is deterministic."""
    d = FOLLOWED_EPOCH + datetime.timedelta(days=i, minutes=i)
    return d.strftime("%d-%m-%Y"), d.strftime("%H:%M")


def is_followed_row(block):
    """A list row linking with `owntopic=1|2|3`, or showing a flag (a link or an image in its flag cell)."""
    return "sujetCase" in block and bool(FOLLOWED_LINK_RE.search(block) or FOLLOWED_FLAG_CELL_RE.search(block))


def alias_followed_lists(text):
    """Alias every row of a list page that has a flagged or `owntopic` row, by position; any other page is unchanged.

    A list page is aliased whole, so its rows stay consistent."""
    blocks = [m.group(0) for m in FOLLOWED_BLOCK_RE.finditer(text)]
    if not any(is_followed_row(b) for b in blocks):
        return text
    has_headers = any("fondForum1fCat" in b.split(">")[0] for b in blocks)
    cats, subs, subdirs, state = {}, {}, {}, {"row": 0}

    def cat_alias(real):
        # One browsed category (no category header rows) is in the page's own URL: nothing to hide.
        return str(FOLLOWED_CAT_FIRST + cats.setdefault(real, len(cats))) if has_headers else real

    def rewritten(frag, i, page):
        def one(m):
            dirs = [d for d in m.group(2).split("/") if d]
            keep = dirs[:1] + [FOLLOWED_SUBCAT_SLUG % (subdirs.setdefault(d, len(subdirs)) + 1) for d in dirs[1:]]
            shown = "1" if m.group(5) == "1" else str(page)
            return "%s%s/%s-sujet_%d_%s%s" % (m.group(1), "/".join(keep), FOLLOWED_SLUG % i,
                                              FOLLOWED_TOPIC_FIRST + i - 1, shown, m.group(6))
        return FOLLOWED_SUJET_URL_RE.sub(one, frag)

    def generic(frag, i, page=None):
        frag = rewritten(frag, i, page)
        frag = re.sub(r"\bpost=\d+", "post=%d" % (FOLLOWED_TOPIC_FIRST + i - 1), frag)
        frag = re.sub(r"\bnumreponse=[1-9]\d*", "numreponse=%d" % (FOLLOWED_MESSAGE_FIRST + i - 1), frag)
        frag = re.sub(r"#t\d+", "#t%d" % (FOLLOWED_MESSAGE_FIRST + i - 1), frag)
        frag = re.sub(r"\bsubcat=(\d+)",
                      lambda m: "subcat=%d" % (FOLLOWED_SUBCAT_FIRST + subs.setdefault(m.group(1), len(subs))), frag)
        frag = re.sub(r"\bcat=(\d+)", lambda m: "cat=" + cat_alias(m.group(1)), frag)
        frag = re.sub(r"\bref=\d+", "ref=1", frag)
        return re.sub(r"(Sujet n°)\d+", lambda m: m.group(1) + str(FOLLOWED_TOPIC_FIRST + i - 1), frag)

    def cell(m, i):
        head, kind, inner, tail = m.group(1), int(m.group(2)), m.group(3), m.group(4)
        last, read = FOLLOWED_LAST_PAGE_BASE + i, FOLLOWED_READ_PAGE_BASE + i
        page = last
        if kind == 3:
            inner = re.sub(r"(<a\b[^>]*\bcCatTopic[^>]*>).*?(</a>)",
                           lambda a: a.group(1) + FOLLOWED_TITLE % i + a.group(2), inner, flags=re.S)
        elif kind == 4:
            inner = re.sub(r"\bpage=" + FOLLOWED_NOT_ONE, "page=%d" % last, inner)
            inner = re.sub(r">\s*\d+\s*</a>", ">%d</a>" % last, inner)
        elif kind == 5:
            page = read
            inner = re.sub(r"\bpage=" + FOLLOWED_NOT_ONE, "page=%d" % read, inner)
            inner = re.sub(r"\(p\.(?!1\))\d+\)", "(p.%d)" % read, inner)
        elif kind in (7, 8):
            alias = (FOLLOWED_REPLIES_BASE if kind == 7 else FOLLOWED_VIEWS_BASE) + i
            inner = re.sub(r"(?<![\w#&])(?!0\s*$)\d+", str(alias), inner)
        elif kind == 9:
            inner = re.sub(r"\bpage=" + FOLLOWED_NOT_ONE, "page=%d" % last, inner)
            day, hour = followed_date(i)
            inner = FOLLOWED_DATE_RE.sub(lambda d: day + d.group(1) + hour, inner)
        elif kind == 10:
            inner = re.sub(r"(name=\"topic\d+\"\s+value=\")\d+", lambda t: t.group(1) + str(FOLLOWED_TOPIC_FIRST + i - 1), inner)
            inner = re.sub(r"(name=\"valuecat\d+\"\s+value=\")(\d+)", lambda t: t.group(1) + cat_alias(t.group(2)), inner)
        return generic(head, i) + generic(inner, i, page) + tail

    def block(m):
        frag = m.group(0)
        if "fondForum1fCat" in frag.split(">")[0]:
            real = re.search(r"\bcat=(\d+)", frag)
            if real is None:
                return frag
            alias = cat_alias(real.group(1))
            number = int(alias) - FOLLOWED_CAT_FIRST + 1 if has_headers else 0
            frag = re.sub(r"\bcat=\d+", "cat=" + alias, frag)
            return re.sub(r"(<a\b[^>]*\bcHeader[^>]*>)[^<]*(</a>)",
                          lambda a: a.group(1) + FOLLOWED_CATEGORY % number + a.group(2), frag)
        if "sujetCase" not in frag:
            return frag
        state["row"] += 1
        return FOLLOWED_CELL_RE.sub(lambda c: cell(c, state["row"]), frag)

    return FOLLOWED_BLOCK_RE.sub(block, text)


def _profile_number(m):
    if m.group(1):
        return "01%s01%s2000" % (m.group(1), m.group(1))
    if ":" in m.group(0):
        return "00:00"
    return "100"


# Markup a personal cell may keep: layout elements whose only attributes are class/style (no url()).
# Anything else (img, a, iframe…, or a data-carrying attribute) can hold the value without any text:
# a website or IM icon link, a signature image (CodeRabbit on PR #50).
LAYOUT_TAG_RE = re.compile(
    r"</?(?:br|div|span|i|b|p)\b(?:\s+(?:class|style)\s*=\s*(?:\"[^\"]*\"|'[^']*'))*\s*/?>", re.I)


def layout_only(value):
    """True when every tag of a cell value is a layout element without data-carrying attributes."""
    return all(LAYOUT_TAG_RE.fullmatch(t) and not re.search(r"url\s*\(|expression\s*\(", t, re.I)
               for t in re.findall(r"<[^>]*>", value))


def profile_field_value(label, value):
    """The anonymized content of a public-profile value cell (idempotent)."""
    text = _strip_tags(value).replace("\xa0", " ").strip()
    if PROFILE_STAT_RE.match(label) or (label.lower().startswith("date de naissance")
                                         and re.fullmatch(r"\d{1,2}([/-])\d{1,2}\1\d{4}", text)):
        return PROFILE_DATE_RE.sub(_profile_number, value)
    if (not text or text in (PROFILE_PLACEHOLDER, PROFILE_NO_ACCESS)) and layout_only(value):
        return value
    return PROFILE_PLACEHOLDER


# REST flag buckets (`rest_api.php?uri=forums/hardwarefr/[categories/<cat>/]topics/{participated,read,favorites}/`,
# logged in): every item is a topic the account follows, the same tie as a followed list row, so the answer is
# aliased by position like a list page and cut to a fixed size. Only structure and field names stay: every dict
# has an exact key set and every string is rewritten or checked against a constant, never passed through.
REST_BUCKET_MARKERS = ("flag_owntopic", "last_post_read_id", "last_position", "is_read")
# Fixed sizes, so a published answer never shows the real one: 2 groups of 1 topic (global), 2 topics (flat).
# An answer with fewer entries is refused, never padded.
REST_KEEP = 2
REST_KEEP_ITEMS_PER_GROUP = 1
REST_LAST_POSITION_BASE = 200
REST_API_PREFIX = "https://forum.hardware.fr/api/forums/hardwarefr/"
_SL = r"(?:/|%2[Ff])"  # the `uri` value may carry its slashes percent-encoded
REST_BUCKET_URL_RE = re.compile(r"(categories%s)(\d+)(%stopics%s)(participated|read|favorites)\b" % (_SL, _SL, _SL))
REST_REQUEST_RE = re.compile(r"rest_api\.php\?uri=[^&#]*?%stopics%s(?:participated|read|favorites)\b" % (_SL, _SL))


def is_rest_bucket(doc):
    """True when a JSON document carries a flag-bucket field anywhere (checked on the parsed tree)."""
    if isinstance(doc, dict):
        return any(k in REST_BUCKET_MARKERS or is_rest_bucket(v) for k, v in doc.items())
    if isinstance(doc, list):
        return any(is_rest_bucket(v) for v in doc)
    return False


def is_rest_bucket_request(url):
    """True for the URL of a bucket request (a capture whose markers were stripped is still a bucket)."""
    return isinstance(url, str) and bool(REST_REQUEST_RE.search(url))


def alias_rest_buckets(text, cats=None, url=None):
    """Alias a logged-in REST flag bucket by position and keep a fixed few entries; any other text is unchanged.

    `cats` (optional dict) receives real category id -> alias, so the capture's own URL can follow. `url` is the
    request: a bucket request is aliased (or refused) even when no bucket field is found in the body."""
    if not looks_json(text):
        return text
    doc = json.loads(text)
    if not is_rest_bucket(doc) and not is_rest_bucket_request(url):
        return text
    cats = {} if cats is None else cats
    subs, state = {}, {"item": 0}

    def need(cond, what):
        if not cond:
            raise AnonymizeError("REST bucket: %s; extend the anonymizer" % what)

    def exact(d, keys, optional=(), what="field"):
        need(isinstance(d, dict) and set(keys) <= set(d) <= set(keys) | set(optional), "unknown or missing " + what)

    def kind(d, linked, typ="link"):
        need(d.get("linked_type") == linked and d.get("type") == typ, "unexpected type word")

    def cat_alias(real):
        return cats.setdefault(real, str(FOLLOWED_CAT_FIRST + len(cats)))

    def href(value, i, count, cat=None):
        need(isinstance(value, str) and value.startswith(REST_API_PREFIX), "href outside the API prefix")
        rest = value[len(REST_API_PREFIX):]
        rest = re.sub(r"\bcategories/(\d+)", lambda m: "categories/" + cat_alias(m.group(1)), rest)
        rest = re.sub(r"\bsubcategories/(\d+)",
                      lambda m: "subcategories/%d" % (FOLLOWED_SUBCAT_FIRST + subs.setdefault(m.group(1), len(subs))), rest)
        rest = re.sub(r"\btopics/(\d+)", "topics/%d" % (FOLLOWED_TOPIC_FIRST + i - 1), rest)
        if count is not None:
            rest = re.sub(r"\bpage=\d+&results_per_page=(\d+)",
                          lambda m: "page=%d&results_per_page=%s" % (-(-count // max(int(m.group(1)), 1)), m.group(1)), rest)
        return REST_API_PREFIX + rest

    def category(link):
        exact(link, ("linked_type", "type", "href"), ("title",), "category link field")
        kind(link, "forum_category")
        need(isinstance(link["href"], str) and "categories/" in link["href"], "category link shape")
        number = int(cat_alias(re.search(r"categories/(\d+)", link["href"]).group(1))) - FOLLOWED_CAT_FIRST + 1
        link["href"] = href(link["href"], 1, None)
        if "title" in link:  # only a global bucket names its category
            link["title"] = FOLLOWED_CATEGORY % number

    def item(it):
        exact(it, ("id", "title", "last_post_date", "is_closed", "is_sticky", "links", "type", "href", "is_read",
                   "flag_owntopic", "last_position", "last_post_read_id"), what="item field")
        need(it["type"] == "topic", "unexpected item type")
        links = it["links"]
        exact(links, ("forum", "category", "posts", "last_author", "author"), ("subcategory",), "link field")
        state["item"] += 1
        i = state["item"]
        count = FOLLOWED_REPLIES_BASE + i
        it["id"] = FOLLOWED_TOPIC_FIRST + i - 1
        it["title"] = FOLLOWED_TITLE % i
        day, hour = followed_date(i)
        it["last_post_date"] = "%s-%s-%s %s" % (day[6:], day[3:5], day[:2], hour)
        it["last_position"] = REST_LAST_POSITION_BASE + i
        it["last_post_read_id"] = FOLLOWED_MESSAGE_FIRST + i - 1
        exact(links["forum"], ("linked_type", "type", "href"), what="forum link field")
        kind(links["forum"], "forum")
        need(links["forum"]["href"] == REST_API_PREFIX, "forum href")
        category(links["category"])
        if "subcategory" in links:
            exact(links["subcategory"], ("linked_type", "type", "href"), what="sub-category link field")
            kind(links["subcategory"], "forum_subcategory")
            links["subcategory"]["href"] = href(links["subcategory"]["href"], i, None)
        exact(links["posts"], ("linked_type", "type", "href", "count"), what="posts link field")
        kind(links["posts"], "list")
        links["posts"]["count"] = count
        links["posts"]["href"] = href(links["posts"]["href"], i, count)
        for who in ("last_author", "author"):
            exact(links[who], ("linked_type", "type", "href", "title"), ("tns3",), "author link field")  # no avatar: no tns3
            kind(links[who], "user")
            need(links[who]["href"] is None, "author href")
            need(isinstance(links[who]["title"], str) and isinstance(links[who].get("tns3", ""), str), "author value")
        it["href"] = href(it["href"], i, None)
        return it

    def shape(it):
        """What a parser must tell apart (flags, sub-category, closed, offset beyond the count); no identity."""
        links = it.get("links") if isinstance(it.get("links"), dict) else {}
        count = (links.get("posts") or {}).get("count", 0)
        pos = it.get("last_position", 0)
        return (it.get("is_read"), it.get("flag_owntopic"), "subcategory" in links, it.get("is_closed"),
                it.get("is_sticky"), isinstance(count, int) and isinstance(pos, int) and pos > count)

    def pick(entries, key):
        """REST_KEEP entries: the first of each new shape in document order, then the first others."""
        need(len(entries) >= REST_KEEP, "fewer than %d entries, nothing is published (it would show the real size)" % REST_KEEP)
        chosen, seen = [], set()
        for e in entries:
            if len(chosen) < REST_KEEP and key(e) not in seen:
                seen.add(key(e))
                chosen.append(e)
        for e in entries:
            if len(chosen) < REST_KEEP and all(e is not c for c in chosen):
                chosen.append(e)
        return chosen

    def listing(g, group):
        base = ("page", "results_count", "results_per_page", "resources", "list_type", "type", "href")
        exact(g, base, ("links",) if group else (), "list field")
        need(g["type"] == "list" and g["list_type"] == "topic" and isinstance(g["resources"], list), "list type word")
        g["resources"] = [item(x) for x in g["resources"]]
        g["results_count"] = g["results_per_page"] = len(g["resources"])
        if "links" in g:
            exact(g["links"], ("category",), what="list link field")
            category(g["links"]["category"])
        g["href"] = href(g["href"], 1, None)
        g["href"] = re.sub(r"\bresults_per_page=\d+", "results_per_page=%d" % g["results_per_page"], g["href"])
        return g

    need(isinstance(doc, dict) and set(doc) == {"resource"}, "document")
    top = doc["resource"]
    exact(top, ("page", "results_count", "results_per_page", "resources", "list_type", "type", "href"), what="list field")
    need(top["type"] == "list" and isinstance(top["resources"], list), "list type word")
    if top["list_type"] == "list":
        need(all(isinstance(g, dict) and isinstance(g.get("resources"), list) and g["resources"]
                 and all(isinstance(it, dict) for it in g["resources"]) for g in top["resources"]), "group shape")
        top["resources"] = [listing(dict(g, resources=[g["resources"][0]]), True)
                            for g in pick(top["resources"], lambda g: shape(g["resources"][0]))]
        top["results_count"] = top["results_per_page"] = len(top["resources"])
    else:
        need(top["list_type"] == "topic" and all(isinstance(it, dict) for it in top["resources"]), "list type")
        top["resources"] = pick(top["resources"], shape)
        listing(top, False)
    out = json.dumps(doc, separators=(",", ":"))
    return out.replace("/", "\\/")


# Alertes Qualitaÿ free text, written by members: the alert title (`nom`, RSS item `<title>`) and each
# reporter's comment. Every word becomes `x`; entities and punctuation stay, so a parser still meets
# the encodings HFR-PROTOCOL §7b B4 is about (#105). The topic title in the RSS description is the
# public HFR subject and is kept like any list page's.
AQ_TEXT_RES = tuple(re.compile(rx, re.I | re.S) for rx in (
    r"(<alerte\b[^>]*?\bnom=\")([^\"]*)(\")",
    r"(<item>\s*<title>)(.*?)(</title>)",
    r"(<li>\s*\[[^\]<>]*\]\s*<b>[^<>]*</b>\s*:)([^<]*)(</li>)",
    # A reporter other than the initiator is printed without `<b>` (`toyo@96c0aea:rss.php:111-123`, `T1071a`, #1071): the
    # comment starts after the first " :", like the name the "AQ RSS reporter" entry of DISCOVER reads.
    r"(<li>\s*\[[^\]<>]*\]\s*(?!<b>)[^<>]*?\s:)([^<]*)(</li>)"))
AQ_WORD = "x"


def mask_aq_text(value):
    """`value` with every word replaced by AQ_WORD, entities and punctuation kept."""
    # Zero-width characters go too: inside a word they would split it into several `x`.
    value = re.sub("[%s]" % ZERO_WIDTH, "", value)
    return "".join(part if re.fullmatch(r"&#?\w+;", part) else re.sub(r"\w+", AQ_WORD, part)
                   for part in re.split(r"(&#?\w+;)", value))


def is_aq_document(text):
    """An Alertes Qualitaÿ feed (RSS) or per-topic list (XML): only those get the AQ text masking."""
    head = text.lstrip("\ufeff \t\r\n")[:400]
    return head.startswith("<?xml") and bool(re.search(r"<alertes\b|Alertes Qualita", head))


def anonymize_aq_text(text):
    """Mask the member-written free text of an Alertes Qualitaÿ feed or list (no-op on other files)."""
    if not is_aq_document(text):
        return text
    for rx in AQ_TEXT_RES:
        text = rx.sub(lambda m: m.group(1) + mask_aq_text(m.group(2)) + m.group(3), text)
    return text


def anonymize_profile_fields(text):
    """Replace the public-profile value cells (personal rows, dates, counters, transaction counts)."""
    if not PROFILE_PAGE_RE.search(text):
        return text
    text = PROFILE_ROW_RE.sub(lambda m: m.group(1) + profile_field_value(m.group(2), m.group(3)) + m.group(4), text)
    return PROFILE_TRANSACTIONS_RE.sub(lambda m: m.group(1) + "0" + m.group(3), text)


PARA_OPEN_RE = re.compile(r"<(\w+)\b[^>]*\bid=([\"'])para[^\"']*\2[^>]*>", re.I)
# Where a signature or mood ends is HFR's structure, not the member's markup (#763): a member's unbalanced `</span>`,
# `</div>` or `<div>` would end or extend a depth count. Each is followed by HFR markup a member cannot write (whole
# corpus, 2026-11-11): a signature by `</span></div></td></tr></table>` then the next message table, the page's
# `tr.cBackHeader` footer or a `<script>`; a mood (470 of 470) by the avatar div, the transactions link or the message
# cell. The block runs to the last `</span>` before that boundary.
PERSONAL_BOUNDARIES = {
    SIGNATURE_PLACEHOLDER: re.compile(r"<table\b[^>]*\bclass=[\"']messagetable[\"']|<tr\b[^>]*\bclass=[\"']cBackHeader\b"
                                      r"|<script\b", re.I),
    "Mood removed.": re.compile(r"<div\b[^>]*\bclass=[\"']avatar_center[\"']|<span\b[^>]*\bclass=[\"']TransactionsReportsLink"
                                r"[\"']|<td\b[^>]*\bclass=[\"']messCase2[\"']", re.I),
}
SPAN_END_RE = re.compile(r"</span\s*>", re.I)
# What HFR prints from a block's last `</span>` to what follows it (whole corpus, 2026-11-11, #797): a signature closes
# its para div, message cell, row and table, then the boundary, maybe after a `<br />` or the footer's layout-only table;
# a mood is followed by an optional `<br/>`, the transactions link, the avatar, then the end of its cell and the message
# cell. Anything else (a boundary printed while the block's cell is still open, an HFR element the boundary list does not
# know, text) is a shape this redactor does not cover: it raises instead of cutting or keeping it silently.
PERSONAL_TAILS = {
    SIGNATURE_PLACEHOLDER: re.compile(r"</span\s*>\s*</div\s*>\s*</td\s*>\s*</tr\s*>\s*</table\s*>(?:\s|<br\s*/?>)*"
                                      r"(?:<table(?:\s+(?:cellspacing|cellpadding|width)=\"\d+%?\")+\s*>\s*)?", re.I),
    # The link and the avatar are pinned to the one shape the corpus prints (24 links, 71 avatars): a member forging them
    # inside the mood must not carry a value through an attribute (#797 review).
    "Mood removed.": re.compile(r"</span\s*>\s*(?:<br\s*/?>\s*<span class=\"TransactionsReportsLink\"><a href=\""
                                r"/transactions_reports\.php\?config=hfr\.inc&amp;cat=\d+&amp;id_user=\d+\"\s+onclick=\""
                                r"window\.open\(this\.href,'TransactionsReports','toolbar=no,scrollbars=yes,resizable=yes,"
                                r"width=\d+,height=\d+,left=\d+,top=\d+'\); return false\"\s*>Transactions \(\d+\)</a\s*>"
                                r"</span\s*>\s*)?(?:<div class=\"avatar_center\" style=\"clear:both\">(?:<img src=\""
                                r"https://forum-images\.hardware\.fr/images/mesdiscussions-\d+\.(?:jpg|png|gif)\" alt=\"[^\"<>]*\"\s*/?>)?"
                                r"</div\s*>\s*)?</td\s*>\s*"),
}
MESSAGE_CELL_RE = re.compile(r"<td\b[^>]*\bclass=[\"']messCase2[\"']", re.I)
MESSAGE_TABLE_RE = re.compile(r"<table\b[^>]*\bclass=[\"']messagetable[\"']", re.I)
# A document or a message table: a block there always has HFR's boundary after it. A bare fragment (unit tests only, no
# corpus file) keeps the depth count.
PAGE_RE = re.compile(r"<(?:html|body)\b|" + MESSAGE_TABLE_RE.pattern, re.I)


def _personal_blocks(text, open_re, placeholder):
    """Yield (inner_start, inner_end) of every personal block. Every opening counts: a depth count run past a boundary
    must not hide the next message's block."""
    page = PAGE_RE.search(text) is not None
    for m in open_re.finditer(text):
        tag_re = re.compile(r"<(/?)%s\b[^>]*>" % re.escape(m.group(1)), re.I)
        depth, end = 1, len(text)
        for t in tag_re.finditer(text, m.end()):
            depth += -1 if t.group(1) else 1
            if depth == 0:
                end = t.start()
                break
        yield m.end(), _personal_block_end(text, m.end(), end, placeholder, page, line_of(text, m.start()))


def _personal_block_end(text, start, end, placeholder, page, line):
    """The end of a personal block's content: the last `</span>` before HFR's next boundary, else the depth count. Raises
    when what follows that `</span>` is not HFR's own tail (#797)."""
    what = "signature" if placeholder == SIGNATURE_PLACEHOLDER else "mood"
    b = PERSONAL_BOUNDARIES[placeholder].search(text, start)
    if b is None:
        if page:
            raise AnonymizeError("line %d: no HFR element after a %s; extend the anonymizer" % (line, what))
        return end
    last = None
    for last in SPAN_END_RE.finditer(text, start, b.start()):
        pass
    if last is None:
        if page:
            raise AnonymizeError("line %d: a %s never closed before HFR's next element; extend the anonymizer" % (line, what))
        return end
    # A signature's tail runs to its boundary; a mood's, through the avatar or transactions link, to the message cell.
    stop = b.start() if what == "signature" else next((c.start() for c in MESSAGE_CELL_RE.finditer(text, last.start())),
                                                      len(text) + 1)
    if stop > len(text) or not PERSONAL_TAILS[placeholder].fullmatch(text, last.start(), stop):
        raise AnonymizeError("line %d: unexpected markup after a %s (HFR boundary in the member's markup, or an element "
                             "the boundary list does not know); extend the anonymizer" % (line, what))
    if what == "mood":
        # One message cell per message (whole corpus): a second one before the next message table means the first was
        # printed by the member, after closing the author cell.
        cell, table = MESSAGE_CELL_RE.search(text, stop + 1), MESSAGE_TABLE_RE.search(text, stop)
        if cell is not None and (table is None or cell.start() < table.start()):
            raise AnonymizeError("line %d: a second message cell after a mood; extend the anonymizer" % line)
    return last.start()

# Member pseudos other than the operator's: every position where HFR prints one (live, LOT-001
# corpus; legacy selectors: ParseMessagesOperation.m:149 author `b.s2`, :380 profile link, :200-220
# quotes). Entry: (label, regex, group, mode). Modes say how the group holds the name:
#   name   the group is the (HTML-escaped) name        inner  names are the text nodes of the group
#   param  %-encoded URL parameter value               list   comma-separated names
#   same   link text, a name only when it equals the URL parameter in group 1
#   smiley personal smiley code, smileypath its image  json   JSON string value
_E = r"(?:é|&eacute;|&#0*233;)"
_AGRAVE = r"(?:à|&agrave;|&#0*224;)"
_Q = r"[\"']"
# `util`: the member whose colours the colour page /setperso.php shows (live R1096a, #1096).
_PARAMS = r"(?:spseudo|pseudo|newdest|dest|auteur|util)"
DISCOVER = tuple((label, re.compile(rx, re.I | re.S), group, mode) for label, rx, group, mode in (
    # Topic and MP pages: the author cell; `b.s2` elsewhere (poll question) is not a member.
    ("post author", r"<td\b[^>]*\bclass=%smessCase1%s[^>]*>(?:(?!</td>).)*?<b\b[^>]*\bclass=%ss2%s[^>]*>(.*?)</b>"
     % (_Q, _Q, _Q, _Q), 1, "inner"),
    # `table.oldcitation` without a link (live R1739a, #1739): `<b class="s1">X a écrit </b> :`, the colon after the `b`.
    ("quote header", r">\s*([^<>]{1,80}?)\s+a\s+%scrit\s*(?:</b>\s*)?:" % _E, 1, "name"),
    # By position (#1739): the header `b.s1` of a quote table, whatever its shape (linked or not, « a écrit » or not, the
    # colon inside or after the `b`, the name in an inner tag; live R1739a). `Citation :` is no member (`decode_name`).
    ("quote header (position)", r"<table\b[^>]*\bclass=%s(?:citation|oldcitation|quote|oldquote)%s[^>]*>\s*(?:<tbody\b[^>]*>\s*)?"
     r"<tr\b[^>]*>\s*<td\b[^>]*>\s*<b\b[^>]*\bclass=%ss1%s[^>]*>(.*?)</b>" % (_Q, _Q, _Q, _Q), 1, "header"),
    ("edit notice", r"%sdit%s\s+par\s+([^<>]{1,80}?)\s+le\b" % (_E, _E), 1, "name"),
    # HFR writes raw spaces and apostrophes in these values (live R10, R13u1, a pseudo may even end with
    # `'`): the value runs to `&`, `"`, `<`, `#` or a line end; inside a JS single-quoted string it also
    # stops at the closing `'` (param_value trims it).
    ("url parameter", r"(?<![\w-])%s=((?:[^&\"<>#;\n]|&(?!amp;)#?\w+;){1,120})" % _PARAMS, 1, "param"),
    ("pseudo input", r"<input\b[^>]*\bname=%s%s%s[^>]*\bvalue=([\"'])((?:(?!\1)[^<>])*)\1" % (_Q, _PARAMS, _Q), 2,
     "name"),
    ("pseudo input (value first)", r"<input\b[^>]*\bvalue=([\"'])((?:(?!\1)[^<>])*)\1[^>]*\bname=%s%s%s" % (_Q, _PARAMS, _Q), 2,
     "name"),
    ("profile link", r"<a\b[^>]*\bhref=%s[^\"']*profil-\d+[^\"']*%s[^>]*>([^<]+)</a>" % (_Q, _Q), 1, "name"),
    ("MP link text", r"<a\b[^>]*\bhref=%s[^\"']*?(?:dest|pseudo|util)=([^&\"'#]*)[^\"']*%s[^>]*>([^<]+)</a>" % (_Q, _Q),
     2, "same"),
    # MP list (R13*): unread-by list, multi-correspondent list, recipients, ignore and lock titles.
    ("unread by", r"\btitle=\"[^\"]*?lu par\s*:\s*([^\"]*)\"", 1, "list"),
    ("MP recipients", r"\btitle=\"[^\"]*?Message priv%s pour\s+([^\"]*)\"" % _E, 1, "list"),
    ("MP correspondents", r"<span\b[^>]*\btitle=\"([^\"]*)\"[^>]*>\s*Interlocuteurs multiples", 1, "list"),
    ("ignore list", r"\b(?:title|alt)=\"(?:Mettre|Enlever)\s+([^\"]+?)\s+(?:en\s+|de\s+l(?:'|&#0*39;|&apos;))ignore list",
     1, "name"),
    ("MP to", r"\b(?:title|alt)=\"[^\"]*?message priv%s\s+%s\s+([^\"]+?)\s*\"" % (_E, _AGRAVE), 1, "name"),
    ("contact list", r"\b(?:title|alt)=\"Ajouter\s+([^\"]+?)\s+%s votre liste de contacts" % _AGRAVE, 1, "name"),
    # The same sentences as link text (public profile `a.cLink`, R56a/R56b): a short or common pseudo
    # would escape the free-text pass, so they are positions too.
    ("MP to text", r"<a\b[^>]*>\s*Envoyer un message priv%s\s+%s\s+([^<>]+?)\s*</a>" % (_E, _AGRAVE), 1, "name"),
    ("contact list text", r"<a\b[^>]*>\s*Ajouter\s+([^<>]+?)\s+%s votre liste de contacts" % _AGRAVE, 1, "name"),
    # Topic lists, favourites, search results, MP list: author column and last poster.
    ("list author", r"<td\b[^>]*\bclass=%ssujetCase6\b[^\"']*%s[^>]*>(.*?)</td>" % (_Q, _Q), 1, "inner"),
    ("last poster", r"\bclass=%sTableau%s[^>]*>[^<]*<br\s*/?>\s*<b>(.*?)</b>" % (_Q, _Q), 1, "inner"),
    ("home last poster", r"\bclass=%scatCase3%s[^>]*>(?:(?!</td>).)*?<br\s*/?>\s*<b>par\s+(.*?)</b>" % (_Q, _Q),
     1, "inner"),
    # Reply / quote forms: the review of the last posts under the form.
    ("form review author", r"<td\b[^>]*\bclass=%smessCase1bis%s[^>]*>(.*?)</td>" % (_Q, _Q), 1, "inner"),
    # MP reply and edit forms: the recipient row (`th.repCase1` "Destinataire", live R47u1, R60b).
    ("MP form recipient", r"<th\b[^>]*\bclass=%srepCase1%s[^>]*>\s*Destinataire\s*</th>\s*<td\b[^>]*\bclass=%srepCase2%s"
     r"[^>]*>\s*(?:<span\b[^>]*>)?([^<]*)" % (_Q, _Q, _Q, _Q), 1, "list"),
    ("description author", r"\bAuteur\s*:\s*([^\"<>]{1,80}?)\s+-\s+Page\b", 1, "name"),
    # Personal smileys are named after a member: [:code] / [:code:N] and /images/perso/[N/]code.gif.
    ("personal smiley", r"\[:([^\[\]:<>\"]{1,80}?)(?::\d+)?\]", 1, "smiley"),
    # Codes may hold an apostrophe, kept raw in the double-quoted src (live R53b).
    ("personal smiley in URL", r"%5B%3A((?:(?!%5D|%3A\d)[^&\"'\s<>#]){1,240}?)(?:%3A\d+)?%5D", 1, "smileyparam"),
    ("personal smiley image", r"/images/perso/(?:\d+/)?([^\"<>/?#]+?)\.(?:gif|png|jpe?g)\b", 1, "smileypath"),
    # Personal smiley images print their code again in alt/title (`code`, `code:N`; live raw R55-p5u1, raw R56c = corpus R56b).
    ("personal smiley alt", r"<img\b[^>]*?/images/perso/[^>]*?\balt=\"(?!\[:)([^\"<>\[\]]{1,80}?)(?::\d+)?\"", 1, "smiley"),
    ("personal smiley title", r"<img\b[^>]*?/images/perso/[^>]*?\btitle=\"(?!\[:)([^\"<>\[\]]{1,80}?)(?::\d+)?\"", 1,
     "smiley"),
    # Avatars carry the member's pseudo in alt (public profile, live raw R56c = corpus R56b).
    ("avatar alt", r"<img\b[^>]*?mesdiscussions-\d+\.\w+\"[^>]*?\balt=\"([^\"<>]+)\"", 1, "name"),
    # Public profile page /hfr/profil-N.htm (R56): page title, header, pseudo cell, link to the member's posts.
    ("profile page title", r"<title>\s*([^<]*?)\s+-\s+FORUM HardWare\.fr\s*</title>(?=(?:(?!<body\b).){0,4000}?"
     r"<body\b[^>]*\bid=%sunique__user_page__view_user_profile%s)" % (_Q, _Q), 1, "name"),
    ("profile header", r"<h4\b[^>]*>\s*Informations sur\s*:\s*([^<]+?)\s*</h4>", 1, "name"),
    ("profile pseudo", r"<td\b[^>]*\bclass=%sprofilCase2%s[^>]*>\s*Pseudo(?:&nbsp;|\s)*:\s*</td>\s*"
     r"<td\b[^>]*\bclass=%sprofilCase3%s[^>]*>([^<]*)</td>" % (_Q, _Q, _Q, _Q), 1, "inner"),
    # HFR prints raw spaces in the pseudo here (live, #124), and a pseudo may hold an apostrophe, raw or as an
    # entity (Fable review of batch B): only line breaks, tabs, quotes and URL delimiters end the name.
    ("posts by pseudo path", r"/hfr/recherche/pseudo-((?:[^\"'<>/?#\t\r\n]|'|&#0*39;|&apos;){1,240}?)\.htm\b", 1,
     "path"),
    # REST API (R57*): author objects.
    ("REST author", r"\"(?:last_)?author\"\s*:\s*\{[^{}]*?\"title\"\s*:\s*\"((?:[^\"\\]|\\.)*)\"", 1, "json"),
    # Alertes Qualitaÿ (aq.super-h.fr, T01/T02; legacy AQPlusView.swift, MessagesView.swift): the initiator
    # attribute of the per-topic list, and every reporting member of an RSS item ("[le …] <b>X (initiateur)</b>").
    ("AQ initiator", r"<alerte\b[^>]*?\bpseudoInitiateur=\"([^\"<>]*)\"", 1, "name"),
    ("AQ RSS member", r"<li>\s*\[[^\]<>]*\]\s*<b>\s*([^<>]{1,80}?)(?:\s+\(initiateur\))?\s*</b>", 1, "name"),
    # The other reporters of an item, printed without `<b>` ("[le …] X : comment", `T1071a`, #1071): the name ends at the
    # first " :" (a name holding " : " would leave its end in the comment, which is masked anyway).
    ("AQ RSS reporter", r"<li>\s*\[[^\]<>]*\]\s*(?!<b>)([^<>]{1,80}?)\s+:\s", 1, "name"),
))
SMILEY_MODES = {"smiley", "smileypath", "smileyparam"}
# "smilie perso": the fixed alt of the first personal smiley on a public profile (live raw R56c = corpus R56b).
NOT_A_MEMBER = {"", "publicité", "publicite", "anonyme", REDACTED.lower(), "interlocuteurs multiples", "smilie perso"}
FAKE_NAME_RE = re.compile(r"user\d+$")

# Member ids, mapped through one table per file (operators -> 9000NN, others -> 9100NN): profile
# links, contact-list links, the logged-in header, avatars (also REST `tns3`), quote prefills, and the
# composer's smiley search `find_smilies_timer('hfr.inc',<id>)` (the logged-in member, live R60b).
ID_POSITIONS = tuple(re.compile(rx, re.I) for rx in (
    r"(profil-)(\d+)", r"(\badduser=)(\d+)", r"(\bid_user=)(\d+)", r"(mesdiscussions-)(\d+)",
    r"(\[quotemsg=\d+,\d+,)(\d+)(?=\])", r"(%5Bquotemsg%3D\d+%2C\d+%2C)(\d+)(?=%5D)",
    r"(find_smilies_timer\(\s*'[^']*'\s*,\s*)(\d+)(?=\s*\))",
    # The colour page's theme previews `initexemple<N>()` (live R1096a): taken for a member id, not verified.
    r"(\binitexemple)(\d+)(?=\s*\()"))
FAKE_ID_RE = re.compile(r"9[01]\d{4}$")

# Free-text replacement skips short names and common words (a member called "Le" or "follow" must
# not rewrite prose or `noindex, follow`); those are replaced in structural positions only.
MIN_FREE_TEXT_LEN = 3
COMMON_WORDS = frozenset("""
a à ai au aux avec ce ces cet cette ci comme dans de des du elle elles en est et être eu il ils je la le les leur
leurs lui ma mais me mes moi mon ne ni nos notre nous on ou où par pas peu plus pour qu que qui sa sans se ses si
son sur ta te tes toi ton tous tout toute toutes très tu un une vos votre vous y ça oui non bon bien merci
salut bonjour bonsoir ok lol mdr alors donc car quand comment pourquoi aussi encore jamais toujours ici déjà
the and for are but not you all any can had her was one our out has him his how now see who did its let say
she too use yes no of to in is it on at be by or as an we he if my me so up do go us am hello hi hey thanks
follow nofollow index noindex http https www com net org html htm php gif jpg png css js
var function return this document window new class style script div span table body head title
user users anonymous private content removed subject redacted signature mood
hardware hardwarefr forum hfr prive config inc cat post page sujet topic message messages
""".split())
# Zero-width characters HFR keeps inside some printed pseudos (live R21) but not in their links.
ZERO_WIDTH = "\u200b\u200c\u200d\ufeff"
_ZW_TOKEN = r"(?:[%s]|&#0*(?:8203|8204|8205|65279);|&#x0*(?:200b|200c|200d|feff);)" % ZERO_WIDTH
ZW_TOKEN_RE = re.compile(_ZW_TOKEN, re.I)


def name_key(name):
    """Alias lookup key: lower case, zero-width characters removed."""
    return re.sub("[%s]" % ZERO_WIDTH, "", name).lower()


def encode_payload(text):
    """Obfuscate text: each byte becomes two characters of ALPHABET (high nibble first)."""
    out = []
    for b in text.encode("utf-8", "surrogateescape"):
        out.append(ALPHABET[b >> 4] + ALPHABET[b & 15])
    return "".join(out)


def decode_payload(payload):
    """Reverse of encode_payload; None when the payload is not a printable ASCII string."""
    if len(payload) % 2:
        return None
    raw = bytearray()
    for i in range(0, len(payload), 2):
        hi, lo = ALPHABET.find(payload[i]), ALPHABET.find(payload[i + 1])
        if hi < 0 or lo < 0:
            return None
        raw.append(hi * 16 + lo)
    if not all(0x20 <= b <= 0x7E for b in raw):
        return None
    return raw.decode("ascii")


def iter_tokens(text):
    """Yield (position, prefix, payload, decoded-or-None) for every obfuscated class token.

    Mirrors the legacy guard (ObjCMessageActionsBuilder.m:80-89): only strings longer than 20
    characters are decoded, and a decoded value must look like a URL part (printable ASCII).
    """
    for m in TOKEN_RE.finditer(text):
        prefix, payload = m.group(1), m.group(2)
        decoded = decode_payload(payload) if len(prefix) + len(payload) > 20 else None
        yield m.start(), prefix, payload, decoded, m


def _char_alts(ch):
    # Entities and %-escapes are not covered by re.I, so enumerate both letter cases explicitly.
    alts = [re.escape(ch)]
    for c in sorted({ch, ch.lower(), ch.upper()}):
        if len(c) != 1:
            continue
        cp = ord(c)
        if c == " ":
            alts += [r"\+", "&nbsp;"]
        alts.append("".join("%%%02X" % b for b in c.encode("utf-8")))
        if cp < 256:
            alts.append("%%%02X" % cp)
        alts += ["&#0*%d;" % cp, "&#x0*%x;" % cp]
        if cp > 127:
            alts.append(r"\\u%04x" % cp)  # JSON escape (REST answers)
        # HFR also %-encodes an already entity-escaped pseudo in URLs (dest=a%26%23039%3Bb, live R01).
        alts += ["%%26%%23(?:0*%d|x0*%x)%%3B" % (cp, cp)]
        name = html.entities.codepoint2name.get(cp)
        if name:
            alts += ["&%s;" % name, "%%26%s%%3B" % name]
        if c == "'":
            alts += ["&apos;", "%26apos%3B"]
    return "(?:%s)" % "|".join(dict.fromkeys(alts))


def pseudo_regex(pseudo):
    """Regex matching a pseudo in any mix of raw, %-encoded and HTML-entity forms, case-insensitively."""
    zw = _ZW_TOKEN + "*"
    body = zw.join(_char_alts(c) for c in name_key(pseudo))
    return re.compile(
        r"(?:(?<!\w)|(?<=%[0-9A-Fa-f]{2}))" + body + r"(?!\w)", re.I)


def _attr(tag, name):
    m = re.search(r"\b%s\s*=\s*(?:([\"'])(.*?)\1|([^\s>\"']+))" % name, tag, re.I | re.S)
    if not m:
        return None
    return m.group(2) if m.group(1) else m.group(3)


def _sensitive_input(tag):
    name = (_attr(tag, "name") or "").lower()
    typ = (_attr(tag, "type") or "").lower()
    value = _attr(tag, "value")
    if value is None or value in ("", REDACTED):
        return False
    if name in FIXED_INPUT_NAMES or name in PERSONAL_INPUT_NAMES:
        return True
    if typ == "hidden":
        if name == "sujet" and value == MPSTORAGE_SUBJECT:  # the public MP_NAME constant (fast reply of R60a)
            return False
        return bool(TOKEN_NAME_RE.search(name) or TOKEN_VALUE_RE.fullmatch(value))
    return False


def _smiley_keyword_input(tag):
    """True for a `keyword<slot>` input that still holds a value other than the placeholder."""
    value = _attr(tag, "value")
    return bool(SMILEY_KEYWORD_INPUT_RE.match(_attr(tag, "name") or "")) and value not in (
        None, "", SMILEY_KEYWORD_PLACEHOLDER)


def _find_para_blocks(text, open_re=None):
    """Yield (inner_start, inner_end) of every element whose id starts with `para` (message body),
    or of every element whose start tag matches open_re."""
    open_re = open_re or PARA_OPEN_RE
    pos = 0
    while True:
        m = open_re.search(text, pos)
        if not m:
            return
        tag = m.group(1)
        tag_re = re.compile(r"<(/?)%s\b[^>]*>" % re.escape(tag), re.I)
        depth, end = 1, None
        for t in tag_re.finditer(text, m.end()):
            depth += -1 if t.group(1) else 1
            if depth == 0:
                end = t.start()
                break
        if end is None:
            end = len(text)
        yield m.end(), end
        pos = max(end, m.end())


def _strip_tags(s):
    return html.unescape(re.sub(r"<[^>]*>", "", s)).strip()


def line_of(text, pos):
    """1-based line number of a character offset."""
    return text.count("\n", 0, pos) + 1


def column_of(text, pos):
    """1-based column of a character offset."""
    return pos - text.rfind("\n", 0, pos)


def slug_words(name):
    """The words HFR would print for a name in a topic slug.

    Rules measured on the 341 title/slug pairs of the LOT-001 lists R04, R05a, R05b, R06, R07, R09,
    R27-list and R50b (docs/HFR-PROTOCOL.md "Topic slug"): accents stripped, lower case,
    `_` and non-ASCII punctuation (`’`) deleted (the words around them are joined), any other
    character separates words. HFR then keeps at most 3 words of the title and drops the others
    (short ones, but also some longer ones), so a multi-word name may appear by one word only."""
    plain = unicodedata.normalize("NFKD", name).encode("ascii", "ignore").decode("ascii")
    return [w for w in re.split(r"[^a-z0-9]+", plain.lower().replace("_", "")) if w]


def slug_form(name):
    """How HFR would print a whole name in a topic slug: slug_words joined by `-`."""
    return "-".join(slug_words(name))


def _free_text_name(key):
    """True when a name is specific enough to be replaced in free text, not only in its positions."""
    return len(key) >= MIN_FREE_TEXT_LEN and not key.isdigit() and key not in COMMON_WORDS \
        and key not in NOT_A_MEMBER and not FAKE_NAME_RE.match(key)


def known_member_names(texts):
    """Member names in the structural positions of these pages (not smiley codes), for known_names."""
    probe, names = Anonymizer(Config()), set()
    for text in texts:
        for name, _pos, mode in probe.discover(text):
            if mode not in SMILEY_MODES:
                names.add(name)
        for _pos, _p, _pl, decoded, _m in iter_tokens(text):
            if decoded:
                names.update(n for n, _q, m in probe.discover(decoded) if m not in SMILEY_MODES)
    return names


class AnonymizeError(Exception):
    """The anonymized page would not keep the structure of the original."""


# The storage thread's forms (live R60b edit form; R60a fast reply) repeat the document in `content_form` and in the
# review cells under the form (the `td` after `td.messCase1bis`, "Dernière réponse" and "Vue Rapide"): those copies
# are not message bodies (`para`), so on such a page each one must pass the same document check.
# Attribute order and quotes are free in HTML: both are matched by lookahead.
MPSTORAGE_FORM_RE = re.compile(r"<input\b(?=[^>]*\bname=[\"']sujet[\"'])(?=[^>]*\bvalue=[\"']%s[\"'])[^>]*>"
                               % MPSTORAGE_SUBJECT, re.I)
CONTENT_FORM_RE = re.compile(r"<textarea\b(?=[^>]*\bname=[\"']content_form[\"'])[^>]*>(.*?)</textarea>", re.I | re.S)
REVIEW_BODY_RE = re.compile(r"<td\b[^>]*\bclass=[\"']messCase1bis[\"'][^>]*>.*?</td>\s*<td\b[^>]*>(.*?)</td>", re.I | re.S)


def mpstorage_form_copies(text):
    """(start, end, markup) of the document copies of an MPStorage thread form page (empty textareas skipped)."""
    if not MPSTORAGE_FORM_RE.search(text):
        return []
    return [(m.start(1), m.end(1), markup) for rx, markup in ((CONTENT_FORM_RE, False), (REVIEW_BODY_RE, True))
            for m in rx.finditer(text) if m.group(1).strip()]


# A composer or edit-form page repeats the thread's text twice outside `para` blocks: the `content_form` textarea
# (an edit's stored text, a quote prefill) and the review cell after `td.messCase1bis` ("Vue Rapide"). In private
# mode both are replaced unless the page is the operator's own fixture thread (`fixture-test-N` in the hidden
# `sujet` input or in the visible "Sujet :" header) or the MPStorage thread (checked document by document above).
_SUJET_INPUT_RE = re.compile(r"<input\b(?=[^>]*\bname=[\"']sujet[\"'])[^>]*>", re.I)
_SUJET_VALUE_RE = re.compile(r"\bvalue=([\"'])(.*?)\1", re.I | re.S)
_SUJET_VISIBLE_RE = re.compile(r"<th\b[^>]*\bclass=[\"'][^\"']*\bpadding\b[^\"']*[\"'][^>]*>(?:\s|&nbsp;)*Sujet\s*:\s*(?:<h3>)?([^<]*)", re.I)


def is_fixture_thread(text):
    """True when every thread name the page prints (hidden `sujet` input, visible header) is a fixture thread; False if none."""
    names = [html.unescape(m.group(2)) for tag in _SUJET_INPUT_RE.findall(text)
             for m in [_SUJET_VALUE_RE.search(tag)] if m]
    names += [html.unescape(m.group(1)) for m in _SUJET_VISIBLE_RE.finditer(text)]
    return bool(names) and all(re.fullmatch(r"\s*fixture-test-\d+\s*", n) for n in names)


_TD_TAG_RE = re.compile(r"<(/?)td\b[^>]*>", re.I)
_REVIEW_AUTHOR_RE = re.compile(r"<td\b[^>]*\bclass=[\"']messCase1bis[\"'][^>]*>", re.I)


def _td_end(text, pos):
    """Index of the `</td>` closing the cell whose content starts at pos (nested cells, e.g. a quote table, balanced)."""
    depth = 1
    for m in _TD_TAG_RE.finditer(text, pos):
        depth += -1 if m.group(1) else 1
        if depth == 0:
            return m.start()
    return None


def review_cells(text):
    """(start, end) of the content of every cell after a `td.messCase1bis` cell; both cells may hold markup and quotes."""
    spans = []
    for m in _REVIEW_AUTHOR_RE.finditer(text):
        author_end = _td_end(text, m.end())
        if author_end is None:
            continue
        after = text.index(">", author_end) + 1
        nxt = _TD_TAG_RE.search(text, after)
        if nxt is None or nxt.group(1) or text[after:nxt.start()].strip():
            continue
        end = _td_end(text, nxt.end())
        if end is not None:
            spans.append((nxt.end(), end))
    return spans


def private_form_copies(text):
    """Replace the content_form textarea and the review cell of a form page that is not a fixture thread."""
    if is_fixture_thread(text) or MPSTORAGE_FORM_RE.search(text):
        return text, 0
    spans = [(m.start(1), m.end(1)) for m in CONTENT_FORM_RE.finditer(text)] + review_cells(text)
    parts, last, count = [], 0, 0
    for start, end in sorted(spans):
        inner = text[start:end]
        if start < last or not inner.strip() or _strip_tags(inner).strip() == PRIVATE_PLACEHOLDER:
            continue
        parts += [text[last:start], PRIVATE_PLACEHOLDER]
        last, count = end, count + 1
    return "".join(parts) + text[last:], count


BLANKS = " \t\r\n "
# HFR's trailer after the storage post's paragraph, as a closed grammar over exact byte tokens. Derived from every trailer
# of the committed corpus (#272 round 5, 2026-11-19: 961 post trailers, 301 review cells; no CRLF, entity, case or spacing
# variant exists there, so none is accepted):
#   post      := CLEAR "</p>" [EDITED] [SIGNATURE]
#   review    := CLEAR
#   CLEAR     := '<div style="clear: both;"> </div>'
#   EDITED    := '<div class="edited">' (CITED | "<br />" EDIT | CITED "<br />" EDIT) "</div>"
#   CITED     := LINK "Message cité " N " fois</a>"
#   EDIT      := "Message édité par " NAME " le " dd-mm-yyyy "&nbsp;à&nbsp;" hh:mm:ss
#   SIGNATURE := "<br />" '<span class="signature">' content "</span>", the post's last element; its content is
#                replaced with the kit's placeholder, whatever it holds, framed by HFR's separator and clear div only
#                when the content starts and ends with their exact bytes.
# LINK is HFR's quote link in one of the corpus's two query orders (with or without `subcat`). NAME is normalised
# (entities decoded, U+00A0 read as a space), then aliased through the page's name table; a name that cannot be
# aliased (not a member, already shaped like an alias, holding " le <digit>" or irregular blanks) is refused.
STORAGE_CLEAR = '<div style="clear: both;"> </div>'
STORAGE_SIGNATURE_HEAD = " ---------------\n\t\t\t<br />"
_STORAGE_CITED_RE = re.compile(
    r'<a href="/forum2\.php\?config=hfr\.inc&amp;cat=\d+(?:&amp;subcat=\d+)?&amp;post=\d+&amp;page=\d+&amp;p=\d+'
    r'&amp;sondage=&amp;owntopic=&amp;trash=&amp;trash_post=&amp;print=&amp;numreponse=\d+&amp;quote_only=\d+'
    r'&amp;new=\d+&amp;nojs=\d+" class="cLink" rel="nofollow">Message cité [1-9]\d{0,3} fois</a>', re.ASCII)
_STORAGE_EDIT_RE = re.compile(r"Message édité par ([^<>\r\n\t]{1,100}?)( le \d{2}-\d{2}-\d{4}&nbsp;à&nbsp;"
                              r"\d{2}:\d{2}:\d{2})(?=</div>)", re.ASCII)


class _StorageTrailer:
    """A cursor over the trailer: each step consumes one token of the grammar or refuses."""

    def __init__(self, text):
        self.text, self.pos = text, 0

    def literal(self, token):
        if self.text.startswith(token, self.pos):
            self.pos += len(token)
            return True
        return False

    def pattern(self, rx):
        m = rx.match(self.text, self.pos)
        if m:
            self.pos = m.end()
        return m

    def need(self, token, what):
        if not self.literal(token):
            raise MPStorageDocumentError("MPStorage document: %s expected after the document at offset %d (HFR's "
                                         "trailer grammar); extend the anonymizer" % (what, self.pos))


def rewrite_storage_trailer(rest, kind, alias):
    """rest (what follows the storage document's paragraph: kind "post" in div#para, "review" in the form's review cell)
    rewritten per the grammar above: the notice's name aliased with alias(name) (None refuses it), a signature's content
    replaced. Anything outside the grammar raises MPStorageDocumentError."""
    cur = _StorageTrailer(rest)
    cur.need(STORAGE_CLEAR, "HFR's clear div")
    out = [STORAGE_CLEAR]
    if kind == "post":
        cur.need("</p>", "`</p>`")
        out.append("</p>")
        if cur.literal('<div class="edited">'):
            out.append('<div class="edited">')
            cited = cur.pattern(_STORAGE_CITED_RE)
            if cited:
                out.append(cited.group(0))
            if cur.literal("<br />"):
                edit = cur.pattern(_STORAGE_EDIT_RE)
                if not edit:
                    raise MPStorageDocumentError("MPStorage document: an edited div whose notice is not HFR's; extend "
                                                 "the anonymizer")
                out += ["<br />Message édité par ", html.escape(_storage_notice_alias(edit.group(1), alias)), edit.group(2)]
            elif not cited:
                raise MPStorageDocumentError("MPStorage document: an edited div with neither notice; extend the anonymizer")
            cur.need("</div>", "the end of the edited div")
            out.append("</div>")
        if cur.literal('<br /><span class="signature">'):
            content = rest[cur.pos:-len("</span>")]
            if (not rest.endswith("</span>") or len(rest) - len("</span>") < cur.pos
                    or re.search(r"class=[\"']?signature", content, re.I)):
                raise MPStorageDocumentError("MPStorage document: a signature that is not the post's last element, or "
                                             "a second one; extend the anonymizer")
            # HFR's separator and clear div are kept around the placeholder only in their exact corpus bytes, together.
            framed = content.startswith(STORAGE_SIGNATURE_HEAD) and content.endswith(STORAGE_CLEAR)
            placeholder = (STORAGE_SIGNATURE_HEAD + SIGNATURE_PLACEHOLDER + STORAGE_CLEAR if framed
                           else SIGNATURE_PLACEHOLDER)
            out += ['<br /><span class="signature">', placeholder, "</span>"]
            cur.pos = len(rest)
    elif kind != "review":
        raise ValueError(kind)
    if cur.pos != len(rest):
        raise MPStorageDocumentError("MPStorage document: content after the document that is not HFR's trailer (offset "
                                     "%d); extend the anonymizer" % cur.pos)
    return "".join(out)


def _storage_notice_alias(raw, alias):
    """The alias of the notice's name, read the way a browser shows it; refuses a name the page's table cannot alias."""
    name = html.unescape(raw).replace(" ", " ")
    fake = None if (name != " ".join(name.split()) or re.search(r" le \d", name) or not name.isprintable()) else alias(name)
    if not fake or not FAKE_NAME_RE.fullmatch(fake):
        raise MPStorageDocumentError("MPStorage document: the edit notice names something the anonymizer cannot alias; "
                                     "extend the anonymizer")
    return fake


class MPStorageDocumentError(AnonymizeError):
    """The MPStorage document holds a key or value the anonymizer cannot vouch for."""


def plain_param(raw):
    """A URL parameter value as a name. HFR writes these raw (a `+` may be the pseudo's own), so a value that
    `+`-decoding leaves blank (a pseudo made of `+` signs, one on R1096a's raw page) is read without that step."""
    name = html.unescape(urllib.parse.unquote_plus(raw)).strip()
    return name or html.unescape(urllib.parse.unquote(raw)).strip()


def decode_name(raw, mode):
    """Printed form of a name captured by a DISCOVER group in the given mode."""
    if mode == "json":
        try:
            return json.loads('"%s"' % raw).strip()
        except ValueError:
            return raw.strip()
    if mode == "param":
        return plain_param(html.unescape(raw))
    if mode == "smileyparam":
        return html.unescape(urllib.parse.unquote_plus(raw)).strip()
    if mode == "smileypath":
        return html.unescape(urllib.parse.unquote(raw)).strip()
    if mode == "path":
        return html.unescape(urllib.parse.unquote_plus(html.unescape(raw))).strip()
    if mode == "inner":
        return _strip_tags(raw)
    if mode == "header":
        return quote_header_name(_strip_tags(raw))
    return html.unescape(raw).replace("\xa0", " ").strip()


def quote_header_name(text):
    """The member a quote header's text names (`X a écrit :`, `X :`, `X a écrit`, `X`), "" for HFR's `Citation :`."""
    name = re.sub(r"\s*:\s*$", "", text.replace("\xa0", " "))
    name = re.sub(r"\s+a\s+écrit\s*$", "", name, flags=re.I).strip()
    return "" if name.lower() == "citation" else name


def in_js_string(prefix):
    """True when text ending with prefix is inside a JS single-quoted string of the current attribute."""
    start = max(prefix.rfind('"'), prefix.rfind("<"), prefix.rfind(">"), prefix.rfind("\n"))
    return re.sub(r"\\'", "", prefix[start + 1:]).count("'") % 2 == 1


def param_value(raw, prefix):
    """The parameter value in raw: cut at a closing JS quote when inside a JS string, trailing spaces kept out."""
    if in_js_string(prefix):
        m = re.match(r"(?:\\'|[^'])*", raw)
        raw = m.group(0)
    return raw.rstrip()


def split_list(raw):
    """[(start, end)] of the comma-separated items of raw, item whitespace and trailing ellipsis excluded."""
    out, pos = [], 0
    for part in raw.split(","):
        m = re.match(r"\s*(.*?)\s*(?:…|\.\.\.)?\s*$", part, re.S)
        if m.group(1):
            out.append((pos + m.start(1), pos + m.end(1)))
        pos += len(part) + 1
    return out


def looks_json(text):
    """True for a JSON document (REST answers, meta files)."""
    if text.lstrip()[:1] not in ("{", "["):
        return False
    try:
        json.loads(text)
    except ValueError:
        return False
    return True


# Markup tokens: comments, doctype, tags. Script and style contents are raw text.
TAG_RE = re.compile(r"<!--.*?-->|<![^>]*>|</?[A-Za-z][^<>]*>", re.S)
ATTR_RE = re.compile(r"([^\s\"'<>/=]+)(\s*=\s*)(\"[^\"]*\"|'[^']*'|[^\s\"'>]+)")
RAW_TEXT_TAGS = ("script", "style")
# Attributes whose value is human-readable text (names in it are replaced like in text nodes).
TEXT_ATTRS = {"title", "alt", "value", "placeholder", "content", "label", "summary", "aria-label"}
URL_IN_TEXT_RE = re.compile(r"(?:https?://|www\.)[^\s<>\"']+", re.I)
# In URLs, free-text names are replaced only in internal topic slugs (a topic titled after a member)
# and in external URLs; internal paths and queries keep their words (category paths, parameters are
# structural). The meta files get the same treatment, so final_url keeps matching the page.
SLUG_RE = re.compile(r"(/hfr/(?:[^/\s\"'<>?#]+/)+)([^/\s\"'<>?#]+?)(-sujet_\d+_\d+\.htm)")
EXT_URL_RE = re.compile(r"(?:https?:)?//(?![\w.-]*hardware\.fr(?![\w.-]))[^\s\"'<>]+", re.I)
# Forum and sub-forum list links (`/hfr/<cat>/[<sub>/]liste_sujet-N.htm`, `forum1.php?…cat=`).
LIST_LINK_RE = re.compile(
    r"<a\b[^>]*\bhref=([\"'])(?:https?://forum\.hardware\.fr)?(?:/hfr/[^\"'?#]*/liste_sujet-\d+\.htm|"
    r"/forum1\.php\?(?:(?!\1)(?!%s=)[^#])*)\1" % _PARAMS, re.I)
JSON_STR_RE = re.compile(r"\"((?:[^\"\\]|\\.)*)\"(\s*:)?")
_CLASS_RE = re.compile(r"\bclass\s*=\s*([\"'])([^\"']*)\1", re.I)


def _classes(tag):
    m = _CLASS_RE.search(tag)
    return set(m.group(2).split()) if m else set()


def text_link_kinds(text):
    """{(start, end): kind} for the text segments inside a list link: "category" when it is a sub-forum
    label, `a.cHeader` in the list page's `td.padding` bar (live R04-R07, R27-list: HFR prints category
    names there, never a member), else "list link". Free-text names stay replaced in the second kind."""
    kinds, in_padding, link = {}, False, None
    for kind, start, end in iter_segments(text):
        seg = text[start:end]
        if kind == "tag":
            low = seg.lower()
            if re.match(r"<td\b", low):
                in_padding = "padding" in _classes(seg)
            elif low.startswith("</td"):
                in_padding = False
            elif re.match(r"<a\b", low):
                link = None
                if LIST_LINK_RE.match(seg):
                    link = "category" if in_padding and "cHeader" in _classes(seg) else "list link"
            elif low.startswith("</a"):
                link = None
        elif kind == "text" and link:
            kinds[(start, end)] = link
    return kinds


def iter_segments(text):
    """Yield (kind, start, end): kind is "text", "tag" or "raw" (script/style body, comment)."""
    pos = 0
    while True:
        m = TAG_RE.search(text, pos)
        if not m:
            break
        if m.start() > pos:
            yield "text", pos, m.start()
        tag = m.group(0)
        if tag.startswith("<!"):
            yield "raw", m.start(), m.end()
            pos = m.end()
            continue
        yield "tag", m.start(), m.end()
        pos = m.end()
        name = re.match(r"</?([A-Za-z][\w:-]*)", tag).group(1).lower()
        if name in RAW_TEXT_TAGS and not tag.startswith("</"):
            close = re.compile(r"</%s\s*>" % name, re.I).search(text, pos)
            end = close.start() if close else len(text)
            if end > pos:
                yield "raw", pos, end
            pos = end
    if pos < len(text):
        yield "text", pos, len(text)


def markup_signature(text):
    """Tag names with their attribute names, in order (JSON: the key sequence). Anonymization keeps it."""
    if looks_json(text):
        return [m.group(1) for m in JSON_STR_RE.finditer(text) if m.group(2)]
    sig = []
    for kind, start, end in iter_segments(text):
        if kind == "tag":
            tag = text[start:end]
            name = re.match(r"</?([A-Za-z][\w:-]*)", tag).group(0).lower()
            sig.append((name, tuple(a.group(1).lower() for a in ATTR_RE.finditer(tag, len(name)))))
    return sig


class Config:
    """Operator-local settings: real pseudos (→ user1…), e-mails and profile ids to hide."""

    def __init__(self, pseudos=(), emails=(), profile_ids=(), extra_pseudos=(), own_topics=()):
        self.pseudos = [p for p in pseudos if p]
        # Public topics the operator's accounts started (`own_topics`): their pages are unlinked (OWN_*).
        self.own_topics = [str(t) for t in own_topics if t]
        # Other members' names the operator listed by hand (seen in public prose or titles): replaced
        # in free text of every file like corpus-wide names, without the length/common-word filter.
        self.extra_pseudos = [p for p in extra_pseudos if p and p.strip()]
        self.emails = [e for e in emails if e]
        # A null entry keeps the position (user1 -> 900001, user2 -> 900002) for an unknown id.
        self.profile_ids = ["" if i is None else str(i) for i in profile_ids]

    @classmethod
    def load(cls, path):
        """Load and validate a JSON config file."""
        with open(path, encoding="utf-8") as fh:
            data = json.load(fh)
        for key in ("pseudos", "emails", "profile_ids", "extra_pseudos", "own_topics"):
            if key in data and not isinstance(data[key], list):
                raise ValueError("config key %r must be a list" % key)
        return cls(data.get("pseudos", []), data.get("emails", []), data.get("profile_ids", []),
                   data.get("extra_pseudos", []), data.get("own_topics", []))


class Anonymizer:
    """Stateless across files for the operator's identity, fresh per call for other members."""

    def __init__(self, config, known_names=(), own_ids=()):
        """known_names: member names seen anywhere in the corpus, replaced in free text of every file.
        own_ids: message ids of operator-owned topics across the batch, so every file maps them alike."""
        self.config = config
        self.own_known = set(own_ids)
        self.known = {name_key(n) for n in known_names if _free_text_name(name_key(n))}
        self.known |= {name_key(n) for n in config.extra_pseudos}
        # The operator's pseudos are replaced everywhere by _operators, but a slug spells them differently.
        self.own = {name_key(p) for p in config.pseudos}
        self.names = {}      # name key -> fake name for the current file
        self.free = set()    # name keys also replaced in free text
        self.present = set()  # free name keys printed in the current file
        self.ids = {}        # real member id -> fake id for the current file
        self.stats = {}
        self._regex_cache = {}
        self._free_rx = None

    # -- state ----------------------------------------------------------------
    def _reset(self):
        self.names = {name_key(p): "user%d" % (i + 1) for i, p in enumerate(self.config.pseudos)}
        self.free = set(self.known)
        self.present = set()  # free-text names printed in the current file (their slug words go too)
        self.ids = {pid: str(FAKE_ID_OPERATOR + i) for i, pid in enumerate(self.config.profile_ids) if pid}
        self.stats = {"tokens": 0, "undecoded_tokens": 0, "others": 0, "private_blocks": 0}
        self._free_rx = None
        self.own_ids = {}       # real id (topic or message) -> fake id, only on an own-topic page
        self.own_subjects = []  # subjects read from the page's `sujet` inputs
        self.rest_cats = {}     # real category id -> alias, of a REST flag bucket (the capture's URL follows)

    def _rx(self, pseudo):
        if pseudo not in self._regex_cache:
            self._regex_cache[pseudo] = pseudo_regex(pseudo)
        return self._regex_cache[pseudo]

    def _alias(self, name, free_text=False):
        """Fake name for a member name (assigned on first sight), or None when it is not a member."""
        key = name_key(name)
        if key in NOT_A_MEMBER or FAKE_NAME_RE.match(key) or re.search(r"[<>=]", name) or len(name) > 80:
            return None
        if key not in self.names:
            # An operator pseudo in another spelling (entities, %-escapes) keeps the operator alias.
            own = [i for i, p in enumerate(self.config.pseudos) if self._rx(name_key(p)).fullmatch(name)]
            if own:
                self.names[key] = "user%d" % (own[0] + 1)
                return self.names[key]
            self.names[key] = "user%d" % (len(set(self.names.values())) + 1)
            self.stats["others"] += 1
        if free_text and _free_text_name(key) and key not in self.free:
            self.free.add(key)
            self._free_rx = None
        return self.names[key]

    # -- discovery of other members --------------------------------------------
    def discover(self, text, base=0):
        """Return [(name, pos, mode)] of member names in structural positions, in document order."""
        found = []
        for _label, rx, group, mode in DISCOVER:
            for m in rx.finditer(text):
                raw = m.group(group)
                if mode == "list":
                    for a, b in split_list(raw):
                        found.append((decode_name(raw[a:b], "name"), base + m.start(group) + a, mode))
                    continue
                if mode == "same":
                    if name_key(decode_name(m.group(1), "param")) != name_key(decode_name(raw, "name")):
                        continue
                    mode = "name"
                if mode == "param":
                    raw = param_value(raw, text[max(0, m.start(group) - 400):m.start(group)])
                # `dest` lists several recipients separated by commas: each one is a name.
                if (mode == "param" and text[:m.start(group)].lower().endswith("dest=")) or (
                        mode == "name" and re.search(r"\bname=[\"'](?:new)?dest[\"']", m.group(0), re.I)):
                    for item in decode_name(raw, mode).split(","):
                        found.append((item.strip(), base + m.start(group), mode))
                    continue
                found.append((decode_name(raw, mode), base + m.start(group), mode))
        return sorted((f for f in found if f[0]), key=lambda f: f[1])

    def learn(self, text, extra=()):
        """Assign aliases and fake ids in document order (page, then decoded links at their position)."""
        found = list(self.discover(text))
        id_hits = self._id_hits(text)
        for pos, decoded in extra:
            found += [(n, pos, m) for n, _p, m in self.discover(decoded)]
            id_hits += [(pos, i) for _p, i in self._id_hits(decoded)]
        for name, _pos, mode in sorted(found, key=lambda f: f[1]):
            self._alias(name, free_text=mode not in SMILEY_MODES)
        own = len(self.ids)
        for _pos, rid in sorted(id_hits):
            if rid not in self.ids and rid not in self.ids.values():
                self.ids[rid] = str(FAKE_ID_OTHER + len(self.ids) - own)

    @staticmethod
    def _id_hits(text):
        return [(m.start(2), m.group(2)) for rx in ID_POSITIONS for m in rx.finditer(text)]

    # -- rewriting --------------------------------------------------------------
    def _rewrite(self, raw, mode):
        """New text for a DISCOVER group (raw) holding a name in the given mode."""
        if mode == "list":
            out, last = [], 0
            for a, b in split_list(raw):
                out += [raw[last:a], self._rewrite(raw[a:b], "name")]
                last = b
            return "".join(out) + raw[last:]
        if mode == "inner":
            alias = self._alias(decode_name(raw, "inner"))
            if alias is None:
                return raw
            parts, done = re.split(r"(<[^>]*>)", raw), False
            for i, part in enumerate(parts):
                if part.startswith("<") or not part.strip():
                    continue
                lead, trail = re.match(r"\s*", part).group(0), re.search(r"\s*$", part).group(0)
                parts[i] = "" if done else lead + alias + "".join(ZW_TOKEN_RE.findall(part)) + trail
                done = True
            return "".join(parts)
        if mode == "header":
            name = decode_name(raw, "header")
            alias = self._alias(name) if name else None
            if alias is None:
                return raw
            rx = self._rx(name_key(name))
            parts = re.split(r"(<[^>]*>)", raw)
            for i, part in enumerate(parts):
                if not part.startswith("<") and rx.search(part):
                    parts[i] = rx.sub(lambda m: alias + "".join(ZW_TOKEN_RE.findall(m.group(0))), part, count=1)
                    break
            return "".join(parts)
        alias = self._alias(decode_name(raw, mode))
        if alias is None:
            return raw
        if mode in ("name", "smiley"):
            # The alias is shared; zero-width characters of the original stay, right after it.
            return alias + "".join(ZW_TOKEN_RE.findall(raw))
        return alias

    def _rewrite_dest(self, raw):
        """A `dest` URL value holds several recipients separated by a comma (`,` or `%2C`): alias each one."""
        out = []
        for part in re.split(r"(%2C|,)", raw, flags=re.I):
            m = re.fullmatch(r"((?:\+|%20|\s)*)(.*?)((?:\+|%20|\s)*)", part, re.S | re.I)
            if part.lower() in ("%2c", ",") or not m.group(2):
                out.append(part)
            else:
                out.append(m.group(1) + self._rewrite(m.group(2), "param") + m.group(3))
        return "".join(out)

    def _structural(self, s):
        """Replace the names of every DISCOVER position."""
        for _label, rx, group, mode in DISCOVER:
            def sub(m, group=group, mode=mode):
                raw = m.group(group)
                if mode == "same":
                    param, text = decode_name(m.group(1), "param"), decode_name(raw, "name")
                    if name_key(param) != name_key(text) and self.names.get(name_key(text)) != name_key(param):
                        return m.group(0)
                    mode = "name"
                start, end = m.start(group) - m.start(), m.end(group) - m.start()
                if mode == "param":
                    raw = param_value(raw, m.string[max(0, m.start(group) - 400):m.start(group)])
                    end = start + len(raw)
                    if m.group(0)[:start].lower().endswith("dest="):
                        return m.group(0)[:start] + self._rewrite_dest(raw) + m.group(0)[end:]
                elif mode == "name" and re.search(r"\bname=[\"'](?:new)?dest[\"']", m.group(0), re.I):
                    return m.group(0)[:start] + self._rewrite(raw, "list") + m.group(0)[end:]
                return m.group(0)[:start] + self._rewrite(raw, mode) + m.group(0)[end:]
            s = rx.sub(sub, s)
        return s

    def _operators(self, s):
        for i, p in enumerate(self.config.pseudos):
            fake = "user%d" % (i + 1)
            s = self._rx(name_key(p)).sub(lambda m, f=fake: f + "".join(ZW_TOKEN_RE.findall(m.group(0))), s)
        return s

    def _free_regex(self):
        if self._free_rx is None:
            self._free_rx = self._regex_cache.get(frozenset(self.free))
        if self._free_rx is None:
            keys = sorted(self.free, key=len, reverse=True)
            bodies = [(_ZW_TOKEN + "*").join(_char_alts(c) for c in k) for k in keys]
            self._free_rx = re.compile(r"(?:(?<!\w)|(?<=%[0-9A-Fa-f]{2}))(?:" + "|".join(bodies)
                                       + r")(?!\w)", re.I)
            self._regex_cache[frozenset(self.free)] = self._free_rx
        return self._free_rx

    def _free_key(self, got):
        """The free name key a match of the free-text regex stands for."""
        norm = re.sub(r"\\u([0-9a-fA-F]{4})", lambda u: chr(int(u.group(1), 16)), got)
        key = name_key(html.unescape(urllib.parse.unquote_plus(norm)).replace("\xa0", " "))
        if key not in self.free:
            key = next(k for k in self.free if self._rx(k).fullmatch(got))
        return key

    def _note_present(self, text):
        """Record the free and operator names printed anywhere in text (over-inclusive on purpose: slugs only)."""
        if self.free:
            self.present |= {self._free_key(m.group(0)) for m in self._free_regex().finditer(text)}
        self.present |= {k for k in self.own if self._rx(k).search(text)}

    def _free_sub(self, s):
        """Replace the free-text names in s (no URL handling)."""
        if not self.free:
            return s

        def sub(m):
            got = m.group(0)
            key = self._free_key(got)
            fake = self._alias(key) if key not in self.names else self.names[key]
            return fake + "".join(ZW_TOKEN_RE.findall(got))
        return self._free_regex().sub(sub, s)

    def _free_text(self, s):
        """Replace the free-text names in a text node or text attribute; URLs in it as _free_urls."""
        out, pos = [], 0
        for u in URL_IN_TEXT_RE.finditer(s):
            out += [self._free_sub(s[pos:u.start()]), self._free_urls(u.group(0))]
            pos = u.end()
        return "".join(out) + self._free_sub(s[pos:])

    def _slug_sub(self, s):
        """Replace free-text names in a topic slug, where they are lower case with `-` separators.

        A name printed in this file also has each of its specific words replaced on its own: HFR keeps
        at most 3 title words in a slug, so `[Ab Cdef] colo en cours` may become `cdef-cours-2018`
        (live R07). Other corpus-wide names are replaced in their whole slug form only."""
        key = ("slug", frozenset(self.free), frozenset(self.present))
        if key not in self._regex_cache:
            forms = {}
            for k in sorted(self.free | self.own):
                form = slug_form(k)
                if len(form) >= MIN_FREE_TEXT_LEN:
                    forms.setdefault(form, k)
            for k in sorted(self.present):
                for word in slug_words(k):
                    if _free_text_name(word):
                        forms.setdefault(word, k)
            rx = re.compile(r"(?<![a-z0-9])(%s)(?![a-z0-9])" % "|".join(
                re.escape(f) for f in sorted(forms, key=len, reverse=True)), re.I) if forms else None
            self._regex_cache[key] = (rx, forms)
        rx, forms = self._regex_cache[key]
        if rx is None:
            return s
        return rx.sub(lambda m: self.names.get(forms[m.group(1).lower()]) or self._alias(forms[m.group(1).lower()]), s)

    def _free_urls(self, s):
        """Free-text names inside internal topic slugs and external URLs of s."""
        if not self.free and not self.own:
            return s
        s = SLUG_RE.sub(lambda m: m.group(1) + self._slug_sub(self._free_sub(m.group(2))) + m.group(3), s)
        return EXT_URL_RE.sub(lambda m: self._free_sub(m.group(0)), s)

    def _per_segment(self, text):
        """Operator pseudos in every value and text; free-text names in text nodes and text attributes."""
        if looks_json(text):
            key = [None]

            def jsub(m):
                if m.group(2):
                    key[0] = m.group(1)
                    return m.group(0)
                val = self._operators(m.group(1))
                val = self._free_urls(val) if key[0] in ("href", "tns3") else self._free_text(val)
                return '"%s"' % val
            return JSON_STR_RE.sub(jsub, text)
        out, links = [], text_link_kinds(text)
        for kind, start, end in iter_segments(text):
            seg = text[start:end]
            if kind == "text":
                seg = self._operators(seg)
                # A sub-forum label is a category name ("Big <word>"), never a member: kept as printed.
                if links.get((start, end)) != "category":
                    seg = self._free_text(seg)
            elif kind == "raw":
                seg = self._operators(seg)
            else:
                name = re.match(r"</?[A-Za-z][\w:-]*", seg).group(0)

                def asub(a):
                    val = a.group(3)
                    q = val[0] if val[:1] in ("'", '"') else ""
                    inner = val[1:-1] if q else val
                    inner = self._operators(inner)
                    if a.group(1).lower() in TEXT_ATTRS:
                        inner = self._free_text(inner)
                    else:
                        inner = self._free_urls(inner)
                    return a.group(1) + a.group(2) + q + inner + q
                seg = name + ATTR_RE.sub(asub, seg[len(name):])
            out.append(seg)
        return "".join(out)

    def _own_start(self, text, context=""):
        """On a page of an operator-owned topic: build its id table and replace subject, texts and title."""
        # `context` (a capture's URL and request body) can name the topic when the page does not (an AQ list).
        topics = own_topics_in(text + "\n" + context, self.config.own_topics)
        if not topics:
            return text
        for t in topics:
            self.own_ids[t] = str(OWN_TOPIC_FIRST + self.config.own_topics.index(t))
        msgs = set(self.own_known)
        for rx in OWN_MESSAGE_ID_RES:
            msgs.update(rx.findall(text))
        for i, mid in enumerate(sorted(msgs, key=int)):
            self.own_ids.setdefault(mid, str(OWN_MESSAGE_FIRST + i))
        subjects = {html.unescape(m.group(2)) for m in OWN_SUBJECT_INPUT_RE.finditer(text)}
        self.own_subjects = sorted(subjects - {""}, key=len, reverse=True)
        # A list (forum list, favourites, search results) prints the title in the title cell's `a.cCatTopic`; it is
        # replaced at that position, before any pseudo rewriting (the page links of `td.sujetCase4` are not titles).
        text = SUBJECT_RE.sub(lambda m: m.group(1) + OWN_SUBJECT + m.group(3) if own_topics_in(m.group(1), topics)
                              else m.group(0), text)
        # Search results add the matching message under the title, in the same cell (`div.citation`): every text
        # after the title link of an own topic's cell is replaced.
        text = OWN_TITLE_CELL_RE.sub(lambda m: m.group(1) + _own_cell_tail(m.group(2)) + m.group(3)
                                     if own_topics_in(m.group(1) + m.group(2), topics) else m.group(0), text)
        parts, last = [], 0
        for start, end in _find_para_blocks(text):
            if start < last:
                continue
            parts += [text[last:start], OWN_TEXT]
            last = end
        text = "".join(parts) + text[last:]
        parts, last = [], 0
        for start, end in _find_para_blocks(text, OWN_REVIEW_OPEN_RE):
            parts += [text[last:start], OWN_TEXT]
            last = end
        text = "".join(parts) + text[last:]
        text = OWN_RELATED_RE.sub(lambda m: m.group(1) + _own_related(m.group(2)) + m.group(3), text)
        text = OWN_TEXTAREA_RE.sub(lambda m: m.group(1) + _own_lines(m.group(2)) + m.group(3), text)
        text = OWN_DESCRIPTION_RE.sub(lambda m: m.group(1) + m.group(2) + OWN_TEXT + m.group(2), text)
        return OWN_TITLE_RE.sub(lambda m: m.group(1) + OWN_SUBJECT + m.group(3), text, count=1)

    def _own(self, s):
        """Own-topic ids, slugs, subjects and dates (pages, decoded links, URLs and metas of that page)."""
        if not self.own_ids:
            return s
        for t in self.config.own_topics:
            if t in self.own_ids:
                s = re.sub(r"(/)[^/\"'<>\s?#]*?-sujet_%s(?=_)" % t, r"\g<1>%s-sujet_%s" % (OWN_SLUG, t), s)
                # A permalink inside a form-encoded body (AQ `post_url`): category and sub-category go with the slug.
                s = re.sub(r"(%%2Fhfr%%2F)(?:[^%%&\"'<>\s]+?%%2F){1,2}[^%%&\"'<>\s]*?-sujet_%s(?=_)" % t,
                           r"\g<1>%s%%2F%s%%2F%s-sujet_%s" % (OWN_CATEGORY, OWN_SUBCATEGORY, OWN_SLUG, t), s, flags=re.I)
                s = re.sub(r"(%%2F)[^%%&\"'<>\s]*?-sujet_%s(?=_)" % t, r"\g<1>%s-sujet_%s" % (OWN_SLUG, t), s, flags=re.I)
        # A saved request body (form-encoded): the posted text keeps its line structure only.
        s = OWN_BODY_TEXT_RE.sub(lambda m: m.group(1) + urllib.parse.quote_plus(
            _own_lines(urllib.parse.unquote_plus(m.group(2)))), s)
        s = OWN_BODY_SUBJECT_RE.sub(lambda m: m.group(1) + urllib.parse.quote_plus(OWN_SUBJECT), s)
        s = OWN_BODY_ALERT_TITLE_RE.sub(lambda m: m.group(1) + urllib.parse.quote_plus(OWN_ALERT_TITLE), s)
        for subject in self.own_subjects:
            for form, fake in ((subject, OWN_SUBJECT), (html.escape(subject), OWN_SUBJECT),
                               (html.escape(subject, quote=False), OWN_SUBJECT),
                               (subject.replace("'", "&#039;"), OWN_SUBJECT),
                               (urllib.parse.quote_plus(subject), urllib.parse.quote_plus(OWN_SUBJECT))):
                s = s.replace(form, fake)
        for real, fake in sorted(self.own_ids.items(), key=lambda kv: -len(kv[0])):
            s = re.sub(r"(?<!\d)%s(?!\d)" % real, fake, s)
        s = OWN_DATE_RE.sub(OWN_DATE, s)
        s = OWN_TIME_RE.sub(lambda m: m.group(1) + "00:00" + (":00" if m.group(2) else ""), s)
        return OWN_HTTP_DATE_RE.sub(OWN_HTTP_DATE, s)

    def _secrets(self, s):
        """Tokens, cookies, e-mails, IPs, member ids and personal profile fields."""
        s = self._own(s)
        def inp(m):
            tag = m.group(0)
            if _smiley_keyword_input(tag):
                return VALUE_RE.sub(lambda v: v.group(1) + (v.group(2) or '"') + SMILEY_KEYWORD_PLACEHOLDER
                                    + (v.group(2) or '"'), tag, count=1)
            if not _sensitive_input(tag):
                return tag
            return VALUE_RE.sub(lambda v: v.group(1) + (v.group(2) or "") + REDACTED + (v.group(2) or ""), tag, count=1)
        s = INPUT_RE.sub(inp, s)
        s = HASH_RE.sub(lambda m: m.group(1) + REDACTED if m.group(2) != REDACTED else m.group(0), s)
        s = COOKIE_RE.sub(
            lambda m: m.group(0) if m.group(2).lower() in COOKIE_OK else m.group(1) + "=" + REDACTED, s)
        for e in self.config.emails:
            s = re.sub(re.escape(e), EMAIL_PLACEHOLDER, s, flags=re.I)
        s = EMAIL_RE.sub(EMAIL_PLACEHOLDER, s)
        s = IP_RE.sub(lambda m: m.group(0) if m.group(0).startswith("192.0.2.") else IP_PLACEHOLDER, s)

        def fake_id(m):
            rid = m.group(2)
            if rid in self.ids.values():
                return m.group(0)
            if rid not in self.ids:
                own = len([p for p in self.config.profile_ids if p])
                self.ids[rid] = str(FAKE_ID_OTHER + len(self.ids) - own)
            return m.group(1) + self.ids[rid]
        for rx in ID_POSITIONS:
            s = rx.sub(fake_id, s)
        for i, pid in enumerate(self.config.profile_ids):
            if len(pid) >= MIN_BARE_ID_DIGITS:
                s = re.sub(r"(?<!\d)%s(?!\d)" % pid, str(FAKE_ID_OPERATOR + i), s)
        s = PERSONAL_SELECT_RE.sub(lambda m: m.group(1) + SELECTED_RE.sub("", m.group(2)) + m.group(3), s)
        return s

    def redact_text(self, s, free_text=False):
        """Redact a URL, a request body or a short text with the current tables (no markup handling)."""
        s = self._structural(s)
        s = self._operators(s)
        s = self._free_text(s) if free_text else self._free_urls(s)
        return self._secrets(s)

    def _alias_storage_document(self, raw, kind):
        """The MPStorage document held by raw with its personal positions aliased. kind: "post" (div#para, HTML),
        "review" (the form's review cell, HTML) or "form" (the `content_form` textarea, plain text)."""
        # Legacy reads the first <p> of the message (`MPStorage.m:882`); HFR's trailer (clear div, `div.edited`,
        # signature) follows it inside div#para (a div ends a <p> for legacy's parser), so only that span is the document.
        markup = kind != "form"
        offset, limit = 0, len(raw)
        if kind == "post":
            para = re.search(r"<p\b[^>]*>", raw, re.I)
            if not para or raw[:para.start()].strip(BLANKS) or para.group(0) != "<p>":
                raise MPStorageDocumentError("MPStorage document: no bare <p>, or text before it; extend the anonymizer")
            offset = para.end()
        if markup:
            stop = re.compile(r"</p\b|<div\b|<table\b", re.I).search(raw, offset)
            limit = stop.start() if stop else len(raw)
        first, last = raw.find("{", offset, limit), raw.rfind("}", offset, limit)
        if first < 0 or last < first:
            raise MPStorageDocumentError("MPStorage document: not a JSON document; extend the anonymizer")
        # Fail closed: nothing but blanks around the braces, and after the paragraph only HFR's trailer (its grammar).
        if raw[offset:first].strip(BLANKS) or raw[last + 1:limit].strip(BLANKS):
            raise MPStorageDocumentError("MPStorage document: text around the document; extend the anonymizer")
        # The notice's name is a member position: aliased like the page-wide "edit notice" position (free text too).
        rest = (rewrite_storage_trailer(raw[limit:], kind, lambda name: self._alias(name, free_text=True)) if markup
                else raw[limit:])
        region = raw[first:last + 1]
        decoded = html.unescape(re.sub(r"<[^>]*>", "", region) if markup else region)
        try:
            aliased = mpstorage_doc.alias_document(decoded, self._alias)
        except mpstorage_doc.DocumentError as e:
            raise MPStorageDocumentError("MPStorage document: %s; extend the anonymizer" % e) from e
        # The paragraph is written back as plain escaped text: markup inside it (a rendered smiley) is dropped.
        if aliased == decoded and "<" not in region and rest == raw[limit:]:
            return raw
        return (raw[:first] + html.escape(aliased, quote=False).replace('"', "&#034;") + raw[last + 1:limit] + rest)

    def anonymize(self, text, private=False, url=None, context=""):
        """Return the anonymized page. Mapping of other members is consistent within this call."""
        self._reset()
        text = self._own_start(text, context)
        private = private or page_is_private(text)
        text = alias_followed_lists(text)
        text = alias_rest_buckets(text, self.rest_cats, url)
        if private:
            parts, last = [], 0
            keep_first = bool(MPSTORAGE_HEADER_RE.search(text))
            for start, end, markup in sorted(mpstorage_form_copies(text), reverse=True):
                text = text[:start] + self._alias_storage_document(text[start:end], "review" if markup else "form") + text[end:]
            for start, end in _find_para_blocks(text):
                if start < last:
                    continue
                if keep_first and "{" not in _strip_tags(text[start:end]):
                    # Any member can send an MP with the storage subject (#1203, R1203b): a first post holding no JSON
                    # at all is an ordinary private body, replaced like the others (a JSON-looking one stays fail-closed).
                    keep_first = False
                if keep_first:
                    keep_first = False
                    parts += [text[last:start], self._alias_storage_document(text[start:end], "post")]
                    last = end
                    continue
                parts += [text[last:start], PRIVATE_PLACEHOLDER]
                last = end
                self.stats["private_blocks"] += 1
            text = "".join(parts) + text[last:]
            text, copies = private_form_copies(text)
            self.stats["private_blocks"] += copies
            text = SUBJECT_RE.sub(lambda m: m.group(0) if KEEP_SUBJECT_RE.match(_strip_tags(m.group(2)))
                                  else m.group(1) + PRIVATE_SUBJECT + m.group(3), text)
            text, _n = private_thread_subjects(text)
        for open_re, placeholder in PERSONAL_BLOCKS:
            parts, last = [], 0
            for start, end in _personal_blocks(text, open_re, placeholder):
                if start < last:
                    continue
                kept = signature_placeholder(text[start:end]) if placeholder == SIGNATURE_PLACEHOLDER else placeholder
                parts += [text[last:start], kept]
                last = end
            text = "".join(parts) + text[last:]
        text = anonymize_profile_fields(text)
        text = anonymize_aq_text(text)
        if self.own_ids and is_aq_document(text):
            # The alert the operator just created is tied to the own topic: its AQ id goes too.
            text = re.sub(r"(<alerte\b[^>]*?\bid=\")(\d+)(\")", lambda m: m.group(1) + str(OWN_ALERT_FIRST) + m.group(3), text, count=1) \
                if text.count("<alerte ") == 1 else text
        # Dropping `selected` from personal fields is an intended markup change too: do it first.
        text = PERSONAL_SELECT_RE.sub(lambda m: m.group(1) + SELECTED_RE.sub("", m.group(2)) + m.group(3), text)
        before = markup_signature(text)
        tokens = list(iter_tokens(text))
        self.learn(text, [(pos, dec) for pos, _p, _pl, dec, _m in tokens if dec is not None])
        self._note_present(text)
        for _pos, _p, _pl, dec, _m in tokens:
            if dec is not None:
                self._note_present(dec)
        # Obfuscated links: decode, redact, re-encode with the same prefix.
        out, last = [], 0
        for _pos, prefix, _payload, decoded, m in tokens:
            if decoded is None:
                self.stats["undecoded_tokens"] += 1
                continue
            out += [text[last:m.start()], prefix, encode_payload(self.redact_text(decoded))]
            last = m.end()
            self.stats["tokens"] += 1
        text = "".join(out) + text[last:]
        text = self._secrets(self._per_segment(self._structural(text)))
        after = markup_signature(text)
        if after != before:
            diff = next((i for i, (a, b) in enumerate(zip(before, after)) if a != b), min(len(before), len(after)))
            raise AnonymizeError("markup changed at tag #%d (%d tags before, %d after)" % (diff, len(before), len(after)))
        return text

    def anonymize_meta(self, meta):
        """Anonymize capture metadata with the tables of the page anonymized last (same aliases)."""
        def walk(v, key=None):
            if isinstance(v, dict):
                return {k: walk(x, k) for k, x in v.items()}
            if isinstance(v, list):
                return [walk(x, key) for x in v]
            if isinstance(v, str):
                v = REST_BUCKET_URL_RE.sub(lambda m: m.group(1) + self.rest_cats.setdefault(
                    m.group(2), str(FOLLOWED_CAT_FIRST + len(self.rest_cats))) + m.group(3) + m.group(4), v)
                return self.redact_text(v, free_text=key == "note")
            return v
        return walk(meta)

    # -- verification -----------------------------------------------------------
    def findings(self, text, private=False, account=None, url=None):
        """Return [(line, column, reason)] for every leak left in text (including decoded links).

        Never the offending value or its neighbourhood: CI logs are public and a neighbour may leak too."""
        self._reset()
        private = private or page_is_private(text)
        res = meta_subject_findings(text)

        def scan(chunk, base, where):
            def add(pos, reason, length=0):
                at = base + pos if where == "" else base
                res.append((line_of(text, at), column_of(text, at), reason + where))
            for p in self.config.pseudos:
                for m in self._rx(p).finditer(chunk):
                    add(m.start(), "real pseudo", len(m.group(0)))
            for e in self.config.emails:
                for m in re.finditer(re.escape(e), chunk, re.I):
                    add(m.start(), "operator e-mail")
            for m in EMAIL_RE.finditer(chunk):
                if m.group(0) != EMAIL_PLACEHOLDER:
                    add(m.start(), "e-mail address")
            for m in IP_RE.finditer(chunk):
                if not m.group(0).startswith("192.0.2."):
                    add(m.start(), "IP address")
            for m in HASH_RE.finditer(chunk):
                if m.group(2) != REDACTED:
                    add(m.start(), "hash_check value not REDACTED")
            for m in api_key_matches(chunk):
                add(m.start(), "api_key value not replaced")
            for m in COOKIE_RE.finditer(chunk):
                if m.group(2).lower() not in COOKIE_OK:
                    add(m.start(), "cookie/session value (%s)" % m.group(1))
            for m in INPUT_RE.finditer(chunk):
                if _sensitive_input(m.group(0)):
                    add(m.start(), "hidden token input not REDACTED")
                if _smiley_keyword_input(m.group(0)):
                    add(m.start(), "smiley keywords not replaced")
            for m in PROFIL_RE.finditer(chunk):
                if m.group(2) in self.config.profile_ids:
                    add(m.start(), "operator profile id")
            for pid in self.config.profile_ids:
                if len(pid) >= MIN_BARE_ID_DIGITS:
                    for m in re.finditer(r"(?<!\d)%s(?!\d)" % pid, chunk):
                        add(m.start(), "operator profile id (bare number)")
            for t in self.config.own_topics:
                for m in re.finditer(r"(?<!\d)%s(?!\d)" % t, chunk):
                    add(m.start(), "operator-owned topic id")
            for m in PERSONAL_SELECT_RE.finditer(chunk):
                if SELECTED_RE.search(m.group(2)):
                    add(m.start(), "personal profile field still selected")
            for m in PROFILE_ROW_RE.finditer(chunk if PROFILE_PAGE_RE.search(chunk) else ""):
                if profile_field_value(m.group(2), m.group(3)) != m.group(3):
                    add(m.start(), "public profile field not replaced")
            for m in PROFILE_TRANSACTIONS_RE.finditer(chunk if PROFILE_PAGE_RE.search(chunk) else ""):
                if m.group(2) != "0":
                    add(m.start(), "public profile transaction count not replaced")
            for name, pos, _mode in self.discover(chunk):
                key = name_key(name)
                if key not in NOT_A_MEMBER and not FAKE_NAME_RE.match(key) and len(name) <= 80:
                    add(pos, "member pseudo not anonymized", len(name))
        scan(text, 0, "")
        if self.free and not looks_json(text):
            # Known member names are kept only in sub-forum labels; a list link elsewhere ("Message de X"
            # pointing at a forum list) must have them replaced (CodeRabbit on PR #50).
            for (start, end), kind in text_link_kinds(text).items():
                if kind != "category" and self._free_regex().search(text[start:end]):
                    res.append((line_of(text, start), column_of(text, start), "known member name in a list link text"))
        res += verify_structure(text, private=private)
        res += verify_own_topic(text)
        res += verify_followed_lists(text)
        res += verify_rest_buckets(text, url)
        res += verify_rest_meta(text)
        res += verify_operator_members(text, account)
        res += verify_aq(text)
        res += verify_aq_own(text)
        for pos, _prefix, _payload, decoded, _m in iter_tokens(text):
            if decoded is not None:
                scan(decoded, pos, " (in obfuscated link)")
        if private:
            for m in SUBJECT_RE.finditer(text):
                if not KEEP_SUBJECT_RE.match(_strip_tags(m.group(2))):
                    res.append((line_of(text, m.start()), column_of(text, m.start()), "private MP subject not replaced"))
            storage = bool(_V_MPSTORAGE_TITLE.search(text))
            for start, end in _find_para_blocks(text):
                if storage:
                    storage = False
                    if _v_mpstorage_document_ok(text[start:end]):
                        continue
                if _strip_tags(text[start:end]) != PRIVATE_PLACEHOLDER:
                    res.append((line_of(text, start), column_of(text, start), "private message body not replaced"))
            if not _V_MPSTORAGE_SUBJECT_TEXT.search(text) and not _v_fixture_thread(text):
                for m in _V_MPSTORAGE_COPY.finditer(text):
                    body = m.group(1) if m.group(1) is not None else m.group(2)
                    if _v_text(body, markup=m.group(1) is None) not in ("", PRIVATE_PLACEHOLDER):
                        res.append((line_of(text, m.start()), column_of(text, m.start()),
                                    "private form copy not replaced"))
            if _V_MPSTORAGE_SUBJECT_TEXT.search(text):
                for m in _V_MPSTORAGE_COPY.finditer(text):
                    body = m.group(1) if m.group(1) is not None else m.group(2)
                    if body.strip() and not _v_mpstorage_document_ok(body, "review" if m.group(1) is None else "form"):
                        res.append((line_of(text, m.start()), column_of(text, m.start()),
                                    "MPStorage document copy not vouched for"))
        return sorted(set(res))

# -- independent structural verifier --------------------------------------------------------------
# Written apart from DISCOVER on purpose (DOM walk with html.parser, its own patterns): a member
# position the anonymizer misses is reported here. Every name found must be an alias (`userN`) or
# a known placeholder, every member id a fake one (9000NN / 9100NN).
# Each rule has its own label, reported in the finding ("structural check: <label> not aliased").
# MPStorage first post, checked apart from MPSTORAGE_HEADER_RE / mpstorage_doc: the page
# <title> names the thread, and every JSON key and string must be a format word or an alias.
_V_MPSTORAGE_TITLE = re.compile(r"<title>\s*%s - Messages priv" % MPSTORAGE_SUBJECT, re.I)
# Its form pages print "Sujet : MP_NAME" (R60a header, R60b review table); there every content_form and every cell
# after a messCase1bis author cell is a copy of the document.
_V_MPSTORAGE_SUBJECT_TEXT = re.compile(r"Sujet\s*:\s*(?:<h3>\s*)?%s\b" % MPSTORAGE_SUBJECT)
_V_MPSTORAGE_COPY = re.compile(r"<textarea\b(?=[^>]*\bname=[\"']content_form[\"'])[^>]*>(.*?)</textarea|messCase1bis\b[^>]*>[^<]*</td>\s*<td[^>]*>((?:(?!</td>).)*)",
                               re.I | re.S)
# Fixture threads, apart from is_fixture_thread: every `sujet` input and "Sujet :" header must name fixture-test-N.
_V_SUJET_INPUT = re.compile(r"<input\b[^>]*\bname=[\"']sujet[\"'][^>]*>", re.I)
_V_SUJET_VALUE = re.compile(r"value=[\"']([^\"']*)", re.I)
_V_SUJET_HEADER = re.compile(r"Sujet\s*:\s*(?:<h3>\s*)?([^<\s][^<]*)", re.I)


def _v_fixture_thread(text):
    names = [m.group(1) for tag in _V_SUJET_INPUT.findall(text) for m in [_V_SUJET_VALUE.search(tag)] if m]
    names += [m.group(1) for m in _V_SUJET_HEADER.finditer(text)]
    return bool(names) and all(re.fullmatch(r"\s*fixture-test-\d+\s*", html.unescape(n)) for n in names)


def _v_text(inner, markup):
    return html.unescape(re.sub(r"<[^>]*>", " ", inner) if markup else inner).replace("\u00a0", " ").strip()


# Written apart from mpstorage_doc (the redactor): its own word lists and alias patterns, no import. A document passes
# when every key is a format word or an alias key (`nsN`, `keyN`), every string is `0.1`, `iOS`, a category id under
# `cat`, or an alias (`userN`, `textN`, `clientN`, a fake id), and every number is a timestamp, a small page, or a fake id.
_V_DOC_KEYS = frozenset(("data", "version", "blacklist", "mpFlags", "bookmarks", "list", "sourceName", "lastUpdate",
                         "createDate", "deleteDate", "tombstones", "id", "username", "author", "label", "post", "cat",
                         "numreponse", "p", "href", "page", "uri"))
_V_DOC_ALIAS_KEY = re.compile(r"(?:ns|key)\d+")
_V_DOC_ALIAS_STR = re.compile(r"(?:user|text|client)\d+[ \u00a0\U0001F600]*")
_V_DOC_FAKE_ID = re.compile(r"9[01]\d{4}")
_V_DOC_TIME = frozenset(("lastUpdate", "createDate", "deleteDate"))
# A tombstone id is its item's storage key: `cat-post-numreponse` of fake ids, the lower-cased alias, a fake id.
_V_DOC_BOOKMARK_KEY = re.compile(r"(?:\d{1,3}|9[01]\d{4})-9[01]\d{4}-9[01]\d{4}")


def _v_split_paragraph(inner, where):
    """(text before the paragraph, the paragraph up to the first block start, what follows): legacy's view. A post opens
    with a bare <p>; a review cell has none."""
    before, body = "", inner
    if where == "post":
        para = re.search(r"<p\b[^>]*>", inner, re.I)
        if not para or para.group(0) != "<p>":
            return "<no bare paragraph>", "", ""
        before, body = inner[:para.start()], inner[para.end():]
    parts = re.split(r"(?=</p\b|<div\b|<table\b)", body, maxsplit=1, flags=re.I)
    return before, parts[0], parts[1] if len(parts) > 1 else ""


# The trailer the redactor leaves, as token lists (tags and text runs, exact bytes), from the corpus's own shapes (#272
# round 5: 961 post trailers, 301 review cells, all lower case, `<br />`, `&nbsp;à&nbsp;`, no CR): a review cell is the clear
# div alone; a post is the clear div and `</p>`, then optionally the edited div (quote link + "Message cité N fois", and/or
# `<br />` + "Message édité par <alias> le …"), then optionally `<br />` and a signature reduced to the placeholder.
_V_CLEAR_TOKENS = ['<div style="clear: both;">', " ", "</div>"]
_V_SIGNATURE_TOKENS = (
    ['<span class="signature">', "Signature removed.", "</span>"],
    ['<span class="signature">', " ---------------\n\t\t\t", "<br />", "Signature removed.", '<div style="clear: both;">',
     " ", "</div>", "</span>"],
)
_V_CITED_TEXT = re.compile(r"Message cité [1-9][0-9]{0,3} fois")
# The name must be an alias of the page's table (`userN`), raw: no entity, blank or markup around it.
_V_EDIT_TEXT = re.compile(r"Message édité par user[1-9][0-9]* le [0-9]{2}-[0-9]{2}-[0-9]{4}&nbsp;à&nbsp;"
                          r"[0-9]{2}:[0-9]{2}:[0-9]{2}")
# HFR's quote link: the two query orders of the corpus (300 links), names fixed, values digits or empty as listed.
_V_LINK_QUERIES = (
    ("config", "cat", "subcat", "post", "page", "p", "sondage", "owntopic", "trash", "trash_post", "print", "numreponse",
     "quote_only", "new", "nojs"),
    ("config", "cat", "post", "page", "p", "sondage", "owntopic", "trash", "trash_post", "print", "numreponse",
     "quote_only", "new", "nojs"),
)
_V_LINK_EMPTY = frozenset(("sondage", "owntopic", "trash", "trash_post", "print"))


def _v_link_ok(tag):
    """HFR's own quote link: `<a href="…" class="cLink" rel="nofollow">`, path /forum2.php, a corpus query."""
    m = re.fullmatch(r'<a href="([A-Za-z0-9_/?=&;.]*)" class="cLink" rel="nofollow">', tag)
    if not m or "&" in m.group(1).replace("&amp;", ""):
        return False
    parts = urllib.parse.urlsplit(m.group(1).replace("&amp;", "&"))
    if parts.scheme or parts.netloc or parts.path != "/forum2.php" or parts.fragment:
        return False
    try:
        pairs = urllib.parse.parse_qsl(parts.query, keep_blank_values=True, strict_parsing=True)
    except ValueError:
        return False
    if tuple(k for k, _v in pairs) not in _V_LINK_QUERIES:
        return False
    for k, v in pairs:
        want = "hfr.inc" if k == "config" else "" if k in _V_LINK_EMPTY else None
        if (v != want) if want is not None else not (v.isascii() and v.isdigit()):
            return False
    return True


def _v_trailer_ok(rest, where):
    """True when rest, cut into tags and text runs, is one of the token sequences above for that place."""
    tokens = re.findall(r"<[^<>]*>|[^<]+", rest)
    if "".join(tokens) != rest:
        return False  # a stray `<`
    if where == "review":
        return tokens == _V_CLEAR_TOKENS
    i = 0

    def take(seq):
        nonlocal i
        if tokens[i:i + len(seq)] == list(seq):
            i += len(seq)
            return True
        return False

    if not take(_V_CLEAR_TOKENS + ["</p>"]):
        return False
    if take(['<div class="edited">']):
        cited = (len(tokens) >= i + 3 and _v_link_ok(tokens[i]) and _V_CITED_TEXT.fullmatch(tokens[i + 1])
                 and tokens[i + 2] == "</a>")
        if cited:
            i += 3
        edit = len(tokens) >= i + 2 and tokens[i] == "<br />" and _V_EDIT_TEXT.fullmatch(tokens[i + 1])
        if edit:
            i += 2
        if not (cited or edit) or not take(["</div>"]):
            return False
    if take(["<br />"]) and not any(take(seq) for seq in _V_SIGNATURE_TOKENS):
        return False
    return i == len(tokens)


def _v_mpstorage_document_ok(inner, where="post"):
    """True when the body's text is JSON holding nothing but format words, timestamps and aliases (see above). where:
    "post" (div#para), "review" (the form's review cell), "form" (the `content_form` textarea, plain text)."""
    def pairs(items):
        if len(set(k for k, _v in items)) != len(items):  # json.loads would keep only the last value
            raise ValueError("duplicate key")
        return dict(items)
    if where != "form":
        before, paragraph, rest = _v_split_paragraph(inner, where)
        if before.strip() or not _v_trailer_ok(rest, where) or "<" in paragraph:
            return False  # the redactor writes no markup inside the paragraph: any `<` there is an anomaly
        inner = paragraph
    body = html.unescape(inner).replace("\u00a0", " ")
    try:
        doc = json.loads(body, object_pairs_hook=pairs)
    except ValueError:
        return False
    if not isinstance(doc, dict):
        return False
    stack = [(doc, None)]
    while stack:
        node, key = stack.pop()
        if isinstance(node, dict):
            for k, v in node.items():
                if k not in _V_DOC_KEYS and not _V_DOC_ALIAS_KEY.fullmatch(k):
                    return False
                stack.append((v, k))
        elif isinstance(node, list):
            stack.extend((v, key) for v in node)
        elif isinstance(node, str):
            if not (node in ("0.1", "iOS") or _V_DOC_ALIAS_STR.fullmatch(node) or _V_DOC_FAKE_ID.fullmatch(node)
                    or (key == "cat" and re.fullmatch(r"\d{1,3}", node))
                    or (key == "id" and (_V_DOC_BOOKMARK_KEY.fullmatch(node)
                                         or re.fullmatch(r"user\d+", node)))):
                return False
        elif isinstance(node, bool) or node is None:
            continue
        elif isinstance(node, int):
            if key in _V_DOC_TIME:  # seconds or milliseconds
                if not (10 ** 9 <= node < 10 ** 10 or 10 ** 12 <= node < 10 ** 13):
                    return False
            elif not (_V_DOC_FAKE_ID.fullmatch(str(node)) or (key == "page" and 0 <= node < 100000)
                      or (key == "cat" and 0 <= node < 1000)):
                return False
        else:  # a float is never vouched for
            return False
    return True


_V_IDS = {label: re.compile(rx) for label, rx in (
    ("member id profil-", r"profil-(\d+)"), ("member id adduser=", r"adduser=(\d+)"),
    ("member id id_user=", r"id_user=(\d+)"), ("member id avatar", r"mesdiscussions-(\d+)"),
    ("member id quotemsg", r"quotemsg=\d+,\d+,(\d+)\]"),
    ("member id smiley search", r"find_smilies_timer\([^,)]*,\s*(\d+)"),
    ("member id theme preview", r"\binitexemple(\d+)"))}
_V_PARAM = re.compile(r"(?:^|[?&;/])(pseudo|spseudo|newdest|dest|auteur|util)=([^&#\"<>\n]{0,120})", re.I)
# Raw spaces (#124) and apostrophes, raw or as an entity, belong to the pseudo (Fable review of batch B).
_V_POSTS_PATH = re.compile(r"/hfr/recherche/pseudo-((?:[^/?#\"'<>\t\r\n]|'|&#0*39;|&apos;)+)\.htm", re.I)
# Public profile rows (R56), matched on the label cell's text: the value must be a placeholder or a fixed value.
_V_PROFILE_PERSONAL = re.compile(r"(?:Email|Date de naissance|Sexe|Ville|Profession|Loisirs|Site\b.*|Homepage|"
                                 r"Citation personnelle.*|Signature des messages)$", re.I)
_V_PROFILE_STAT = re.compile(r"(?:Nombre de messages postés|Date d'arrivée.*|Date du dernier message)$", re.I)
_V_LAYOUT_TAGS = {"br", "div", "span", "i", "b", "p"}
_V_PROFILE_FIXED = re.compile(r"(?:100|01([/-])01\1(?:2000)(?:\s*à\s*00:00)?)?")
_V_SMILEY = re.compile(r"\[:([^\]\[]+?)(?::\d+)?\]")
_V_PERSO = re.compile(r"/images/perso/(?:\d+/)?([^/?#\"<>]+?)\.(?:gif|png|jpe?g)", re.I)
_V_ATTR_ONE = {label: re.compile(rx, re.I | re.S) for label, rx in (
    ("ignore list title", r"(?:Mettre|Enlever)\s+(.+?)\s+(?:en|de l')\s*ignore list"),
    ("MP to title", r"message privé à\s+(.+?)\s*$"),
    ("contact list title", r"Ajouter\s+(.+?)\s+à votre liste de contacts"),
    ("description author", r"Auteur\s*:\s*(.+?)\s+-\s+Page"))}
_V_ATTR_LIST = {label: re.compile(rx, re.I | re.S) for label, rx in (
    ("unread-by list", r"lu par\s*:\s*(.+)$"), ("recipients list", r"Message privé pour\s+(.+)$"))}
_V_TEXT_ONE = {label: re.compile(rx, re.I | re.S) for label, rx in (
    ("quote header", r"^\s*(.+?)\s+a écrit\s*:"), ("edit notice", r"édité par\s+(.+?)\s+le\s+\d"),
    )}
# Phrases that hold a member only in one element: the profile page's h4, and action links.
_V_TEXT_IN = {label: (tag, re.compile(rx, re.I | re.S)) for label, tag, rx in (
    ("profile header", "h4", r"^\s*Informations sur\s*:\s*(.+?)\s*$"),
    ("MP to text", "a", r"^\s*Envoyer un message privé à\s+(.+?)\s*$"),
    ("contact list text", "a", r"^\s*Ajouter\s+(.+?)\s+à votre liste de contacts"))}
_V_FIXTURE_SUBJECT = re.compile(r"fixture-test-\d+")
_V_VOID = {"area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "param", "source",
           "track", "wbr"}


def allowed_name(name):
    """True for an alias (`user12`, zero-width characters allowed) or a placeholder."""
    key = name_key(name.replace("\xa0", " ").strip().rstrip("…").rstrip(".").strip())
    # `<target>` / `{dest}`: placeholders of a meta url_template.
    return key in NOT_A_MEMBER or bool(FAKE_NAME_RE.match(key) or re.fullmatch(r"<[\w-]+>|\{[\w-]+\}", key))


# What HFR prints after a signature or mood (corpus, 2026-11-11), the verifier's own list (LESSONS 33-34): the next message
# table, the page footer row or a script after a signature; the message cell after a mood, the transactions link and the
# avatar in between being HFR's own tail of the author cell (`_mood_tail`, #797).
_V_AFTER_END = {
    "signature": {("table", "messagetable"), ("tr", "cBackHeader"), ("script", None)},
    "mood": {("td", "messCase2")},
}


# HFR's transactions link and avatar after a mood (corpus, 2026-11-11: 24 links, 71 avatars), as html.parser decodes them.
_V_TRANSACTIONS_HREF = re.compile(r"/transactions_reports\.php\?config=hfr\.inc&cat=\d+&id_user=\d+")
_V_TRANSACTIONS_ONCLICK = re.compile(r"window\.open\(this\.href,'TransactionsReports','toolbar=no,scrollbars=yes,"
                                     r"resizable=yes,width=\d+,height=\d+,left=\d+,top=\d+'\); return false")
_V_AVATAR_SRC = re.compile(r"https://forum-images\.hardware\.fr/images/mesdiscussions-\d+\.(?:jpg|png|gif)")


class StructuralVerifier(html.parser.HTMLParser):
    """Collects (line, column, reason) for every non-aliased name or real id in member positions."""

    def __init__(self, private=False, copies_ok=True):
        super().__init__(convert_charrefs=True)
        self.found = []
        self.stack = []
        self.private = private
        self.copies_ok = copies_ok  # fixture or storage thread: form copies are not this verifier's business
        self.review_next = False    # the next td is the review cell after a td.messCase1bis
        self.title = None          # page <title> text, checked once the body says it is a profile page
        self.profile_label = None  # text of the last td.profilCase2 (public profile row label)
        self.form_label = None  # text of the last th.repCase1 (reply / edit form row label)
        self.profile_page = False  # body id of the public profile page (the edit form reuses the labels)
        self.after_personal = None  # "signature" or "mood" until HFR's next own element (#763)
        self.personal_cell = None  # the cell that held it: HFR closes it before that element (#797)
        self.mood_tail = set()  # the parts of HFR's author-cell tail seen after a mood (#797)
        self.after_ends = []  # the end tags between a signature or mood and HFR's next element (#797)
        self.message_table = None  # the message whose cell ended a mood: a second cell there is the member's (#797)
        self.xml = False  # an XML document, where CDATA is CDATA

    # -- reporting
    def _bad(self, where, value, line=None):
        here = self.getpos()
        self.found.append((line or here[0], here[1] + 1 if line is None else 0, "structural check: %s not aliased" % where))

    def _name(self, where, value, line=None):
        if not allowed_name(value):
            self._bad(where, value, line)

    def check_value(self, s, line=None):
        """URL parameters, member ids and personal smileys in any attribute value or text."""
        for label, rx in _V_IDS.items():
            for m in rx.finditer(s):
                if not FAKE_ID_RE.match(m.group(1)):
                    self._bad(label, m.group(1), line)
        for m in _V_PARAM.finditer(s):
            value = m.group(2)
            if s[:m.start(2)].count("'") % 2:  # inside a JS single-quoted string
                value = value.split("'")[0]
            value = plain_param(value)
            # `dest` lists several recipients separated by commas.
            for item in (value.split(",") if m.group(1).lower() in ("dest", "newdest") else [value]):
                if item.strip():
                    self._name("URL parameter %s=" % m.group(1).lower(), item, line)
        for m in _V_SMILEY.finditer(s):
            self._name("personal smiley code", m.group(1), line)
        if "%5B%3A" in s.upper():
            for m in _V_SMILEY.finditer(urllib.parse.unquote_plus(s)):
                self._name("personal smiley code in URL", m.group(1), line)
        for m in _V_PERSO.finditer(s):
            self._name("personal smiley image", urllib.parse.unquote(m.group(1)), line)
        for m in _V_POSTS_PATH.finditer(s):
            self._name("posts by pseudo path", html.unescape(urllib.parse.unquote_plus(m.group(1))), line)

    def _check_attr_text(self, s):
        for label, rx in _V_ATTR_ONE.items():
            for m in rx.finditer(s):
                self._name(label, m.group(1))
        for label, rx in _V_ATTR_LIST.items():
            for m in rx.finditer(s):
                for item in m.group(1).split(","):
                    if item.strip():
                        self._name(label, item)

    # -- DOM walk
    def _ctx(self, tag, cls):
        return any(e["tag"] == tag and cls in e["cls"] for e in self.stack)

    def handle_starttag(self, tag, attrs):
        a = {k: (v or "") for k, v in attrs}
        # Every class value counts: a browser keeps the first of a duplicated attribute, the dict above the last.
        cls = set(" ".join(v or "" for k, v in attrs if k == "class").split())
        if any(e["where"] == "profile personal field" for e in self.stack):
            # Inside a personal profile cell only bare layout may remain: an <img>/<a> carries data without text.
            if tag not in _V_LAYOUT_TAGS or set(a) - {"class", "style"} or re.search(
                    r"url\s*\(|expression\s*\(", a.get("style", ""), re.I):
                self._bad("public profile field markup", tag)
        if tag in ("svg", "math"):
            # html.parser reads <style> and <script> as raw text everywhere, a browser not inside svg or math (#768):
            # markup hidden there escapes this walk, and HFR prints neither.
            self._bad("unexpected markup <%s>" % tag, tag)
        mood_part = None
        if tag == "td" and "messCase2" in cls and self.message_table is not None:
            # One message cell per message: a second one after a mood is the member's, printed after closing the author cell.
            if any(e is self.message_table for e in self.stack):
                self._bad("second message cell after a mood <%s>" % tag, tag)
            self.message_table = None
        if self.after_personal:
            # Between a signature or mood and HFR's next own element only end tags, blanks, a bare <br> and, after a mood,
            # HFR's own author-cell tail belong (#763): anything else is a redaction cut short by the member's markup.
            what = self.after_personal
            if (tag, None) in _V_AFTER_END[what] or any((tag, c) in _V_AFTER_END[what] for c in cls):
                if self.personal_cell is not None and any(e is self.personal_cell for e in self.stack):
                    # HFR closes the block's cell before printing that element: one printed inside it is the member's (#797).
                    self._bad("%s cell still open at <%s>" % (what, tag), tag)
                # And it closes exactly its own elements in between (corpus, 2026-11-11): the para div, cell, row and
                # table after a signature, the author cell after a mood (inside the tail: its link, span and div).
                closed = [t for t in self.after_ends if what == "signature" or t not in ("a", "span", "div")]
                if closed != (["div", "td", "tr", "table"] if what == "signature" else ["td"]):
                    self._bad("%s closing </%s> before <%s>" % (what, ">, </".join(closed), tag), tag)
                if what == "mood":
                    self.message_table = next((e for e in reversed(self.stack) if e["tag"] == "table" and "messagetable"
                                               in e["cls"]), None) or next((e for e in reversed(self.stack) if e["tag"] == "tr"),
                                                                           None)
                self.after_personal = self.personal_cell = None
            elif tag == "br" and not attrs:
                pass
            elif what == "signature" and tag == "table" and attrs and all(
                    # The footer's own table (`R267a`): layout numbers only, before its `tr.cBackHeader`.
                    k in ("cellspacing", "cellpadding", "width") and re.fullmatch(r"\d+%?", v or "") for k, v in attrs):
                pass
            elif what == "mood" and self._mood_tail(tag, attrs):
                mood_part = self._mood_tail(tag, attrs)
                self.mood_tail.add(mood_part)
            else:
                self._bad("markup after a %s <%s>" % (what, tag), tag)
        if tag == "span" and cls & {"signature", "MoodStatus"} and (
                set(a) - {"class"} or " ".join(v or "" for k, v in attrs).split() not in (["signature"], ["MoodStatus"])):
            # Only HFR's own class: another attribute, class token or duplicate carries a value without text (#763).
            self._bad("signature or mood attributes", tag)
        sig = next((e for e in reversed(self.stack) if e["where"] == "signature or mood"), None)
        if sig is not None:
            # A redacted signature or mood holds text, <br> and at most one clear <div>: an <img> or <a> carries a
            # handle or a link without text (README, fixture anonymizer). Own tag walk, not the redactor's selectors.
            if len(attrs) != len(a):  # a browser keeps the first duplicate, the dict the last
                self._bad("signature or mood duplicated attribute <%s>" % tag, tag)
            clear = (tag == "div" and set(a) <= {"style"}
                     and re.fullmatch(r"\s*clear\s*:\s*both\s*;?\s*", a.get("style", ""), re.I) is not None)
            if tag == "br" and not a:
                pass
            elif clear and not sig.get("clear"):
                sig["clear"] = True
            else:
                self._bad("signature or mood markup <%s>" % tag, tag)
        for k, v in a.items():
            self.check_value(v)
            if k in ("title", "alt", "content"):
                self._check_attr_text(v)
        for c in cls:
            for prefix in PREFIXES:
                if c.startswith(prefix):
                    decoded = decode_payload(c[len(prefix):])
                    if decoded:
                        self.check_value(decoded)
        if tag == "input" and a.get("name", "").lower() in ("pseudo", "spseudo", "newdest", "dest", "auteur") and a.get("value"):
            for item in (a["value"].split(",") if a.get("name", "").lower() in ("dest", "newdest") else [a["value"]]):
                if item.strip():
                    self._name("pseudo input", item)
        if tag == "input" and re.fullmatch(r"keyword[0-9]+", a.get("name", ""), re.I) \
                and a.get("value") not in (None, "", "Keywords removed."):
            self._bad("smiley keywords", a["value"])
        if tag == "img" and "/images/perso/" in a.get("src", ""):
            for k in ("alt", "title"):
                v = a.get(k, "")
                if v and not v.startswith("[:"):
                    self._name("personal smiley %s" % k, re.sub(r":\d+$", "", v))
        if tag == "img" and "mesdiscussions-" in a.get("src", "") and a.get("alt"):
            self._name("avatar alt", a["alt"])
        if tag == "body" and a.get("id") == "unique__user_page__view_user_profile":
            self.profile_page = True
        if self.profile_page and tag == "body" and self.title is not None:
            self._name("profile page title", re.sub(r"\s+-\s+FORUM HardWare\.fr\s*$", "", self.title.strip()))
        if self.private and tag == "input" and a.get("name", "").lower() == "sujet":
            # The subject field of a reply, edit or new-MP form: empty, the placeholder, a fixture subject or the title
            # of the MPStorage thread, whatever the input type.
            value = html.unescape(a.get("value", "")).strip()
            if value and not (value in (PRIVATE_SUBJECT, MPSTORAGE_SUBJECT) or _V_FIXTURE_SUBJECT.fullmatch(value)):
                self._bad("private MP subject input", value)
        if tag in _V_VOID:
            return
        where = None
        href = a.get("href", "")
        review = self.review_next and tag == "td"
        if tag == "td":
            self.review_next = False
        if self.private and not self.copies_ok and (review or (
                tag == "textarea" and a.get("name") == "content_form")):
            where = "private form copy"
        elif tag == "b" and "s2" in cls and self._ctx("td", "messCase1"):
            where = "post author"
        elif tag == "b" and "s1" in cls and self._quote_header_table() is not None:
            # By position (#1739): the first `b.s1` of a quote table's cell names its member or reads `Citation :`.
            self._quote_header_table()["header_seen"] = True
            where = "quote header"
        elif tag == "td" and cls & {"sujetCase6", "messCase1bis"}:
            where = "list author" if "sujetCase6" in cls else "form review author"
        elif tag == "b" and (self._ctx("a", "Tableau") or self._ctx("td", "sujetCase9")):
            where = "last poster"
        elif tag == "b" and self._ctx("td", "catCase3"):
            where = "home last poster"
        elif tag == "a" and "profil-" in href:
            where = "profile link text"
        elif tag == "a" and "Tableau" in cls and "dest=" in href:
            where = "MP link text"
        elif tag == "a" and "cCatTopic" in cls and re.search(r"[?&]util=", href):
            where = "colour page theme link text"
        elif tag == "span" and cls & {"signature", "MoodStatus"}:
            where = "signature or mood"
        elif tag == "title":
            where = "page title"
        elif tag == "td" and "profilCase2" in cls:
            where = "profile label"
        elif tag == "th" and "repCase1" in cls:
            where = "form label"
        elif tag == "td" and "repCase2" in cls and self.form_label == "destinataire":
            self.form_label = None
            where = "MP form recipient"
        elif tag == "td" and "profilCase3" in cls and self.profile_label:
            label, self.profile_label = self.profile_label, None
            if label.lower().startswith("pseudo"):
                where = "profile pseudo"
            elif self.profile_page and _V_PROFILE_STAT.match(label):
                where = "profile counter or date"
            elif self.profile_page and _V_PROFILE_PERSONAL.match(label):
                where = "profile personal field"
        elif self.private and tag == "a" and "cCatTopic" in cls and self._ctx("td", "sujetCase3"):
            where = "private MP subject"
        elif tag == "span" and "title" in a and self._ctx("td", "sujetCase6"):
            for item in a["title"].split(","):
                if item.strip():
                    self._name("MP correspondents", item)
        elif self.private and (tag == "th" or (tag == "h1" and re.fullmatch(r"md_arbo_tree_(?:b_)?3", a.get("id", "")))):
            where = "thread header"
        params = []
        if tag == "a":
            # A link to a member (profile, MP) whose text is an alias must carry the same alias.
            for m in _V_PARAM.finditer(href):
                value = m.group(2).split("'")[0] if href[:m.start(2)].count("'") % 2 else m.group(2)
                params.append(name_key(plain_param(value)))
        self.stack.append({"tag": tag, "cls": cls, "where": where, "text": [], "line": self.getpos()[0],
                           "params": params, "mood_tail": mood_part})

    def _mood_tail(self, tag, attrs):
        """The part of HFR's author-cell tail after a mood this element is (corpus, 2026-11-11): the transactions link, then
        the avatar, each once, in that order and with HFR's attributes only; None for anything else."""
        top = self.stack[-1].get("mood_tail") if self.stack else None
        a = dict(attrs)
        if tag == "span" and attrs == [("class", "TransactionsReportsLink")] and not self.mood_tail & {"transactions", "avatar"}:
            return "transactions"
        if tag == "a" and top == "transactions" and "link" not in self.mood_tail and [k for k, _v in attrs] == ["href", "onclick"] \
                and _V_TRANSACTIONS_HREF.fullmatch(a["href"] or "") and _V_TRANSACTIONS_ONCLICK.fullmatch(a["onclick"] or ""):
            return "link"
        if tag == "div" and "avatar" not in self.mood_tail and attrs == [("class", "avatar_center"), ("style", "clear:both")]:
            return "avatar"
        if tag == "img" and top == "avatar" and "image" not in self.mood_tail and [k for k, _v in attrs] == ["src", "alt"] \
                and _V_AVATAR_SRC.fullmatch(a["src"] or "") and (not a["alt"] or allowed_name(a["alt"])):
            return "image"
        return None

    def handle_startendtag(self, tag, attrs):
        self.handle_starttag(tag, attrs)
        # A browser ignores "/>" on a non-void element: a redacted span stays open.
        # Inside one, no element is popped: the div of "<div/>" stays open too and swallows the span's end tag.
        if tag not in _V_VOID and self.stack and self.stack[-1]["tag"] == tag \
                and not self._in_signature():
            self._close(self.stack.pop())

    def parse_endtag(self, i):
        # HTMLParser drops the attributes of an end tag: inside a redacted span or before HFR's next element, refuse any
        # that carries some.
        inside, after = self._in_signature(), self.after_personal
        j = super().parse_endtag(i)
        if (inside or after) and j > i and not re.fullmatch(r"</[a-zA-Z][\w-]*\s*>", self.rawdata[i:j]):
            self._bad("end tag after a %s" % after if after and not inside else "signature or mood end tag", self.rawdata[i:j])
        return j

    def _in_signature(self):
        return any(e["where"] == "signature or mood" for e in self.stack)

    def _non_element(self, data):
        # A comment, declaration or processing instruction inside a redacted span, or between it and HFR's next element,
        # hides words from the text check (#797).
        if self._in_signature():
            self._bad("signature or mood markup (non-element)", data)
        elif self.after_personal:
            self._bad("markup after a %s (non-element)" % self.after_personal, data)

    def handle_comment(self, data):
        self._non_element(data)

    def handle_decl(self, decl):
        self._non_element(decl)

    def handle_pi(self, data):
        self._non_element(data)

    def unknown_decl(self, data):
        # html.parser reads `<![CDATA[ … ]]>` as one declaration; a browser ends that bogus comment at the first `>` and
        # shows what follows (#763 review). HFR's pages print none; an XML document (the AQ feed, `T01`) is not HTML.
        if not self.xml:
            self._bad("unexpected markup <![%s" % data[:5], data)
        # Some html.parser versions route `<![if …]>` here, others to handle_comment: both say where it sits (#797).
        self._non_element(data)

    def handle_endtag(self, tag):
        if self.after_personal:
            self.after_ends.append(tag)
        if self._in_signature():
            top = self.stack[-1]
            # A stray end tag would pop past an enclosing cell, which a browser ignores: accept only the matching one.
            ok = tag == "br" or (tag == "span" and top["where"] == "signature or mood") \
                or (tag == "div" and top["tag"] == "div")
            if not ok:
                self._bad("signature or mood markup </%s>" % tag, tag)
        for i in range(len(self.stack) - 1, -1, -1):
            if self.stack[i]["tag"] == tag:
                while len(self.stack) > i:
                    self._close(self.stack.pop())
                return

    def _quote_header_table(self):
        """The quote table whose header this `b` would be: the nearest table, a quote kind, with only `tbody`/`tr`/`td` between
        it and the `b`, and no header yet; None otherwise."""
        for e in reversed(self.stack):
            if e["tag"] == "table":
                kinds = {"citation", "oldcitation", "quote", "oldquote"}
                return e if e["cls"] & kinds and not e.get("header_seen") else None
            if e["tag"] not in ("tbody", "tr", "td"):
                return None
        return None

    def _close(self, e):
        if e["where"] == "form review author":
            self.review_next = True
        if e.get("params"):
            text = name_key("".join(e["text"]).strip())
            aliases = [m.group(0) for m in (re.match(r"user\d+", p) for p in e["params"]) if m]
            if FAKE_NAME_RE.match(text) and any(alias != text for alias in aliases):
                self.found.append((e["line"], 0, "structural check: link text alias differs from its parameter"))
        if e["where"]:
            text = "".join(e["text"]).strip()
            if e["where"] == "home last poster":
                text = re.sub(r"^par\s+", "", text)
            if e["where"] == "page title":
                self.title = text
                m = re.match(r"(.+) - Messages privés - FORUM HardWare\.fr$", text, re.S)
                subject = m.group(1).strip() if m and self.private else None
                if subject and not (subject in (PRIVATE_SUBJECT, MPSTORAGE_SUBJECT) or _V_FIXTURE_SUBJECT.fullmatch(subject)):
                    self._bad("private MP thread subject", subject, e["line"])
            elif e["where"] == "form label":
                self.form_label = text.lower()
            elif e["where"] == "MP form recipient":
                for item in text.split(","):
                    if item.strip():
                        self._name("MP form recipient", item.strip(), e["line"])
            elif e["where"] == "profile label":
                self.profile_label = re.sub(r"\s*:$", "", text.replace("\xa0", " ")).strip()
            elif e["where"] == "profile counter or date":
                if not _V_PROFILE_FIXED.fullmatch(text.replace("\xa0", " ")):
                    self._bad("public profile counter or date", text, e["line"])
            elif e["where"] == "profile personal field":
                if text not in ("", PROFILE_PLACEHOLDER, PROFILE_NO_ACCESS) and not re.fullmatch(r"01([/-])01\1(?:2000)", text):
                    self._bad("public profile field", text, e["line"])
            elif e["where"] == "signature or mood":
                if text not in ("", "Mood removed.") and not SIGNATURE_TEXT_RE.fullmatch(text):
                    self._bad("signature or mood text", text, e["line"])
                if self.stack:  # inside a page, not a bare fragment
                    self.after_personal = "signature" if "signature" in e["cls"] else "mood"
                    self.personal_cell = next((x for x in reversed(self.stack) if x["tag"] == "td"), None)
                    self.mood_tail = set()
                    self.after_ends = []
            elif e["where"] == "private form copy":
                if text not in ("", PRIVATE_PLACEHOLDER):
                    self._bad("private form copy", text, e["line"])
            elif e["where"] == "thread header":
                # The thread's own subject in the h1 breadcrumb (after open.gif) or a "Sujet : …" th.
                m = re.match(r"Sujet\s*:\s*(.+)$", text, re.S) if e["tag"] == "th" else re.match(r"(.+)$", text, re.S)
                if m and not (m.group(1).strip() in (PRIVATE_SUBJECT, MPSTORAGE_SUBJECT)
                              or _V_FIXTURE_SUBJECT.fullmatch(m.group(1).strip())):
                    self._bad("private MP thread subject", m.group(1), e["line"])
            elif e["where"] == "private MP subject":
                # Any text but the placeholder, a fixture thread or the MPStorage title (digits too).
                if text and not (text in (PRIVATE_SUBJECT, MPSTORAGE_SUBJECT) or _V_FIXTURE_SUBJECT.fullmatch(text)):
                    self._bad("private MP subject", text, e["line"])
            elif e["where"] == "quote header":
                name = quote_header_name(text)
                if name:
                    self._name("quote header", name, e["line"])
            elif text:
                self._name(e["where"], text, e["line"])

    def handle_data(self, data):
        if data.strip() and self.after_personal and not (
                # HFR's transactions link text, the only text of the author-cell tail after a mood.
                self.after_personal == "mood" and self.stack and self.stack[-1].get("mood_tail") == "link"
                and re.fullmatch(r"\s*Transactions \(\d+\)\s*", data)):
            self._bad("text after a %s" % self.after_personal, data)
        for e in self.stack:
            if e["where"] or e.get("params"):
                e["text"].append(data)
        self.check_value(data)
        for m in re.finditer(r"Transactions\s*\((\d+)\)", data if self.profile_page else ""):
            if m.group(1) != "0":
                self._bad("public profile transaction count", m.group(1))
        for label, rx in _V_TEXT_ONE.items():
            for m in rx.finditer(data):
                self._name(label, m.group(1))
        for label, (tag, rx) in _V_TEXT_IN.items():
            if self.stack and self.stack[-1]["tag"] == tag:
                for m in rx.finditer(data):
                    self._name(label, m.group(1))

    def close(self):
        super().close()
        while self.stack:
            self._close(self.stack.pop())
        if self.after_personal:
            # A page always prints HFR's next element after a signature or mood (#797): a missing one is a shape not covered.
            self._bad("no HFR element after a %s" % self.after_personal, None)


def _verify_json(text):
    try:
        doc = json.loads(text)
    except ValueError:
        return [(1, 0, "structural check: invalid JSON")]
    v = StructuralVerifier()

    def walk(o, key=None):
        if isinstance(o, dict):
            if key in ("author", "last_author") and isinstance(o.get("title"), str):
                v._name("REST %s" % key, o["title"], 1)
            for k, x in o.items():
                walk(x, k)
        elif isinstance(o, list):
            for x in o:
                walk(x, key)
        elif isinstance(o, str):
            v.check_value(o, 1)
    walk(doc)
    return v.found


# Own-topic pages, checked apart from the OWN_* rewriting: a page (or meta) naming a fake own topic id must
# carry no real message id, date, subject, slug or text. Patterns are written again on purpose.
_V_OWN_PAGE = re.compile(r"(?:post=|sujet_|name=.post.\s*value=.)99000\d\d(?!\d)")
_V_OWN_RULES = (
    ("own-topic message id", re.compile(r"(?:numreponse=|para|name=.t|#t|n°|numrep=|quotemsg=)(\d{5,})"),
     lambda v: (v.startswith("991") and len(v) == 10) or re.fullmatch(r"99000\d\d", v) is not None),
    ("own-topic posted text", re.compile(r"(?:^|&)content_form=([^&\"<>\s]*)"),
     lambda v: all(x in ("", "Text removed.") for x in re.split(r"\r\n|\n|\r", urllib.parse.unquote_plus(v)))),
    ("own-topic posted subject", re.compile(r"(?:^|&)sujet=([^&\"<>\s]*)"),
     lambda v: urllib.parse.unquote_plus(v) == "Own topic subject"),
    ("own-topic message id (JS)", re.compile(r"(?:quoter|edit_in)\(\s*'[^']*'\s*,\s*'[^']*'\s*,\s*'?\d+'?\s*,\s*'?(\d+)'?"),
     lambda v: v.startswith("991") and len(v) == 10),
    ("own-topic date", re.compile(r"(\d\d-\d\d-\d\d\d\d)"), lambda v: v == "01-01-2000"),
    ("own-topic time", re.compile(r"à(?:&nbsp;|\s)*(\d\d:\d\d(?::\d\d)?)"), lambda v: set(v) <= set("0:")),
    ("own-topic HTTP date", re.compile(r"(\w{3}, \d\d \w{3} \d{4} [\d:]{8} GMT)"),
     lambda v: v == "Sat, 01 Jan 2000 00:00:00 GMT"),
    ("own-topic slug", re.compile(r"/([^/\"'<>\s?#]*)sujet_99000\d\d_"), lambda v: v in ("", "own-topic-subject-")),
    ("own-topic subject", re.compile(r"name=.sujet.[^>]*?value=\"([^\"]*)\""), lambda v: v == "Own topic subject"),
    ("own-topic description", re.compile(r"name=.Description.\s+content=\"([^\"]*)\""),
     lambda v: v == "Own topic text removed."),
    ("own-topic list title", re.compile(
        r"sujetCase3[^>]*>(?:(?!</td>).)*?<a\b(?=[^>]*cCatTopic)(?=[^>]*(?:post=|sujet_|n°)99000\d\d\D)[^>]*>(.*?)</a>",
        re.S),
     lambda v: v.strip() == "Own topic subject"),
    ("own-topic title", re.compile(r"<title>([^<]*)</title>"),
     lambda v: v.startswith(("Own topic subject - ", "FORUM HardWare"))),
)


def verify_own_topic(text):
    """[(line, column, reason)] for every own-topic value left real on an own-topic page or meta; [] otherwise."""
    if not _V_OWN_PAGE.search(text):
        return []
    res = []
    for label, rx, ok in _V_OWN_RULES:
        for m in rx.finditer(text):
            if not ok(m.group(1)):
                res.append((line_of(text, m.start()), column_of(text, m.start()), "own-topic check: %s not replaced" % label))
    for m in re.finditer(r"<div\b[^>]*\bid=[\"']para\d+[\"'][^>]*>(.*?)</div>", text, re.S):
        if re.sub(r"<[^>]*>", "", m.group(1)).strip() != "Own topic text removed.":
            res.append((line_of(text, m.start()), column_of(text, m.start()), "own-topic check: message text not replaced"))
    for m in re.finditer(r"sujetCase3[^>]*>((?:(?!</td>).)*)</td>", text, re.S):
        cell = m.group(1)
        if re.search(r"(?:post=|sujet_|n°)99000\d\d\D", m.group(0)) and any(
                x.strip() not in ("", "Own topic text removed.")
                for x in re.findall(r">([^<>]*)<", cell[cell.find("</a>") + 4:] + "<")):
            res.append((line_of(text, m.start()), column_of(text, m.start()), "own-topic check: search excerpt not replaced"))
    for m in re.finditer(r"id=.sujetrelatif.(.*?)</table>", text, re.S):
        block = m.group(1)
        if re.search(r"sujet_\d|post=\d", block) or any(
                x.strip() not in ("", "Related topic") for x in re.findall(r"<(?:a|span)\b[^>]*>([^<]*)<", block)):
            res.append((line_of(text, m.start()), column_of(text, m.start()), "own-topic check: related topics not replaced"))
    for m in re.finditer(r"messCase1bis[^>]*>[^<]*</td>\s*<td[^>]*>((?:(?!</tr>).)*)</td>", text, re.S):
        if re.sub(r"<[^>]*>", "", m.group(1)).strip() != "Own topic text removed.":
            res.append((line_of(text, m.start()), column_of(text, m.start()), "own-topic check: form review text not replaced"))
    for m in re.finditer(r"<textarea[^>]*content_form[^>]*>(.*?)</textarea>", text, re.S):
        if any(line not in ("", "Text removed.") for line in re.split(r"\r\n|\n|\r", m.group(1))):
            res.append((line_of(text, m.start()), column_of(text, m.start()), "own-topic check: text area not replaced"))
    return res


# Independent verifier of the aliased list rows and of the member positions of list rows: an html.parser walk with its
# own patterns (LESSONS 33), not the redactor's regexes. Pseudos compare in the normalised form `pseudo_key` (HFR
# inserts U+200B in long ones).
_VF_TOPIC_RANGE = range(9800001, 9810000)
_VF_CAT_RANGE = range(101, 200)
_VF_SUBCAT_RANGE = range(960001, 960100)
_VF_PARAM = re.compile(r"(?:^|[?&;])(\w+)=([^&#;'\"\s]*)")
_VF_SMALL_PARAMS = {"owntopic", "sondage", "trash", "trash_post", "print", "quote_only", "new", "nojs", "p",
                    "moderation", "subcatgroup", "ref"}
_VF_FREE_PARAMS = {"config", "id_user", "codehex", "pseudo", "hash_check", "type_page", "type"}
_VF_DATE = re.compile(r"(\d{2}-\d{2}-\d{4})[\s ]+à[\s ]+(\d{2}:\d{2})")
_VF_OPERATOR_ALIASES = {"user1", "user2"}
_VF_ALTS = {"", "On", "Off", "flag", "closed", "poll", "sticky", "Sondage"}
_VF_TITLES = (
    r"Nouveau message", r"Pas de nouveau message", r"Sujet fermé", r"Sujet n°\d+",
    r"Aller au dernier message lu sur ce sujet \(p\.\d+\)", r"Réinitialiser les (?:drapeaux|favoris) de cette catégorie",
    r"Sondage", r"Sujet épinglé")
_VF_HREF_OK = re.compile(r"(?:/forum2\.php\?|/profilebdd\.php\?|/hfr/[^\s]*sujet_\d+_\d+\.htm|#)")
_VF_HEADER_HREF_OK = re.compile(r"(?:/forum1\.php\?|/forum1f\.php\?|#\d*$|javascript:)")
_VF_SKIP_ATTRS = {"colspan", "rowspan", "width", "height", "scope", "rel", "type", "checked", "style"}
_VF_CLASS_TOKEN = re.compile(r"\b(?:cBackCouleurTab|sujetCase|fondForum1?f?|cBackHeader)\w*")
_VF_ROLL = re.compile(r"md_process_roll_over\(this,[01]\)|this\.style\.backgroundColor='#[0-9A-Fa-f]{3,6}'")
_VF_NAME_OK = re.compile(r"(?:topic|valuecat|valueforum)\d+")
_VF_SUJET_PATH = re.compile(r"/hfr/((?:[^/\s'\"]+/)+)([^/\s'\"]*?)-?sujet_(\d+)_(\d+)\.htm")
_VF_PRIVATE_LINK = re.compile(r"(?:^|[?&;])cat=prive\b|/hfr/prive/")


def pseudo_key(s):
    """Normalised form of a pseudo: HFR inserts U+200B in long ones, and case or punctuation do not matter."""
    return re.sub("[^0-9a-z]", "", html.unescape(s).lower())


class _RowWalker(html.parser.HTMLParser):
    """Collects, for every `tr.sujet` and every category header row, its attributes, texts and member texts."""

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.rows = []
        self.row = None
        self.cell = None
        self.stack = []

    def handle_starttag(self, tag, attrs):
        pos = self.getpos()
        classes = (dict(attrs).get("class") or "").split()
        if tag == "tr" and ("sujet" in classes or "fondForum1fCat" in classes):
            self.row = {"header": "sujet" not in classes, "carriers": [], "members": [], "pos": pos}
            self.rows.append(self.row)
            self.cell = None
            self.stack = []
            for name, value in attrs:
                if value is not None:
                    self.row["carriers"].append(("attr", name, value, pos, None))
            return
        if self.row is None:
            return
        if tag == "td":
            kinds = [c for c in classes if re.fullmatch(r"sujetCase\d+", c)]
            self.cell = int(kinds[0][len("sujetCase"):]) if kinds else None
        self.stack.append((tag, self.cell))
        for name, value in attrs:
            if value is not None:
                self.row["carriers"].append(("attr", name, value, pos, self.cell))

    def handle_endtag(self, tag):
        if tag == "tr" and self.row is not None:
            self.row, self.cell, self.stack = None, None, []
            return
        while self.stack and tag != "br":
            top = self.stack.pop()[0]
            if top == tag:
                break

    def handle_data(self, data):
        if self.row is None or not data.strip():
            return
        pos = self.getpos()
        self.row["carriers"].append(("text", self.cell, data, pos, self.cell))
        tags = [t for t, _c in self.stack]
        if self.cell == 6 and "a" in tags:
            self.row["members"].append((data, pos))
        if self.cell == 9 and "b" in tags:
            self.row["members"].append((data, pos))


def _walk_rows(text):
    w = _RowWalker()
    w.feed(text)
    w.close()
    return w.rows


def _row_links(row):
    return [c[2] for c in row["carriers"] if c[0] == "attr" and c[1] in ("href", "ondblclick")]


def _row_followed(row):
    """Own-list link (`owntopic=1|2|3`), or a link or a flag image in the flag cell (case 5)."""
    if any(re.search(r"(?:^|[?&;])owntopic=[123]\b", html.unescape(v)) for v in _row_links(row)):
        return True
    return any(c[0] == "attr" and c[4] == 5 and (c[1] == "href" or (c[1] == "src" and re.search(r"flag|favoris", c[2])))
               for c in row["carriers"])


def _row_has_cells(row):
    return any(c[4] is not None for c in row["carriers"])


def verify_followed_lists(text):
    """[(line, column, reason)] for every value of an aliased list row that is not an alias; [] otherwise."""
    rows = _walk_rows(text)
    if not any(_row_followed(r) for r in rows if not r["header"]):
        return []
    res = []

    def bad(pos, what):
        res.append((pos[0], pos[1] + 1, "list-row check: %s not aliased" % what))

    page_cats = set()
    headers = any(r["header"] for r in rows)
    i = 0
    for row in rows:
        # A list page is aliased whole, so its rows stay consistent.
        if not row["header"]:
            if not _row_has_cells(row):
                continue
            i += 1
        topic = FOLLOWED_TOPIC_FIRST + i - 1
        message = FOLLOWED_MESSAGE_FIRST + i - 1
        last, read = FOLLOWED_LAST_PAGE_BASE + i, FOLLOWED_READ_PAGE_BASE + i
        day, hour = followed_date(i)
        for kind, name, raw, pos, cell in row["carriers"]:
            s = html.unescape(raw)
            if kind == "attr":
                if name == "title":
                    if not any(re.fullmatch(t, s) for t in _VF_TITLES):
                        bad(pos, "title attribute")
                    for m in re.finditer(r"Sujet n°(\d+)", s):
                        if int(m.group(1)) != topic:
                            bad(pos, "topic number")
                    for m in re.finditer(r"\(p\.(\d+)\)", s):
                        if int(m.group(1)) not in (1, read):
                            bad(pos, "read page")
                    continue
                if name == "alt":
                    if s not in _VF_ALTS:
                        bad(pos, "alt text")
                    continue
                if name == "src":
                    if not re.fullmatch(r"https://forum-images\.hardware\.fr/[\w./-]+\.(?:gif|png|jpe?g)", s):
                        bad(pos, "image link")
                    continue
                if name == "class":
                    s = _VF_CLASS_TOKEN.sub(" ", s)
                elif name == "name":
                    if _VF_NAME_OK.fullmatch(s) or re.fullmatch(r"[A-Za-z_]+", s):
                        continue
                elif name in _VF_SKIP_ATTRS:
                    continue
                elif name in ("onmouseover", "onmouseout"):
                    s = _VF_ROLL.sub(" ", s)
                if name in ("href", "ondblclick"):
                    target = re.search(r"location\.href='([^']*)'", s)
                    url = target.group(1) if target else s
                    ok = _VF_HEADER_HREF_OK if row["header"] else _VF_HREF_OK
                    if not ok.match(url):
                        bad(pos, "link form")
                    for m in _VF_SUJET_PATH.finditer(s):
                        dirs = [d for d in m.group(1).split("/") if d]
                        if any(not re.fullmatch(r"subcategory-\d+", d) for d in dirs[1:]):
                            bad(pos, "sub-category path")
                        if m.group(2) != FOLLOWED_SLUG % i:
                            bad(pos, "slug")
                        if int(m.group(3)) != topic:
                            bad(pos, "topic id in path")
                        if int(m.group(4)) not in (1, last, read):
                            bad(pos, "page in path")
                    s = _VF_SUJET_PATH.sub(" ", s)
            elif not s.isspace():
                if cell == 3 and not re.fullmatch(r"\s*(?: |Followed topic \d+)?\s*", s):
                    bad(pos, "title")
                if row["header"] and not re.fullmatch(r"\s*Category \d+\s*", s):
                    bad(pos, "category title")
            s = re.sub(r"[A-Za-z_]+\d*[a-z]?\.php", " ", s)
            for m in _VF_DATE.finditer(s):
                if (m.group(1), m.group(2)) != (day, hour):
                    bad(pos, "date")
            s = _VF_DATE.sub(" ", s)
            for m in re.finditer(r"#t(\d+)", s):
                if int(m.group(1)) != message:
                    bad(pos, "message id")
            s = re.sub(r"#t\d+", " ", s)
            for m in re.finditer(r"n°(\d+)", s):
                if int(m.group(1)) != topic:
                    bad(pos, "topic number")
            s = re.sub(r"n°\d+", " ", s)
            for m in re.finditer(r"\(p\.(\d+)\)", s):
                if int(m.group(1)) not in (1, read):
                    bad(pos, "read page")
            s = re.sub(r"\(p\.\d+\)", " ", s)
            for m in re.finditer(r"Followed topic (\d+)", s):
                if int(m.group(1)) != i:
                    bad(pos, "title")
            s = re.sub(r"Followed topic \d+", " ", s)
            for m in re.finditer(r"Category (\d+)", s):
                if int(m.group(1)) - 1 not in range(0, 100):
                    bad(pos, "category title")
            s = re.sub(r"Category \d+", " ", s)
            s = re.sub(r"user\d+", " ", s)
            if kind == "attr":
                for m in _VF_PARAM.finditer(s):
                    key, value = m.group(1), m.group(2)
                    num = int(value) if value.isdigit() else None
                    if key in _VF_FREE_PARAMS:
                        ok = True
                    elif key in _VF_SMALL_PARAMS:
                        ok = num is None or num <= 3
                    elif key == "post":
                        ok = num == topic
                    elif key == "numreponse":
                        ok = num == 0 or num == message
                    elif key == "page":
                        ok = num == 1 or (name in ("href", "ondblclick") and num in (last, read))
                    elif key == "cat":
                        if num is not None and num in _VF_CAT_RANGE:
                            ok = True
                        else:
                            ok = num is None or not headers
                            if num is not None:
                                page_cats.add(num)
                    elif key == "subcat":
                        ok = value == "" or num in _VF_SUBCAT_RANGE
                    else:
                        ok = num is None
                    if not ok:
                        bad(pos, "link parameter %s" % key)
                s = _VF_PARAM.sub(" ", s)
                if name == "value" and re.fullmatch(r"\s*\d+\s*", s):
                    value = int(s)
                    if value in (0, 1, topic) or value in _VF_CAT_RANGE:
                        pass
                    elif not headers:
                        page_cats.add(value)
                    else:
                        bad(pos, "form value")
                    s = " "
            for m in re.finditer(r"\d+", s):
                n = int(m.group(0))
                if n in (0, 1) or n in (topic, message, last, read, FOLLOWED_REPLIES_BASE + i, FOLLOWED_VIEWS_BASE + i):
                    continue
                bad(pos, "number")
    if len(page_cats) > 1:
        res.append((1, 1, "list-row check: several real categories on a page without category headers"))
    return res


def verify_operator_members(text, account):
    """[(line, column, reason)] for an alias user1 or user2 in a member position of a list row that links a real id.

    Only for a page labelled with user1 or user2. A row is exempt only when all its topic links are private
    threads; `post=` and `sujet_N_` forms both count."""
    if not re.search(r"\buser[12]\b", account or ""):
        return []
    res = []
    for row in _walk_rows(text):
        if row["header"]:
            continue
        real = False
        for c in row["carriers"]:
            if c[0] != "attr" or c[1] not in ("href", "ondblclick"):
                continue
            s = html.unescape(c[2])
            if _VF_PRIVATE_LINK.search(s):
                continue
            ids = re.findall(r"(?:^|[?&;])post=(\d+)", s) + re.findall(r"sujet_(\d+)_", s)
            for raw_id in ids:
                if int(raw_id) not in _VF_TOPIC_RANGE and not re.fullmatch(r"99000\d\d", raw_id):
                    real = True
        if real:
            for value, pos in row["members"]:
                if pseudo_key(value) in _VF_OPERATOR_ALIASES:
                    res.append((pos[0], pos[1] + 1, "alias in a member position next to a real id"))
    return res


# REST flag buckets, checked apart from alias_rest_buckets: a JSON walk with its own ranges and patterns.
# Every value of a bucket must be an alias of its position or a known constant; unknown keys fail closed.
_VB_API = "https://forum.hardware.fr/api/forums/hardwarefr/"
_VB_H_ITEM = re.compile(r"categories/(\d+)/(?:subcategories/(\d+)/)?topics/(\d+)/(?:posts/\?page=(\d+)&results_per_page=(\d+))?")
_VB_H_CAT = re.compile(r"categories/(\d+)/(?:subcategories/(\d+)/)?")
_VB_H_LIST = re.compile(r"(?:categories/(\d+)/)?topics/(?:participated|read|favorites)/\?page=(\d+)&results_per_page=(\d+)")
_VB_AUTHOR = re.compile(r"user[0-9]+")
_VB_TNS3 = re.compile(r"[a-z]+-9[01]00[0-9]{2}\.(?:jpe?g|png|gif)")
_VB_META_URL = re.compile(r"categories%s(\d+)%stopics%s(?:participated|read|favorites)\b" % (_SL, _SL, _SL))
_VB_LIST_KEYS = {"page", "results_count", "results_per_page", "resources", "list_type", "type", "href"}
_VB_ITEM_KEYS = {"id", "title", "last_post_date", "is_closed", "is_sticky", "links", "type", "href", "is_read",
                 "flag_owntopic", "last_position", "last_post_read_id"}
_VB_LINK_KEYS = {"forum": ({"linked_type", "type", "href"}, set()),
                 "category": ({"linked_type", "type", "href"}, {"title"}),
                 "subcategory": ({"linked_type", "type", "href"}, set()),
                 "posts": ({"linked_type", "type", "href", "count"}, set()),
                 "last_author": ({"linked_type", "type", "href", "title"}, {"tns3"}),
                 "author": ({"linked_type", "type", "href", "title"}, {"tns3"})}
_VB_LINKED = {"forum": "forum", "category": "forum_category", "subcategory": "forum_subcategory", "posts": "list",
              "last_author": "user", "author": "user"}


def _vb_int(x):
    return isinstance(x, int) and not isinstance(x, bool)


def verify_rest_buckets(text, url=None):
    """[(line, column, reason)] for every value of a REST flag bucket that is not exactly the alias of its position.

    Written apart from alias_rest_buckets: a JSON walk that numbers the topics, categories and sub-categories in
    document order itself, with an exact key set for every kind of dict and every string value compared with its
    alias or constant. A bucket is a JSON with a bucket field, or the answer to a bucket request (`url`).
    [] for any other text."""
    if not looks_json(text):
        return []
    doc = json.loads(text)
    if not is_rest_bucket(doc) and not is_rest_bucket_request(url):
        return []
    res, st = [], {"i": 0, "cats": [], "subs": []}

    def bad(what):
        res.append((1, 1, "rest-bucket check: %s not aliased" % what))

    def keys(d, required, optional=(), what="dict"):
        if not isinstance(d, dict) or not set(required) <= set(d) <= set(required) | set(optional):
            bad(what + " keys")
            return False
        return True

    def alias(kind, n, first):
        """True when n is the next alias of its kind in order of appearance, or one already seen."""
        seen = st[kind]
        if n in seen:
            return True
        if n == first + len(seen):
            seen.append(n)
            return True
        return False

    def api(h, what):
        if not isinstance(h, str) or not h.startswith(_VB_API):
            bad(what + " href")
            return None
        return h[len(_VB_API):]

    def cat_link(link, want=None):
        if not keys(link, {"linked_type", "type", "href"}, {"title"}, "category link"):
            return None
        if link["linked_type"] != "forum_category" or link["type"] != "link":
            bad("category type word")
        rest = api(link["href"], "category")
        m = _VB_H_CAT.fullmatch(rest) if rest is not None else None
        if m is None or m.group(2) or not alias("cats", int(m.group(1)), 101) or (want and int(m.group(1)) != want):
            bad("category href")
            return None
        if "title" in link and link["title"] != "Category %d" % (int(m.group(1)) - 100):
            bad("category title")
        return int(m.group(1))

    def item(it, cat):
        if not keys(it, _VB_ITEM_KEYS, (), "item") or not keys(it["links"], {"forum", "category", "posts", "last_author", "author"},
                                                              {"subcategory"}, "item links"):
            return
        st["i"] += 1
        i = st["i"]
        if it["type"] != "topic":
            bad("item type word")
        if it["id"] != 9800000 + i or not _vb_int(it["id"]):
            bad("topic id")
        if it["title"] != "Followed topic %d" % i:
            bad("title")
        day, hour = followed_date(i)
        if it["last_post_date"] != "%s-%s-%s %s" % (day[6:], day[3:5], day[:2], hour):
            bad("date")
        if it["last_position"] != 200 + i or not _vb_int(it["last_position"]):
            bad("last position")
        if it["last_post_read_id"] != 9810000000 + i or not _vb_int(it["last_post_read_id"]):
            bad("last read id")
        for k in ("is_closed", "is_sticky", "is_read"):
            if not isinstance(it[k], bool):
                bad(k)
        if not _vb_int(it["flag_owntopic"]) or it["flag_owntopic"] not in range(4):
            bad("flag")
        links = it["links"]
        for name, (req, opt) in _VB_LINK_KEYS.items():
            if name in links and name != "category" and keys(links[name], req, opt, name + " link"):
                if links[name]["linked_type"] != _VB_LINKED[name] or links[name]["type"] != "link":
                    bad(name + " type word")
        if "forum" in links and isinstance(links["forum"], dict) and links["forum"].get("href") != _VB_API:
            bad("forum href")
        c = cat_link(links["category"], cat)
        sub = None
        if "subcategory" in links and isinstance(links["subcategory"], dict):
            rest = api(links["subcategory"].get("href"), "subcategory")
            m = _VB_H_CAT.fullmatch(rest) if rest is not None else None
            if m is None or not m.group(2) or int(m.group(1)) != c or not alias("subs", int(m.group(2)), 960001):
                bad("subcategory href")
            else:
                sub = int(m.group(2))
        posts = links["posts"] if isinstance(links["posts"], dict) else {}
        if posts.get("count") != 5000 + i or not _vb_int(posts.get("count")):
            bad("reply count")
        for h, with_posts in ((posts.get("href"), True), (it["href"], False)):
            rest = api(h, "topic")
            m = _VB_H_ITEM.fullmatch(rest) if rest is not None else None
            ok = (m is not None and int(m.group(1)) == c and int(m.group(3)) == 9800000 + i
                  and ((m.group(2) is None and sub is None) or (m.group(2) and int(m.group(2)) == sub)))
            if ok and with_posts:
                ok = m.group(4) is not None and int(m.group(5)) == 40 and int(m.group(4)) == -(-(5000 + i) // 40)
            elif ok:
                ok = m.group(4) is None
            if not ok:
                bad("posts href" if with_posts else "topic href")
        for who in ("last_author", "author"):
            a = links[who]
            if isinstance(a, dict):
                if a.get("href") is not None or ("tns3" in a and (
                        not isinstance(a["tns3"], str) or not _VB_TNS3.fullmatch(a["tns3"]))):
                    bad("avatar")
                if not isinstance(a.get("title"), str) or not _VB_AUTHOR.fullmatch(a["title"]):
                    bad("author name")

    def lst(L, top):
        if not keys(L, _VB_LIST_KEYS, () if top else {"links"}, "list") or not isinstance(L["resources"], list) \
                or not L["resources"]:
            bad("list")
            return
        n = len(L["resources"])
        if L["type"] != "list":
            bad("list type word")
        if L["page"] not in (1, 2) or not _vb_int(L["page"]) or L["results_count"] != n or L["results_per_page"] != n \
                or not _vb_int(n):
            bad("list counts")
        rest = api(L["href"], "list")
        m = _VB_H_LIST.fullmatch(rest) if rest is not None else None
        cat = None
        if m is None or m.group(2) not in ("1", "2"):  # the requested page is echoed in the href
            bad("list href")
        elif L["list_type"] == "list" and top:
            if m.group(1) or m.group(3) not in ("5", "25"):  # the requested size is echoed too
                bad("list href")
        else:
            if not m.group(1) or not alias("cats", int(m.group(1)), 101) or int(m.group(3)) != n:
                bad("list href")
            cat = int(m.group(1)) if m.group(1) else None
        if L["list_type"] == "list" and top:
            for g in L["resources"]:
                if isinstance(g, dict) and g.get("list_type") == "topic" and "links" in g:
                    lst(g, False)
                else:
                    bad("group")
        elif L["list_type"] == "topic":
            if "links" in L:
                if keys(L["links"], {"category"}, (), "list links") and cat_link(L["links"]["category"], cat) != cat:
                    bad("list category")
            elif not top:
                bad("group")
            for it in L["resources"]:
                item(it, cat)
        else:
            bad("list type word")

    if keys(doc, {"resource"}, (), "document"):
        lst(doc["resource"], True)
    return res


def verify_rest_meta(text):
    """[(line, column, reason)] for a capture meta whose URL names a bucket of a category that is not an alias."""
    if not looks_json(text):
        return []
    res = []

    def walk(o):
        if isinstance(o, dict):
            for v in o.values():
                walk(v)
        elif isinstance(o, list):
            for v in o:
                walk(v)
        elif isinstance(o, str):
            for m in _VB_META_URL.finditer(o):
                if int(m.group(1)) not in range(101, 104):
                    res.append((1, 1, "rest-bucket check: category of a URL not aliased"))
    walk(json.loads(text))
    return res


# Alertes Qualitaÿ, checked apart from DISCOVER / AQ_TEXT_RES: an XML parse of the document, then the
# HTML of each RSS description scanned with this verifier's own patterns.
_V_AQ_MASKED = re.compile(r"(?:x|&#?[0-9A-Za-z]+;|[^\w&])*")
# A reporter line: the date in brackets, then the name, in `<b>` for the initiator only (`toyo@96c0aea:rss.php:111-123`), a
# plain name holding no colon (an alias never does), then " :" and the comment.
_V_AQ_REPORTER = re.compile(r"<li>\s*\[[^\]<]*\]\s*(?:<b>([^<]*)</b>|([^<:]*?))\s*:([^<]*)</li>", re.S)
_V_AQ_LI = re.compile(r"<li\b.*?</li>|<li\b.*", re.S | re.I)


def _v_aq_alias(name):
    return FAKE_NAME_RE.fullmatch(re.sub(r"\s+\(initiateur\)$", "", html.unescape(name).strip())) is not None


def verify_aq(text):
    """[(line, column, reason)] for every Alertes Qualitaÿ member or free-text value left real; [] for other files."""
    import xml.etree.ElementTree as ET  # noqa: PLC0415 (only AQ files need it)
    head = text.lstrip("\ufeff \t\r\n")[:400]
    if not head.startswith("<?xml") or not re.search(r"<alertes\b|Alertes Qualita", head):
        return []
    res = []

    def bad(reason):
        res.append((1, 1, "AQ check: " + reason))
    try:
        root = ET.fromstring(text.lstrip("\ufeff").encode("utf-8"))
    except ET.ParseError:
        return [(1, 1, "AQ check: not well-formed XML")]
    for alert in root.iter("alerte"):
        if not FAKE_NAME_RE.fullmatch(alert.get("pseudoInitiateur", "")):
            bad("initiator not aliased (alert %s)" % alert.get("id", "?"))
        if not _V_AQ_MASKED.fullmatch(html.escape(alert.get("nom", ""), quote=False)):
            bad("alert title not masked (alert %s)" % alert.get("id", "?"))
    for n, item in enumerate(root.iter("item"), 1):
        if not _V_AQ_MASKED.fullmatch(html.escape(item.findtext("title", ""), quote=False)):
            bad("RSS item %d title not masked" % n)
        description = item.findtext("description", "")
        # Fail closed: a reporter line of any other shape is neither masked nor checked by the rules above.
        if any(not _V_AQ_REPORTER.fullmatch(li) for li in _V_AQ_LI.findall(description)):
            bad("RSS item %d reporter line of an unknown shape" % n)
        for bold, plain, comment in _V_AQ_REPORTER.findall(description):
            if not _v_aq_alias(bold or plain):
                bad("RSS item %d reporter not aliased" % n)
            if not _V_AQ_MASKED.fullmatch(comment.strip()):
                bad("RSS item %d comment not masked" % n)
    return res


_V_AQ_FAKE_TOPIC = re.compile(r"99\d{5}")
_V_AQ_FAKE_MESSAGE = re.compile(r"991\d{7}")
_V_AQ_FAKE_ALERT = re.compile(r"992\d{4}")
_V_AQ_BODY_FIELDS = frozenset((
    "alerte_qualitay_id", "nom", "topic_id", "topic_titre", "pseudo", "post_id", "post_url", "commentaire"))


AQ_LOCAL_ORIGIN = "local-instance"
AQ_LOCAL_NOTE = "local toyo/aq instance (php -S), not aq.super-h.fr"
# A local capture holds the run's own fake values and no alias table goes over it: every position must take one of
# these forms, so a real id, title or free text that reached a run fails. 13636 is the first id of the published
# schema's AUTO_INCREMENT and 99999 the "no such AQ" probe (T57).
_V_AQ_LOCAL_ALERT = "13636"
_V_AQ_LOCAL_UNKNOWN_ALERT = "99999"
_V_AQ_LOCAL_ID = re.compile(r"700\d{3}")
_V_AQ_LOCAL_URL = re.compile(r"http://192\.0\.2\.1:\d+(/api/addAlerte\.php|/api/getAlertesByTopic\.php(?:\?topic_id=700\d{3})?)")
_V_AQ_LOCAL_NOM = re.compile(r"AQ local (?:test|other|été|\U0001F600)|AQ flood \d+")
_V_AQ_LOCAL_TITLE = re.compile(r"AQ local (?:other )?topic(?: été)?|AQ flood topic \d+")
# #611: a body id may also be empty (an addition), not a number or out of int(11); a comment may be 1024 or 1025 `x`
# (the column's length and one over) or the legacy text with an accent or a character outside the BMP.
_V_AQ_LOCAL_BODY_ID = re.compile(r"700\d{3}|abc|99999999999|")
_V_AQ_LOCAL_LONG_COMMENTS = ("x" * 1024, "x" * 1025)
_V_AQ_LOCAL_POST_URL = re.compile(r"https?://forum\.hardware\.fr/hfr/Discussions/Societe/(?:aq-local-(?:topic|other)|aq-flood-\d+)"
                                  r"-sujet_700\d{3}_1\.htm#t700\d{3}")
_V_AQ_LOCAL_DATE = re.compile(r"[A-Z][a-z]{2}, \d{2} [A-Z][a-z]{2} \d{4} \d{2}:\d{2}:\d{2} GMT")
_V_AQ_LOCAL_TYPES = ("text/plain;charset=UTF-8", "text/xml;charset=UTF-8", "text/html; charset=UTF-8")
_V_AQ_LOCAL_KEYS = frozenset(("id", "account", "method", "url_template", "url", "final_url", "status", "content_type", "date",
                              "redirects", "set_cookie_names", "origin", "note", "private", "response_headers"))
_V_AQ_LOCAL_HEADERS = frozenset(("Host", "Date", "Connection", "X-Powered-By", "Content-type"))
_V_AQ_LOCAL_OPTIONAL_HEADERS = {"Cache-Control": "no-store, no-cache, must-revalidate", "Pragma": "no-cache"}


def _v_aq_local_meta(doc):
    """True for a capture meta that says, or looks like, a local AQ instance (dropping `origin` must not skip the check)."""
    if "origin" in doc:
        return True
    split = urllib.parse.urlsplit(str(doc.get("url") or ""))
    return split.hostname == IP_PLACEHOLDER and split.path.startswith("/api/")


def _v_aq_local_body(body, bad):
    """Report every field of a local create that is not a form of the run (see `_V_AQ_LOCAL_*`)."""
    pairs = urllib.parse.parse_qsl(str(body), keep_blank_values=True)
    f = dict(pairs)
    keys = [k for k, _v in pairs]
    if len(keys) != len(set(keys)) or set(keys) != _V_AQ_BODY_FIELDS:
        bad("the body does not hold exactly the create fields")
    if f.get("alerte_qualitay_id") not in ("-1", _V_AQ_LOCAL_ALERT, _V_AQ_LOCAL_UNKNOWN_ALERT):
        bad("alerte_qualitay_id not a local value")
    if f.get("nom") and not _V_AQ_LOCAL_NOM.fullmatch(f["nom"]):
        bad("nom not a local value")
    if f.get("topic_titre") and not _V_AQ_LOCAL_TITLE.fullmatch(f["topic_titre"]):
        bad("topic_titre not a local value")
    for k in ("topic_id", "post_id"):
        if not _V_AQ_LOCAL_BODY_ID.fullmatch(f.get(k, "")):
            bad("%s not a local id" % k)
    if f.get("pseudo", "") != "" and not FAKE_NAME_RE.fullmatch(f["pseudo"]):
        bad("pseudo not an alias")
    if not _V_AQ_LOCAL_POST_URL.fullmatch(f.get("post_url", "")):
        bad("post_url not a local value")
    # An empty pseudo (#611, an addition missing a field) still sends the legacy text of an alias.
    pseudo = f.get("pseudo") or (f.get("commentaire") or "")[len("post de "):]
    legacy = "post de %s" % (pseudo if FAKE_NAME_RE.fullmatch(pseudo) else f.get("pseudo"))
    if f.get("commentaire") not in (legacy, legacy + " été", legacy + " \U0001F600") + _V_AQ_LOCAL_LONG_COMMENTS:
        bad("commentaire not the legacy text")


def verify_aq_local_meta(doc):
    """[(line, column, reason)] for every position of an `origin: local-instance` meta that is not a form of the run.

    Exact key set, fixed host and paths, closed values, `origin` itself; status, headers and body length are kept
    because the meta is the only record of an empty answer (`T62`, `T67`, `T68`)."""
    res = []

    def bad(reason):
        res.append((1, 0, "AQ local check: " + reason))
    if doc.get("origin") != AQ_LOCAL_ORIGIN:
        bad("origin is not local-instance")
    post = doc.get("method") == "POST"
    keys = _V_AQ_LOCAL_KEYS | ({"request_fields", "request_body"} if post else frozenset()) \
        | ({"file"} if doc.get("file") else {"body_length"})
    for k in sorted(set(doc) - keys):
        bad("unknown key (%s)" % k[:20])
    for k in sorted(keys - set(doc)):
        bad("key missing (%s)" % k)
    m = _V_AQ_LOCAL_URL.fullmatch(str(doc.get("url", "")))
    if not m:
        bad("url not on the local host, or another path")
    elif doc.get("final_url") != doc["url"] or doc.get("url_template") != m.group(1):
        bad("final_url or url_template does not follow url")
    elif post != m.group(1).endswith("addAlerte.php") or doc.get("method") not in ("GET", "POST"):
        bad("method does not fit the path")
    fixed = (("id", bool(re.fullmatch(r"T\d+", str(doc.get("id", ""))))), ("account", doc.get("account") == "anon"),
             ("note", doc.get("note") == AQ_LOCAL_NOTE), ("status", doc.get("status") in (200, 403)),
             ("content_type", doc.get("content_type") in _V_AQ_LOCAL_TYPES), ("redirects", doc.get("redirects") == []),
             ("set_cookie_names", doc.get("set_cookie_names") == []), ("private", doc.get("private") is False),
             ("date", bool(_V_AQ_LOCAL_DATE.fullmatch(str(doc.get("date", ""))))))
    for k, fine in fixed:
        if not fine:
            bad("%s not a local value" % k)
    if post:
        _v_aq_local_body(doc.get("request_body"), bad)
        if sorted(doc.get("request_fields") or []) != sorted(_V_AQ_BODY_FIELDS):
            bad("request_fields do not hold exactly the create fields")
    length = doc.get("body_length", 0)
    if "file" not in doc and (isinstance(length, bool) or not isinstance(length, int) or length < 0):
        bad("body_length not a size")
    headers = doc.get("response_headers")
    if not isinstance(headers, dict):
        bad("response_headers not a dict")
        return res
    for k in sorted(set(headers) - _V_AQ_LOCAL_HEADERS - set(_V_AQ_LOCAL_OPTIONAL_HEADERS) - {"Content-Length"}):
        bad("unknown response header (%s)" % k[:20])
    for k in sorted(_V_AQ_LOCAL_HEADERS - set(headers)):
        bad("response header missing (%s)" % k)
    if not re.fullmatch(r"192\.0\.2\.1:\d+", str(headers.get("Host", ""))):
        bad("Host header not the local host")
    if headers.get("Date") != doc.get("date") or headers.get("Content-type") != doc.get("content_type"):
        bad("Date or Content-type header does not follow the meta")
    if headers.get("Connection") != "close" or not re.fullmatch(r"PHP/\d+\.\d+\.\d+", str(headers.get("X-Powered-By", ""))):
        bad("Connection or X-Powered-By header not a local value")
    if any(k in headers and headers[k] != v for k, v in _V_AQ_LOCAL_OPTIONAL_HEADERS.items()):
        bad("Cache-Control or Pragma header not a local value")
    if "Content-Length" in headers and ("file" in doc or headers["Content-Length"] != str(length)):
        bad("Content-Length header does not follow body_length")
    return res


def verify_aq_local_answer(text, meta):
    """[(line, column, reason)] for an answer of a local instance that is neither a bare code nor a list of the run."""
    def bad(reason):
        return (1, 1, "AQ local check: " + reason)
    if str(meta.get("content_type", "")).startswith("text/plain"):
        return [] if re.fullmatch(r"-?\d{1,3}\s*", text) else [bad("answer is not a bare code")]
    import xml.etree.ElementTree as ET  # noqa: PLC0415 (only AQ files need it)
    # ElementTree drops comments and instructions, which the published file would still hold.
    if re.search(r"<[!?]", re.sub(r"\A\s*<\?xml\s[^>]*\?>", "", text.lstrip("\ufeff"))):
        return [bad("answer holds a comment or an instruction")]
    try:
        root = ET.fromstring(text.lstrip("\ufeff").encode("utf-8"))
    except ET.ParseError:
        return [bad("answer is not a list")]
    if root.tag != "alertes" or (root.text or "").strip() or root.attrib:
        return [bad("answer is not a list")]
    try:
        day = email.utils.parsedate_to_datetime(str(meta.get("date"))).strftime("%d-%m-%Y")
    except (TypeError, ValueError):  # the message would print the value, and CI logs are public
        return [bad("meta date is not a date")]
    res = []
    for alert in root:
        if alert.tag != "alerte" or set(alert.attrib) != {"id", "nom", "pseudoInitiateur", "date", "postsIds"} \
                or len(alert) or (alert.text or "").strip() or (alert.tail or "").strip():
            res.append(bad("alert of an unknown shape"))
            continue
        if alert.get("id") != _V_AQ_LOCAL_ALERT:
            res.append(bad("alert id not a local value"))
        if not all(_V_AQ_LOCAL_ID.fullmatch(i) for i in alert.get("postsIds", "").split(",")):
            res.append(bad("postsIds not local ids"))
        if alert.get("date") != day:
            res.append(bad("alert date is not the day of the run"))
    return res


def _v_aq_host(url):
    return (urllib.parse.urlsplit(str(url or "")).hostname or "").rstrip(".").casefold() == "aq.super-h.fr"


def verify_aq_own(text, own_list=False):
    """[(line, column, reason)] for the AQ shapes of an operator-owned topic that are not aliases.

    Position-based and config-free, independent of the redactor: (1) the `request_body` of an AQ create (every
    field, the permalink included); (2) every alert of a list whose messages are fake ids, or of any list when
    `own_list` (its meta names a fake topic id, `check --corpus`): alert id, message ids, date; (3) the HTTP date of an AQ meta naming a fake topic."""
    res = []
    if own_list and (looks_json(text) or not re.search(r"<alertes\b", text.lstrip("\ufeff \t\r\n")[:400])):
        # The meta names a fake own topic: the file must be an AQ list, anything else is not verifiable.
        return [(1, 1, "AQ own-topic check: file of an own-topic AQ read is not an AQ list")]
    if looks_json(text):
        try:
            doc = json.loads(text)
        except ValueError:
            return res
        if isinstance(doc, dict) and _v_aq_local_meta(doc):
            return verify_aq_local_meta(doc)
        if not isinstance(doc, dict) or not any(_v_aq_host(doc.get(k)) for k in ("url", "final_url")):
            return res
        line = next((i + 1 for i, l in enumerate(text.split("\n")) if '"request_body"' in l), 1)

        def bad(reason):
            res.append((line, 0, "AQ own-topic check: " + reason))
        body = doc.get("request_body")
        if isinstance(body, str):
            pairs = urllib.parse.parse_qsl(body, keep_blank_values=True)
            f = dict(pairs)
            keys = [k for k, _v in pairs]
            if len(keys) != len(set(keys)):
                bad("duplicate field in the body")
            for k in sorted(set(keys) - _V_AQ_BODY_FIELDS):
                bad("unknown field in the body (%s)" % k[:20])
            for k in sorted(_V_AQ_BODY_FIELDS - set(keys)):
                bad("field missing from the body (%s)" % k)
            if f.get("alerte_qualitay_id") != "-1":
                bad("alerte_qualitay_id is not the create marker -1")
            if not _V_AQ_FAKE_TOPIC.fullmatch(f.get("topic_id", "")):
                bad("topic_id not an alias")
            if not _V_AQ_FAKE_MESSAGE.fullmatch(f.get("post_id", "")):
                bad("post_id not an alias")
            if f.get("topic_titre") != OWN_SUBJECT:
                bad("topic_titre not an alias")
            if f.get("nom") != OWN_ALERT_TITLE:
                bad("nom (alert title) not a placeholder")
            if not FAKE_NAME_RE.fullmatch(f.get("pseudo", "")):
                bad("pseudo not an alias")
            if not re.fullmatch(r"post de user\d+", f.get("commentaire", "")):
                bad("commentaire not an alias")
            if not re.fullmatch(r"https://forum\.hardware\.fr/hfr/%s/%s/%s-sujet_99\d{5}_\d+\.htm#t991\d{7}"
                                % (OWN_CATEGORY, OWN_SUBCATEGORY, OWN_SLUG), f.get("post_url", "")):
                bad("post_url (category, slug, topic or message id) not an alias")
        topic = re.search(r"topic_id=(\d+)", str(doc.get("url", "")) + " " + str(doc.get("final_url", "")))
        if (topic and _V_AQ_FAKE_TOPIC.fullmatch(topic.group(1))) or isinstance(body, str):
            if doc.get("date") not in (None, OWN_HTTP_DATE):
                bad("HTTP date not an alias")
            if topic and not _V_AQ_FAKE_TOPIC.fullmatch(topic.group(1)):
                bad("topic_id of the URL not an alias")
        return res
    head = text.lstrip("\ufeff \t\r\n")[:400]
    if not head.startswith("<?xml") or not re.search(r"<alertes\b", head):
        return res
    try:
        import xml.etree.ElementTree as ET  # noqa: PLC0415 (only AQ files need it)
        root = ET.fromstring(text.lstrip("\ufeff").encode("utf-8"))
    except ET.ParseError:
        return [(1, 1, "AQ own-topic check: not well-formed XML")] if own_list else res
    for alert in root.iter("alerte"):
        posts = [p for p in alert.get("postsIds", "").split(",") if p]
        if not own_list and not any(_V_AQ_FAKE_MESSAGE.fullmatch(p) for p in posts):
            continue
        if not _V_AQ_FAKE_ALERT.fullmatch(alert.get("id", "")):
            res.append((1, 1, "AQ own-topic check: alert id not an alias"))
        if not posts or any(not _V_AQ_FAKE_MESSAGE.fullmatch(p) for p in posts):
            res.append((1, 1, "AQ own-topic check: postsIds not aliases"))
        if alert.get("date") != OWN_DATE:
            res.append((1, 1, "AQ own-topic check: alert date not an alias"))
    return res


def verify_structure(text, private=False):
    """Independent check of every member position (HTML or JSON), and of MP subjects when private; [] when clean."""
    if looks_json(text):
        return _verify_json(text)
    v = StructuralVerifier(private=private, copies_ok=bool(_V_MPSTORAGE_SUBJECT_TEXT.search(text)) or _v_fixture_thread(text))
    v.xml = text.lstrip().startswith("<?xml") and not re.search(r"<html\b", text, re.I)
    v.feed(text)
    v.close()
    return v.found


def read_text(path):
    """Read a page as UTF-8, falling back to ISO-8859-1 (legacy: LoginService.swift:137-140)."""
    with open(path, "rb") as fh:
        raw = fh.read()
    try:
        return raw.decode("utf-8"), "utf-8"
    except UnicodeDecodeError:
        return raw.decode("latin-1"), "latin-1"


def cmd_anonymize(args):
    """CLI: anonymize one file, then verify the output."""
    anon = Anonymizer(Config.load(args.config))
    text, enc = read_text(args.input)
    try:
        out = anon.anonymize(text, private=args.private)
    except AnonymizeError as exc:
        _ui.ko("%s: %s; output NOT written" % (args.input, exc))
        return 1
    leaks = anon.findings(out, private=args.private)
    if leaks:
        for line, col, reason in leaks:
            _ui.ko("%s:%d:%d: %s" % (args.output, line, col, reason))
        _ui.ko("output NOT written: anonymization is incomplete")
        return 1
    with open(args.output, "w", encoding=enc, newline="") as fh:
        fh.write(out)
    s = anon.stats
    _ui.ok("%s -> %s (%d obfuscated links re-encoded, %d other members, %d private bodies)" % (
        args.input, args.output, s["tokens"], s["others"], s["private_blocks"]))
    if s["undecoded_tokens"]:
        _ui.warn("%d obfuscated token(s) could not be decoded and were left as is" % s["undecoded_tokens"])
    return 0


def corpus_entries(folder):
    """[(path, private, account)] for every capture of a corpus folder, from its <id>.meta.json files.

    Raises ValueError for a meta without a matching file or a capture file no meta describes."""
    entries, described = [], set()
    for name in sorted(os.listdir(folder)):
        if not name.endswith(".meta.json"):
            continue
        meta_path = os.path.join(folder, name)
        with open(meta_path, encoding="utf-8") as fh:
            meta = json.load(fh)
        entries.append((meta_path, False, None))
        described.add(name)
        if meta.get("file"):
            path = os.path.join(folder, meta["file"])
            if not os.path.isfile(path):
                raise ValueError("%s: file %s is missing" % (name, meta["file"]))
            entries.append((path, meta_is_private(meta), meta.get("account")))
            described.add(meta["file"])
    orphans = [n for n in sorted(os.listdir(folder)) if n not in described and not n.endswith(".md")]
    if orphans:
        raise ValueError("files without a meta: %s" % ", ".join(orphans))
    return entries


def _own_aq_list_files(folder):
    """Paths of the corpus files whose meta is an AQ read naming a fake own-topic id: every alert in them must be an alias."""
    paths = set()
    for name in sorted(os.listdir(folder)):
        if not name.endswith(".meta.json"):
            continue
        with open(os.path.join(folder, name), encoding="utf-8") as fh:
            meta = json.load(fh)
        topic = re.search(r"topic_id=(\d+)", str(meta.get("url", "")) + " " + str(meta.get("final_url", "")))
        if meta.get("file") and _v_aq_host(meta.get("url")) and topic and _V_AQ_FAKE_TOPIC.fullmatch(topic.group(1)):
            paths.add(os.path.join(folder, meta["file"]))
    return paths


def _local_aq_files(folder):
    """{path: meta} of the corpus files whose meta is an `origin: local-instance` capture: every answer in them is checked."""
    paths = {}
    for name in sorted(os.listdir(folder)):
        if not name.endswith(".meta.json"):
            continue
        with open(os.path.join(folder, name), encoding="utf-8") as fh:
            meta = json.load(fh)
        if meta.get("file") and "origin" in meta:
            paths[os.path.join(folder, meta["file"])] = meta
    return paths


def meta_urls(folder, cache):
    """{capture file: final URL or URL} of the metas next to a file, for the checks that depend on the request."""
    if folder not in cache:
        urls = {}
        for name in os.listdir(folder):
            if name.endswith(".meta.json"):
                try:
                    with open(os.path.join(folder, name), encoding="utf-8") as fh:
                        meta = json.load(fh)
                except (OSError, ValueError):
                    continue
                if isinstance(meta, dict) and meta.get("file"):
                    urls[meta["file"]] = meta.get("final_url") or meta.get("url")
        cache[folder] = urls
    return cache[folder]


def cmd_check(args):
    """CLI: verify files (or a whole corpus); exit non-zero when any file leaks."""
    anon = Anonymizer(Config.load(args.config) if args.config else Config())
    try:
        entries = corpus_entries(args.corpus) if args.corpus else [(f, args.private, args.account) for f in args.files]
    except (OSError, ValueError) as exc:
        _ui.ko(str(exc))
        return 1
    bad, url_cache = 0, {}
    own_aq_lists = _own_aq_list_files(args.corpus) if args.corpus else set()
    local_aq = _local_aq_files(args.corpus) if args.corpus else {}
    for path, private, account in entries:
        try:
            text, _enc = read_text(path)
        except OSError as exc:
            _ui.ko("%s: %s" % (path, exc.strerror))
            bad += 1
            continue
        url = meta_urls(os.path.dirname(os.path.abspath(path)), url_cache).get(os.path.basename(path))
        leaks = anon.findings(text, private=private, account=account, url=url)
        if path in own_aq_lists:
            leaks += verify_aq_own(text, own_list=True)
        if path in local_aq:
            leaks += verify_aq_local_answer(text, local_aq[path])
        for line, col, reason in leaks:
            _ui.ko("%s:%d:%d: %s" % (path, line, col, reason))
        if leaks:
            bad += 1
        elif not args.quiet:
            _ui.ok("%s: clean" % path)
    if args.corpus:
        (_ui.ko if bad else _ui.ok)("%d of %d corpus files clean" % (len(entries) - bad, len(entries)))
    return 1 if bad else 0


def main(argv=None):
    """Entry point."""
    argv = list(sys.argv[1:] if argv is None else argv)
    if argv and argv[0] == "check":
        p = argparse.ArgumentParser(prog="anonymize.py check", description="Verify anonymized files.")
        p.add_argument("--config", help="local JSON config: also look for the operator pseudos, e-mails, ids")
        p.add_argument("--private", action="store_true", help="also require message bodies to be replaced")
        p.add_argument("--corpus", help="check every capture of this folder (--private read from each meta)")
        p.add_argument("--account", help="capture account label of the files (`user1`, `user2`, `anon`; with --corpus it is read from each meta)")
        p.add_argument("--quiet", action="store_true", help="print failures only")
        p.add_argument("files", nargs="*")
        args = p.parse_args(argv[1:])
        if bool(args.corpus) == bool(args.files):
            p.error("give either --corpus DIR or files")
        return cmd_check(args)
    p = argparse.ArgumentParser(prog="anonymize.py", description="Anonymize a captured HFR page.")
    p.add_argument("--config", required=True, help="local JSON config (git-ignored)")
    p.add_argument("--private", action="store_true", help="replace message bodies (private messages)")
    p.add_argument("input")
    p.add_argument("output")
    args = p.parse_args(argv)
    if os.path.abspath(args.input) == os.path.abspath(args.output):
        _ui.ko("input and output must differ")
        return 2
    return cmd_anonymize(args)


if __name__ == "__main__":
    sys.exit(main())

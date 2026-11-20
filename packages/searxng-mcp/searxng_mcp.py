"""MCP server for the local LLM: SearXNG web search, page reading and
harm-reduction lookups (PsychonautWiki, TripSit, dose.wiki)."""

import os
import re
import time

import httpx
from bs4 import BeautifulSoup
from mcp.server.fastmcp import FastMCP
from mcp.server.transport_security import TransportSecuritySettings

SEARXNG_URL = os.environ.get("SEARXNG_URL", "http://127.0.0.1:8888")

# Extra browser origins allowed through DNS-rebinding protection, e.g. the
# llama.cpp web UI opened from another device and proxied via /cors-proxy.
EXTRA_ORIGINS = os.environ.get("MCP_ALLOWED_ORIGINS", "").split()

mcp = FastMCP(
    "searxng",
    host=os.environ.get("MCP_HOST", "127.0.0.1"),
    port=int(os.environ.get("MCP_PORT", "8889")),
    stateless_http=True,
    json_response=True,
    transport_security=TransportSecuritySettings(
        enable_dns_rebinding_protection=True,
        allowed_hosts=["127.0.0.1:*", "localhost:*", "[::1]:*"],
        allowed_origins=[
            "http://127.0.0.1:*",
            "http://localhost:*",
            "http://[::1]:*",
            *EXTRA_ORIGINS,
        ],
    ),
)


@mcp.tool()
async def web_search(
    query: str,
    max_results: int = 10,
    language: str = "auto",
    time_range: str | None = None,
    categories: str = "general",
) -> str:
    """Search the web via SearXNG.

    Args:
        query: Search query.
        max_results: Number of results to return (1-30).
        language: Result language code, e.g. "en", "ru", or "auto".
        time_range: Optional recency filter: "day", "month" or "year".
        categories: SearXNG categories, e.g. "general", "news", "it".
    """
    params = {
        "q": query,
        "format": "json",
        "language": language,
        "categories": categories,
    }
    if time_range:
        params["time_range"] = time_range

    async with httpx.AsyncClient(timeout=30) as client:
        resp = await client.get(f"{SEARXNG_URL}/search", params=params)
        resp.raise_for_status()
        data = resp.json()

    results = data.get("results", [])[: max(1, min(max_results, 30))]
    if not results:
        return f"No results for: {query}"

    lines = []
    for i, r in enumerate(results, 1):
        lines.append(f"{i}. {r.get('title', '').strip()}")
        lines.append(f"   {r.get('url', '')}")
        if r.get("publishedDate"):
            lines.append(f"   published: {r['publishedDate']}")
        content = (r.get("content") or "").strip()
        if content:
            lines.append(f"   {content}")
    return "\n".join(lines)


# Tool output lands in a 32k-token context, so every result is capped.
MAX_CHARS = 8000
USER_AGENT = "Mozilla/5.0 (X11; Linux x86_64) searxng-mcp"


def _cap(text: str, limit: int = MAX_CHARS) -> str:
    text = re.sub(r"\n{3,}", "\n\n", text).strip()
    if len(text) > limit:
        return text[:limit] + "\n[... truncated]"
    return text


BLOCK_TAGS = [
    "p", "div", "li", "tr", "section", "article", "br", "dt", "dd",
    "h1", "h2", "h3", "h4", "h5", "h6", "table", "ul", "ol", "blockquote",
]


def _html_text(node) -> str:
    """Readable text: blocks on their own lines, inline text kept together."""
    for tag in node.find_all(
        ["script", "style", "nav", "footer", "svg", "noscript", "template"]
    ):
        tag.decompose()
    for tag in node.find_all(BLOCK_TAGS):
        tag.insert_before("\n")
        tag.insert_after("\n")
    # Adjacent <span>s are often label/value pairs ("Light" "0.25-0.5 mg").
    for tag in node.find_all(["span", "td", "th"]):
        tag.insert_after(" ")
    text = node.get_text("")
    text = re.sub(r"[ \t\xa0]+", " ", text)
    lines = [ln.strip() for ln in text.split("\n")]
    return "\n".join(ln for ln in lines if ln)


@mcp.tool()
async def read_page(url: str, max_chars: int = MAX_CHARS) -> str:
    """Open a web page and return its readable text.

    Use it to read a result from web_search in full instead of relying on the
    short snippet.

    Args:
        url: Full http(s) URL.
        max_chars: Maximum characters to return (up to 8000).
    """
    if not url.startswith(("http://", "https://")):
        return "Only http(s) URLs are supported."
    async with httpx.AsyncClient(
        timeout=30, follow_redirects=True, headers={"User-Agent": USER_AGENT}
    ) as client:
        resp = await client.get(url)
    if resp.status_code >= 400:
        return f"HTTP {resp.status_code} for {url}"
    ctype = resp.headers.get("content-type", "")
    if "html" not in ctype:
        return _cap(resp.text, min(max_chars, MAX_CHARS))
    soup = BeautifulSoup(resp.text, "html.parser")
    node = soup.find("main") or soup.find("article") or soup.body or soup
    return _cap(f"{url}\n\n{_html_text(node)}", min(max_chars, MAX_CHARS))


# --- PsychonautWiki ---------------------------------------------------------

PW_QUERY = """
query ($q: String!) {
  substances(query: $q) {
    name url addictionPotential toxicity crossTolerances
    tolerance { full half zero }
    roas {
      name
      bioavailability { min max }
      dose { units threshold heavy light { min max } common { min max } strong { min max } }
      duration {
        onset { min max units } comeup { min max units } peak { min max units }
        offset { min max units } afterglow { min max units } total { min max units }
      }
    }
    dangerousInteractions { name }
    unsafeInteractions { name }
    uncertainInteractions { name }
  }
}
"""


def _rng(r, units=""):
    if not r:
        return None
    lo, hi = r.get("min"), r.get("max")
    u = units or r.get("units") or ""
    if lo is None and hi is None:
        return None
    if lo is None or lo == hi:
        return f"{hi:g} {u}".strip()
    if hi is None:
        return f"{lo:g}+ {u}".strip()
    return f"{lo:g}-{hi:g} {u}".strip()


@mcp.tool()
async def psychonautwiki(substance: str) -> str:
    """Look up a substance on PsychonautWiki: doses per route of
    administration, duration, tolerance, addiction potential and dangerous /
    unsafe / uncertain combinations. Accepts common names and brand names
    (e.g. "xanax", "ketamine", "DMT").

    Args:
        substance: Substance name in English.
    """
    async with httpx.AsyncClient(timeout=30) as client:
        resp = await client.post(
            "https://api.psychonautwiki.org/",
            json={"query": PW_QUERY, "variables": {"q": substance}},
        )
        resp.raise_for_status()
        subs = (resp.json().get("data") or {}).get("substances") or []
    if not subs:
        return f"PsychonautWiki: no substance found for '{substance}'."

    s = subs[0]
    out = [f"PsychonautWiki: {s['name']} ({s.get('url')})"]
    for roa in s.get("roas") or []:
        out.append(f"\nRoute: {roa['name']}")
        d = roa.get("dose")
        if d:
            u = d.get("units") or ""
            parts = []
            if d.get("threshold") is not None:
                parts.append(f"threshold {d['threshold']:g} {u}")
            for k in ("light", "common", "strong"):
                v = _rng(d.get(k), u)
                if v:
                    parts.append(f"{k} {v}")
            if d.get("heavy") is not None:
                parts.append(f"heavy {d['heavy']:g}+ {u}")
            out.append("  Dose: " + "; ".join(parts))
        b = _rng(roa.get("bioavailability"), "%")
        if b:
            out.append(f"  Bioavailability: {b}")
        dur = roa.get("duration") or {}
        dparts = [f"{k} {v}" for k in dur if (v := _rng(dur[k]))]
        if dparts:
            out.append("  Duration: " + "; ".join(dparts))

    tol = s.get("tolerance") or {}
    tparts = [f"{k}: {v}" for k, v in tol.items() if v]
    if tparts:
        out.append("\nTolerance: " + "; ".join(tparts))
    if s.get("crossTolerances"):
        out.append("Cross-tolerance with: " + ", ".join(s["crossTolerances"]))
    if s.get("addictionPotential"):
        out.append(f"Addiction potential: {s['addictionPotential']}")
    if s.get("toxicity"):
        out.append("Toxicity: " + "; ".join(s["toxicity"]))
    for key, label in (
        ("dangerousInteractions", "DANGEROUS combinations"),
        ("unsafeInteractions", "Unsafe combinations"),
        ("uncertainInteractions", "Uncertain combinations"),
    ):
        names = [i["name"] for i in s.get(key) or []]
        if names:
            out.append(f"{label}: " + ", ".join(names))
    return _cap("\n".join(out))


# --- TripSit ----------------------------------------------------------------

# The TripSit API rate-limits quickly; its source data on GitHub does not.
TS_BASE = "https://raw.githubusercontent.com/TripSit/drugs/main"
TS_TTL = 24 * 3600
_ts_cache: dict = {"at": 0.0, "drugs": {}, "combos": {}}

# TripSit drug categories that have their own entry in combos.json.
TS_CATEGORY_COMBO = {
    "benzodiazepine": "benzodiazepines",
    "opioid": "opioids",
    "ssri": "ssris",
}
TS_ALIASES = {
    "ghb": "ghb/gbl",
    "gbl": "ghb/gbl",
    "dxm": "dextromethorphan",
    "psilocybin": "mushrooms",
    "maoi": "maois",
    "ssri": "ssris",
    "opioid": "opioids",
    "benzodiazepine": "benzodiazepines",
    "benzos": "benzodiazepines",
    "weed": "cannabis",
    "thc": "cannabis",
    "nitrous oxide": "nitrous",
    "amphetamine": "amphetamines",
}


async def _ts_load():
    if time.time() - _ts_cache["at"] < TS_TTL and _ts_cache["drugs"]:
        return _ts_cache["drugs"], _ts_cache["combos"]
    async with httpx.AsyncClient(timeout=60) as client:
        drugs = (await client.get(f"{TS_BASE}/drugs.json")).json()
        combos = (await client.get(f"{TS_BASE}/combos.json")).json()
    _ts_cache.update(at=time.time(), drugs=drugs, combos=combos)
    return drugs, combos


def _ts_find(drugs: dict, name: str):
    key = name.strip().lower()
    if key in drugs:
        return drugs[key]
    for d in drugs.values():
        if key in (a.lower() for a in d.get("aliases", [])):
            return d
    return None


def _ts_combo_key(drugs: dict, combos: dict, name: str):
    key = name.strip().lower()
    key = TS_ALIASES.get(key, key)
    if key in combos:
        return key
    d = _ts_find(drugs, key)
    if d:
        if d["name"] in combos:
            return d["name"]
        for c in d.get("categories", []):
            if c in TS_CATEGORY_COMBO:
                return TS_CATEGORY_COMBO[c]
    return None


@mcp.tool()
async def tripsit(substance: str) -> str:
    """Look up a substance on TripSit: oral/other doses, onset, duration,
    after-effects, effects and what to avoid. Accepts common names and
    aliases (e.g. "xanax", "molly").

    Args:
        substance: Substance name in English.
    """
    drugs, _ = await _ts_load()
    d = _ts_find(drugs, substance)
    if not d:
        return f"TripSit: no substance found for '{substance}'."
    p = d.get("properties", {})
    out = [f"TripSit: {d.get('pretty_name', d['name'])} (https://drugs.tripsit.me/{d['name']})"]
    if d.get("aliases"):
        out.append("Aliases: " + ", ".join(d["aliases"]))
    if d.get("categories"):
        out.append("Categories: " + ", ".join(d["categories"]))
    for k in ("summary", "dose", "onset", "duration", "after-effects", "avoid", "bioavailability", "dose_to_diazepam"):
        if p.get(k):
            out.append(f"{k.capitalize()}: {p[k]}")
    if d.get("formatted_effects"):
        out.append("Effects: " + ", ".join(d["formatted_effects"]))
    return _cap("\n".join(out))


@mcp.tool()
async def tripsit_combo(substance_a: str, substance_b: str) -> str:
    """Check how dangerous it is to combine two substances, using the TripSit
    combination chart. Returns a risk level (Low Risk & Synergy, Low Risk & No
    Synergy, Low Risk & Decrease, Caution, Unsafe, Dangerous) and a note.
    Works with specific substances and classes such as "benzodiazepines",
    "opioids", "ssris", "maois", "alcohol".

    Args:
        substance_a: First substance or class, in English.
        substance_b: Second substance or class, in English.
    """
    drugs, combos = await _ts_load()
    ka = _ts_combo_key(drugs, combos, substance_a)
    kb = _ts_combo_key(drugs, combos, substance_b)
    missing = [n for n, k in ((substance_a, ka), (substance_b, kb)) if not k]
    if missing:
        return (
            f"TripSit combo chart has no entry for: {', '.join(missing)}. "
            f"Covered: {', '.join(sorted(combos))}. "
            "Check psychonautwiki or dosewiki interactions instead."
        )
    if ka == kb:
        return f"Both map to the same TripSit class '{ka}'; the chart does not rate a class with itself."
    c = combos[ka].get(kb) or combos[kb].get(ka)
    if not c:
        return f"TripSit has no rating for {ka} + {kb}."
    out = [f"TripSit combo: {ka} + {kb} -> {c.get('status')}"]
    if c.get("note"):
        out.append(f"Note: {c['note']}")
    return "\n".join(out)


# --- dose.wiki --------------------------------------------------------------

# dose.wiki wraps each article section in <section id="...">.
DW_SECTIONS = {
    "dosage": "dosage-duration",
    "effects": "subjective-effects",
    "reagents": "reagent-testing",
    "pharmacology": "pharmacology",
    "interactions": "interactions",
    "tolerance": "tolerance",
    "harm": "harm-potential",
    "legality": "legality",
}
DW_DEFAULT_SECTIONS = ["dosage", "interactions", "tolerance", "harm"]


@mcp.tool()
async def dosewiki(substance: str, sections: list[str] | None = None) -> str:
    """Look up a substance on dose.wiki. Returns the warning banner plus the
    chosen article sections. Section keys: "dosage" (doses + duration),
    "interactions", "tolerance", "harm" (addiction, toxicity, risks),
    "effects", "reagents", "pharmacology", "legality".
    Default: dosage, interactions, tolerance, harm.

    Args:
        substance: Substance name in English, e.g. "alprazolam", "ketamine".
        sections: Optional list of section keys to return.
    """
    slug = re.sub(r"[^a-z0-9-]+", "-", substance.strip().lower()).strip("-")
    url = f"https://dose.wiki/{slug}"
    async with httpx.AsyncClient(
        timeout=30, follow_redirects=True, headers={"User-Agent": USER_AGENT}
    ) as client:
        resp = await client.get(url)
    if resp.status_code == 404:
        return (
            f"dose.wiki: no page at {url}. Try the generic name, or "
            f"web_search 'site:dose.wiki {substance}' and read_page the result."
        )
    resp.raise_for_status()

    soup = BeautifulSoup(resp.text, "html.parser")
    out = [f"dose.wiki: {url}"]

    # Warning banner: a <p> starting with "WARNING", its details in the
    # sibling block; both share one parent.
    label = soup.find("span", string=re.compile(r"^\s*WARNING\s*$"))
    if label and label.parent and label.parent.parent:
        out.append(_html_text(label.parent.parent))

    keys = [k.strip().lower() for k in (sections or DW_DEFAULT_SECTIONS)]
    unknown = [k for k in keys if k not in DW_SECTIONS]
    seen = set()
    for key in keys:
        sec_id = DW_SECTIONS.get(key)
        if not sec_id or sec_id in seen:
            continue
        seen.add(sec_id)
        # The page streams some sections twice (visible + hidden copy).
        sec = soup.find("section", id=sec_id)
        if sec:
            out.append("\n" + _html_text(sec))
    if unknown:
        out.append(f"\nUnknown section keys: {', '.join(unknown)}. Valid: {', '.join(DW_SECTIONS)}.")
    return _cap("\n".join(out))


# --- Wikipedia --------------------------------------------------------------

WIKI_UA = "searxng-mcp/1.0 (local LLM tool)"


def _wiki_sections(text: str):
    """Split a plaintext extract into (title, body) pairs; "" is the lead."""
    parts = re.split(r"^(={2,})\s*(.+?)\s*\1\s*$", text, flags=re.M)
    sections = [("", parts[0].strip())]
    for i in range(1, len(parts) - 2, 3):
        level, title, body = len(parts[i]), parts[i + 1], parts[i + 2].strip()
        sections.append(("  " * (level - 2) + title, body))
    return sections


@mcp.tool()
async def wikipedia(query: str, lang: str = "en", section: str | None = None) -> str:
    """Read a Wikipedia article. Good for general facts, science, history,
    technology and prescription medications (pharmacology, half-life, drug
    interactions). Not a source for recreational doses.

    Without `section` it returns the article's lead plus its list of
    sections; call again with `section` to read one of them.

    Args:
        query: Article title or search query.
        lang: Wikipedia language: "en" (more detailed) or "ru".
        section: Optional section title to return, e.g. "Pharmacology".
    """
    if not re.fullmatch(r"[a-z]{2,3}", lang):
        return "lang must be a language code like 'en' or 'ru'."
    api = f"https://{lang}.wikipedia.org/w/api.php"
    async with httpx.AsyncClient(timeout=30, headers={"User-Agent": WIKI_UA}) as client:
        found = (await client.get(api, params={
            "action": "query", "list": "search", "srsearch": query,
            "srlimit": 5, "format": "json", "formatversion": 2,
        })).json()
        hits = [h["title"] for h in found.get("query", {}).get("search", [])]
        if not hits:
            return f"Wikipedia ({lang}): nothing found for '{query}'."
        page = (await client.get(api, params={
            "action": "query", "prop": "extracts", "explaintext": 1,
            "redirects": 1, "titles": hits[0], "format": "json", "formatversion": 2,
        })).json()["query"]["pages"][0]

    title = page["title"]
    url = f"https://{lang}.wikipedia.org/wiki/{title.replace(' ', '_')}"
    sections = _wiki_sections(page.get("extract", ""))
    out = [f"Wikipedia: {title} ({url})"]

    if section:
        want = section.strip().lower()
        match = next((s for s in sections[1:] if s[0].strip().lower() == want), None)
        match = match or next((s for s in sections[1:] if want in s[0].lower()), None)
        if not match:
            names = ", ".join(s[0].strip() for s in sections[1:])
            return f"{out[0]}\nNo section '{section}'. Sections: {names}"
        # Include nested subsections that follow the matched heading.
        idx = sections.index(match)
        depth = len(match[0]) - len(match[0].lstrip())
        chunk = [match]
        for s in sections[idx + 1:]:
            if len(s[0]) - len(s[0].lstrip()) <= depth:
                break
            chunk.append(s)
        out += [f"\n## {t.strip()}\n{b}" for t, b in chunk if b or t]
    else:
        out.append(sections[0][1] or "(no lead text)")
        toc = [s[0] for s in sections[1:]]
        if toc:
            out.append("\nSections (pass one as `section`):\n" + "\n".join(toc))
        if len(hits) > 1:
            out.append("\nOther matches: " + "; ".join(hits[1:]))
    return _cap("\n".join(out))


def main():
    mcp.run(transport="streamable-http")


if __name__ == "__main__":
    main()

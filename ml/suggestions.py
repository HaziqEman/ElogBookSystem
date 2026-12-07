import re
from typing import Optional, Sequence

from checker_features import learning_rule, outcome_rule

KNOWN_TOOLS = [
    (r"\bnetacad\b|\bcisco\s+networking\s+academy\b", "Netacad"),
    (r"\bpacket\s+tracer\b", "Packet Tracer"),
    (r"\b(?:vs\s*studio\s*code|visual\s+studio\s+code|vs\s*code|vscode)\b", "VS Code"),
    (r"\bandroid\s+studio\b", "Android Studio"),
    (r"\bjava\b", "Java"),
    (r"\bphp\b", "PHP"),
    (r"\bpython\b", "Python"),
    (r"\bjavascript\b|\bjs\b", "JavaScript"),
    (r"\btypescript\b", "TypeScript"),
    (r"(?<!\w)c#(?!\w)|\bc\s*sharp\b", "C#"),
    (r"(?<!\w)c\+\+(?!\w)", "C++"),
    (r"\bhtml\b", "HTML"),
    (r"\bcss\b", "CSS"),
    (r"\bsql\b", "SQL"),
    (r"\bmysql\b", "MySQL"),
    (r"\bphpmyadmin\b", "phpMyAdmin"),
    (r"\blaravel\b", "Laravel"),
    (r"\bcodeigniter\b", "CodeIgniter"),
    (r"\bbootstrap\b", "Bootstrap"),
    (r"\btailwind(?:\s*css)?\b", "Tailwind CSS"),
    (r"\breact(?:\.?js)?\b", "React"),
    (r"\bvue(?:\.?js)?\b", "Vue.js"),
    (r"\bnode(?:\.?js)?\b", "Node.js"),
    (r"\bflutter\b", "Flutter"),
    (r"\bionic\b", "Ionic"),
    (r"\bfirebase\b", "Firebase"),
    (r"\bwordpress\b", "WordPress"),
    (r"\bxampp\b", "XAMPP"),
    (r"\blaragon\b", "Laragon"),
    (r"\bgithub\b", "GitHub"),
    (r"\bgit\b", "Git"),
    (r"\bdocker\b", "Docker"),
    (r"\bpostman\b", "Postman"),
    (r"\bfigma\b", "Figma"),
    (r"\bcanva\b", "Canva"),
    (r"\bphotoshop\b", "Photoshop"),
    (r"\btrello\b", "Trello"),
    (r"\bjira\b", "Jira"),
    (r"\bwebex\b", "Webex"),
    (r"\bzoom\b", "Zoom"),
    (r"\bexcel\b", "Excel"),
    (r"\bpowerpoint\b", "PowerPoint"),
    (r"\b(?:microsoft|ms)\s+word\b|\bword\s+document\b", "Word"),
    (
        r"\bgoogle\s+(?:sheets?|docs?|dokumen|drive|forms?)\b",
        "Google Workspace",
    ),
    (r"\bcutting\s+machine\b|\bmesin\s+pemotong\b", "cutting machine"),
    (r"\blaminat(?:or|ing\s+machine)\b", "laminator"),
    (
        r"\bphotostat\b|\bphotocopier\b|\bmesin\s+fotokopi\b",
        "photocopier",
    ),
    (r"\bheyzine\b", "Heyzine"),
    (r"\bopac\b", "OPAC"),
    (r"\bkoha\b", "Koha"),
    (r"\bscopus\b", "Scopus"),
    (r"\bweb\s+of\s+science\b", "Web of Science"),
    (r"\blibguide\b", "LibGuide"),
    (r"\brfid\b", "RFID"),
    (r"\bpdf\b", "PDF"),
    (r"\bmpay\b", "MPay"),
]

KNOWN_TOPICS = [
    (r"\bcomputers?\b|\bpc\b|\bkomputer\b", "computer"),
    (r"\bserver\b|\bpelayan\b", "server"),
    (r"\bwi-?fi\b|\bnetwork\b|\brangkaian\b", "network"),
    (r"\bweb\s*site\b|\blaman\s+web\b|\bweb\s*page\b|\bportal\b", "website"),
    (r"\bslides?\b|\bpresentation\b|\bslaid\b|\bpembentangan\b", "slides"),
    (r"\breport\b|\blaporan\b", "report"),
    (r"\bposter\b", "poster"),
    (r"\bvideo\b", "video"),
    (r"\bdatabase\b|\bpangkalan\s+data\b", "database"),
    (r"\blogin\b|\bauthentication\b", "login"),
    (r"\bdashboard\b", "dashboard"),
    (r"\bform\b|\bborang\b", "form"),
    (r"\bapi\b", "API"),
    (r"\bmobile\s+app\b|\bapp\b|\baplikasi\b", "app"),
    (r"\bsystem\b|\bsistem\b", "system"),
    (r"\bmodule\b|\bmodul\b", "module"),
    (r"\bshelving\b|\bshelf\s+reading\b", "shelving"),
    (r"\bcatalogu?ing\b|\bcall\s+number\b", "cataloguing"),
    (r"\bscanning\b|\bscan\b|\bimbas\b", "scanning"),
    (r"\btesting\b|\btest\b|\bujian\b", "testing"),
    (r"\bdocumentation\b|\bdokumentasi\b", "documentation"),
]


def normalize_text(text: str) -> str:
    normalized = str(text)
    for source, replacement in (
        ("\u2018", "'"),
        ("\u2019", "'"),
        ("\u201c", '"'),
        ("\u201d", '"'),
    ):
        normalized = normalized.replace(source, replacement)
    normalized = " ".join(normalized.split())

    letters = [character for character in normalized if character.isalpha()]
    if letters and sum(character.isupper() for character in letters) / len(letters) > 0.6:
        normalized = normalized.lower()

    return re.sub(
        r"\b(Mr|Mrs|Ms|Miss|Dr)\.?\s+(?:\[NAME\]|[\w'’-]+)",
        lambda match: f"{match.group(1)} [NAME]",
        normalized,
        flags=re.IGNORECASE,
    )


def extract_tools_and_topics(text: str, max_topics: int = 2):
    cleaned = " ".join(str(text).split())
    tools_found = []
    for pattern, canonical in KNOWN_TOOLS:
        if re.search(pattern, cleaned, flags=re.IGNORECASE):
            if canonical not in tools_found:
                tools_found.append(canonical)

    topics = []
    for pattern, canonical in KNOWN_TOPICS:
        if re.search(pattern, cleaned, flags=re.IGNORECASE):
            if canonical not in topics:
                topics.append(canonical)
            if len(topics) >= max_topics:
                break

    return tools_found, topics


def short_draft_reply(text: str) -> dict:
    tools, topics = extract_tools_and_topics(text)
    if tools:
        return {
            "acknowledged": f"You mentioned {tools[0]}.",
            "tools_detected": tools,
            "topics_detected": topics,
            "suggestions": [
                f"What did you do with {tools[0]}, and what was the result?"
            ],
        }

    return {
        "acknowledged": None,
        "tools_detected": [],
        "topics_detected": topics,
        "suggestions": ["Write 2 to 3 sentences about what you did today."],
    }


def _join_items(items: Sequence[str]) -> str:
    if len(items) == 1:
        return items[0]
    if len(items) == 2:
        return f"{items[0]} and {items[1]}"
    return f"{', '.join(items[:-1])}, and {items[-1]}"


def generate_suggestions(
    text: str,
    probs: Sequence[float],
    thresholds: Optional[Sequence[float]] = None,
    max_suggestions: int = 2,
) -> dict:
    if thresholds is None:
        thresholds = [0.5, 0.5, 0.5, 0.5]
    if len(probs) != 4 or len(thresholds) != 4:
        raise ValueError("probs and thresholds must contain four label values.")

    p_done, p_tools, p_outcome, p_learning = [float(value) for value in probs]
    th_done, th_tools, th_outcome, th_learning = [
        float(value) for value in thresholds
    ]

    tools_found, topics = extract_tools_and_topics(text)
    topic = _join_items(topics) if topics else None
    tool = _join_items(tools_found) if tools_found else None
    topic_text = topic or "this task"

    candidates = []
    if not outcome_rule(text) and p_outcome < th_outcome:
        if topic:
            candidates.append(f"Did you finish {topic}, or is it still in progress?")
        else:
            candidates.append(
                "What was the result? Did it work, or is it still in progress?"
            )

    if p_done < th_done:
        if topic:
            candidates.append(f"Which specific part of {topic} did you work on?")
        else:
            candidates.append("What specific task did you work on today?")

    if not tools_found and p_tools < th_tools:
        candidates.append(f"Which tool or software did you use for {topic_text}?")

    if not learning_rule(text) and p_learning < th_learning:
        if topic and tool:
            candidates.append(
                f"What did you learn or figure out while working on {topic} using {tool}?"
            )
        elif tool:
            candidates.append(f"What did you learn or find tricky while using {tool}?")
        elif topic:
            candidates.append(
                f"What did you learn or find tricky while working on {topic}?"
            )
        else:
            candidates.append("What was one thing you learned today?")

    return {
        "tools_detected": tools_found,
        "topics_detected": topics,
        "acknowledged": f"You mentioned {tool}." if tool else None,
        "suggestions": candidates[:max_suggestions],
    }

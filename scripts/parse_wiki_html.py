from pathlib import Path
from html.parser import HTMLParser
import re

ROOT = Path(r"C:\Users\shoma\Gemini\shogilike")
HTML_DIR = ROOT / "shogihtml"
OUT_DIR = ROOT / "docs" / "wiki" / "extracted"
FAN_DIR = OUT_DIR / "fanmade"
OUT_DIR.mkdir(parents=True, exist_ok=True)
FAN_DIR.mkdir(parents=True, exist_ok=True)

TARGETS = [
    (OUT_DIR / "abilities.md", "将棋ライクの能力一覧"),
    (OUT_DIR / "all_pieces.md", "全駒データ"),
    (OUT_DIR / "stages.md", "ステージ攻略"),
    (OUT_DIR / "secret_pieces.md", "シークレットレアの駒一覧"),
    (OUT_DIR / "top_secret.md", "トップシークレット"),
    (OUT_DIR / "hard_mode.md", "ハードモード攻略"),
    (OUT_DIR / "hidden_boss.md", "裏ボス攻略"),
    (OUT_DIR / "piece_relations.md", "駒相関図"),
    (FAN_DIR / "fan_pieces_encyclopedia.md", "妄想駒大全"),
    (FAN_DIR / "fan_stages_series.md", "妄想ステージ一覧（シリーズ）"),
    (FAN_DIR / "fan_stages_chat2.md", "妄想ステージチャット2"),
]

SKIP_TAGS = {"script", "style", "noscript", "svg", "iframe"}

class WikiExtractor(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.in_wikibody = False
        self.wikibody_depth = 0
        self.skip_depth = 0
        self.in_row = False
        self.in_cell = False
        self.current_row = []
        self.current_cell = []
        self.buffer = []
        self.lines = []

    def _flush_buffer(self, prefix="", suffix=""):
        text = re.sub(r"\s+", " ", "".join(self.buffer)).strip()
        self.buffer = []
        if text:
            self.lines.append(f"{prefix}{text}{suffix}")

    def handle_starttag(self, tag, attrs):
        attrs_dict = dict(attrs)
        if not self.in_wikibody:
            if attrs_dict.get("id") == "wikibody":
                self.in_wikibody = True
                self.wikibody_depth = 1
            return

        if tag in SKIP_TAGS:
            self.skip_depth += 1
            return
        if self.skip_depth > 0:
            return

        self.wikibody_depth += 1

        if tag == "tr":
            self._flush_buffer()
            self.in_row = True
            self.current_row = []
        elif tag in ("td", "th") and self.in_row:
            self.in_cell = True
            self.current_cell = []
        elif tag == "br":
            if self.in_cell:
                self.current_cell.append(" ")
            else:
                self.buffer.append(" ")
        elif tag in ("h1", "h2", "h3", "h4", "p", "li"):
            if not self.in_cell:
                self._flush_buffer()

    def handle_endtag(self, tag):
        if not self.in_wikibody:
            return

        if self.skip_depth > 0:
            if tag in SKIP_TAGS:
                self.skip_depth -= 1
            return

        if tag in ("td", "th") and self.in_cell:
            cell_text = re.sub(r"\s+", " ", "".join(self.current_cell)).strip()
            if cell_text:
                self.current_row.append(cell_text)
            self.in_cell = False
            self.current_cell = []
        elif tag == "tr" and self.in_row:
            if self.current_row:
                self.lines.append("| " + " | ".join(self.current_row) + " |")
            self.in_row = False
            self.current_row = []
        elif tag in ("h1", "h2", "h3", "h4", "p", "li"):
            if not self.in_cell:
                if tag in ("h1", "h2"):
                    self._flush_buffer("\n## ", "\n")
                elif tag in ("h3", "h4"):
                    self._flush_buffer("\n### ", "\n")
                elif tag == "li":
                    self._flush_buffer("- ", "")
                else:
                    self._flush_buffer()

        self.wikibody_depth -= 1
        if self.wikibody_depth <= 0:
            self._flush_buffer()
            self.in_wikibody = False

    def handle_data(self, data):
        if not self.in_wikibody or self.skip_depth > 0:
            return
        if self.in_cell:
            self.current_cell.append(data)
        else:
            self.buffer.append(data)

    def get_text(self) -> str:
        self._flush_buffer()
        out = "\n".join(self.lines)
        out = re.sub(r"\n{3,}", "\n\n", out).strip()
        return out + "\n"

def main():
    for out_path, prefix in TARGETS:
        if out_path.exists() and out_path.parent == OUT_DIR:
            print(f"[SKIP] {out_path.name} (already extracted)")
            continue
        matches = [p for p in HTML_DIR.glob("*.html") if p.name.startswith(prefix)]
        if not matches:
            print(f"[MISS] {prefix}")
            continue
        src = matches[0]
        html = src.read_text(encoding="utf-8", errors="replace")
        parser = WikiExtractor()
        parser.feed(html)
        text = parser.get_text()
        out_path.write_text(text, encoding="utf-8")
        print(f"[OK] {out_path.relative_to(ROOT)}: {len(text):,} chars, {text.count(chr(10))+1:,} lines")

if __name__ == "__main__":
    main()

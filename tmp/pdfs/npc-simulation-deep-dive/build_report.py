from pathlib import Path
import re, sys
from xml.sax.saxutils import escape
from reportlab.lib import colors
from reportlab.lib.enums import TA_LEFT
from reportlab.lib.pagesizes import letter
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.lib.units import inch
from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer, PageBreak, LongTable, Table, TableStyle

root = Path(r"C:\Users\USUARIO\Documents\2d-platformer-rpg-game-logic-first")
source = root / "tmp" / "pdfs" / "npc-simulation-deep-dive" / "report.md"
target = root / "output" / "pdf" / "npc_simulation_deep_dive_report.pdf"
text = source.read_text(encoding="utf-8")
if not text.isascii():
    raise ValueError("Source contains non-ASCII characters; normalize punctuation before PDF export.")

navy = colors.HexColor("#142B3A")
teal = colors.HexColor("#167C80")
ink = colors.HexColor("#243441")
muted = colors.HexColor("#5B6B76")
pale = colors.HexColor("#EAF4F3")
line = colors.HexColor("#CFD9DF")
styles = getSampleStyleSheet()
styles.add(ParagraphStyle(name="CoverTitle", parent=styles["Title"], fontName="Helvetica-Bold", fontSize=27, leading=31, textColor=navy, alignment=TA_LEFT, spaceAfter=8))
styles.add(ParagraphStyle(name="CoverSub", parent=styles["Normal"], fontName="Helvetica", fontSize=15, leading=19, textColor=teal, spaceAfter=18))
styles.add(ParagraphStyle(name="Meta", parent=styles["Normal"], fontSize=8.5, leading=12, textColor=muted, spaceAfter=4))
styles.add(ParagraphStyle(name="H1x", parent=styles["Heading1"], fontName="Helvetica-Bold", fontSize=16, leading=20, textColor=navy, spaceBefore=8, spaceAfter=8, keepWithNext=True))
styles.add(ParagraphStyle(name="H2x", parent=styles["Heading2"], fontName="Helvetica-Bold", fontSize=11.5, leading=14, textColor=teal, spaceBefore=8, spaceAfter=5, keepWithNext=True))
styles.add(ParagraphStyle(name="Bodyx", parent=styles["BodyText"], fontName="Helvetica", fontSize=9.1, leading=12.2, textColor=ink, spaceAfter=6, splitLongWords=1))
styles.add(ParagraphStyle(name="Bulletx", parent=styles["BodyText"], fontName="Helvetica", fontSize=8.8, leading=11.5, textColor=ink, leftIndent=15, firstLineIndent=-10, spaceAfter=3, splitLongWords=1))
styles.add(ParagraphStyle(name="TableHeadx", parent=styles["BodyText"], fontName="Helvetica-Bold", fontSize=7.2, leading=9, textColor=colors.white, spaceAfter=0, splitLongWords=1))
styles.add(ParagraphStyle(name="TableCellx", parent=styles["BodyText"], fontName="Helvetica", fontSize=6.8, leading=8.6, textColor=ink, spaceAfter=0, splitLongWords=1))
styles.add(ParagraphStyle(name="Calloutx", parent=styles["BodyText"], fontName="Helvetica", fontSize=8.8, leading=12, textColor=ink, spaceAfter=0, splitLongWords=1))

def markup(value):
    value = escape(value.strip())
    tick = chr(96)
    value = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", value)
    value = re.sub(tick + r"([^" + tick + r"]+)" + tick, r'<font name="Courier" color="#28556A">\1</font>', value)
    return value

def cells(line_text):
    return [part.strip() for part in line_text.strip().strip("|").split("|")]

def is_separator(row):
    return bool(row) and all(re.fullmatch(r":?-{3,}:?", c.replace(" ", "")) for c in row)

def page_chrome(canvas, doc, first=False):
    canvas.saveState()
    w, h = letter
    if first:
        canvas.setFillColor(navy)
        canvas.rect(0, h-104, w, 104, stroke=0, fill=1)
        canvas.setFillColor(colors.HexColor("#9CE0D7"))
        canvas.setFont("Helvetica-Bold", 8)
        canvas.drawString(doc.leftMargin, h-34, "NPC BEHAVIOUR DEEP DIVE")
        canvas.setStrokeColor(teal)
        canvas.setLineWidth(3)
        canvas.line(doc.leftMargin, h-48, doc.leftMargin+56, h-48)
    else:
        canvas.setStrokeColor(line)
        canvas.setLineWidth(0.55)
        canvas.line(doc.leftMargin, h-31, w-doc.rightMargin, h-31)
        canvas.setFillColor(muted)
        canvas.setFont("Helvetica", 7.5)
        canvas.drawString(doc.leftMargin, h-23, "NPC World Simulation | Function-level guide")
    canvas.setStrokeColor(line)
    canvas.setLineWidth(0.55)
    canvas.line(doc.leftMargin, 34, w-doc.rightMargin, 34)
    canvas.setFillColor(muted)
    canvas.setFont("Helvetica", 7.5)
    canvas.drawString(doc.leftMargin, 22, "Source review | 21 October 2026")
    canvas.drawRightString(w-doc.rightMargin, 22, f"{doc.page}")
    canvas.restoreState()

doc = SimpleDocTemplate(str(target), pagesize=letter, rightMargin=0.58*inch, leftMargin=0.58*inch, topMargin=1.48*inch, bottomMargin=0.62*inch, title="NPC World Simulation - Deep Dive", author="Codex")
story = []
lines = text.splitlines()
i = 0
first_h1 = True
while i < len(lines):
    raw = lines[i].rstrip()
    s = raw.strip()
    if not s:
        i += 1
        continue
    if s == "---PAGE---":
        story.append(PageBreak())
        i += 1
        continue
    if s.startswith("|"):
        rows = []
        while i < len(lines) and lines[i].strip().startswith("|"):
            row = cells(lines[i])
            if not is_separator(row):
                rows.append(row)
            i += 1
        if not rows:
            continue
        cols = max(len(row) for row in rows)
        rows = [row + [""] * (cols-len(row)) for row in rows]
        weights = []
        for c in range(cols):
            samples = [len(row[c]) for row in rows[:8]]
            weights.append(max(10, min(38, sum(samples)/max(1,len(samples)))))
        avail = letter[0] - doc.leftMargin - doc.rightMargin
        widths = [avail*w/sum(weights) for w in weights]
        table_data = []
        for ri, row in enumerate(rows):
            st = styles["TableHeadx"] if ri == 0 else styles["TableCellx"]
            table_data.append([Paragraph(markup(cell), st) for cell in row])
        tab = LongTable(table_data, colWidths=widths, repeatRows=1, hAlign="LEFT", splitByRow=1)
        cmds = [
            ("BACKGROUND", (0,0), (-1,0), navy),
            ("GRID", (0,0), (-1,-1), 0.35, line),
            ("VALIGN", (0,0), (-1,-1), "TOP"),
            ("LEFTPADDING", (0,0), (-1,-1), 5),
            ("RIGHTPADDING", (0,0), (-1,-1), 5),
            ("TOPPADDING", (0,0), (-1,-1), 4),
            ("BOTTOMPADDING", (0,0), (-1,-1), 4),
        ]
        for ri in range(1, len(rows)):
            if ri % 2 == 0:
                cmds.append(("BACKGROUND", (0,ri), (-1,ri), colors.HexColor("#F4F7F8")))
        tab.setStyle(TableStyle(cmds))
        story.extend([Spacer(1,3), tab, Spacer(1,7)])
        continue
    if s.startswith("# "):
        title = s[2:].strip()
        if first_h1:
            story.append(Paragraph(markup(title), styles["CoverTitle"]))
            first_h1 = False
        else:
            story.append(Paragraph(markup(title), styles["H1x"]))
        i += 1
        continue
    if s.startswith("## "):
        title = s[3:].strip()
        if title == "A deep dive into offscreen behavior":
            story.append(Paragraph(markup(title), styles["CoverSub"]))
        else:
            story.append(Paragraph(markup(title), styles["H2x"]))
        i += 1
        continue
    if s.startswith("> "):
        callout = s[2:].strip()
        box = Table([[Paragraph(markup(callout), styles["Calloutx"])]], colWidths=[letter[0]-doc.leftMargin-doc.rightMargin])
        box.setStyle(TableStyle([
            ("BACKGROUND",(0,0),(-1,-1),pale),
            ("LINEBEFORE",(0,0),(0,-1),3,teal),
            ("LEFTPADDING",(0,0),(-1,-1),9),("RIGHTPADDING",(0,0),(-1,-1),8),
            ("TOPPADDING",(0,0),(-1,-1),7),("BOTTOMPADDING",(0,0),(-1,-1),7),
        ]))
        story.extend([Spacer(1,3), box, Spacer(1,8)])
        i += 1
        continue
    if s.startswith("- ") or s.startswith("* "):
        story.append(Paragraph(markup(s[2:]), styles["Bulletx"], bulletText="•"))
        i += 1
        continue
    if re.match(r"^\d+\.\s", s):
        story.append(Paragraph(markup(s), styles["Bulletx"]))
        i += 1
        continue
    parts = [s]
    i += 1
    while i < len(lines):
        nxt = lines[i].strip()
        if not nxt or nxt == "---PAGE---" or nxt.startswith(("# ", "## ", "|", "> ", "- ", "* ")) or re.match(r"^\d+\.\s", nxt):
            break
        parts.append(nxt)
        i += 1
    story.append(Paragraph(markup(" ".join(parts)), styles["Meta"] if (first_h1 and len(story)<5) else styles["Bodyx"]))

target.parent.mkdir(parents=True, exist_ok=True)
doc.build(story, onFirstPage=lambda c,d: page_chrome(c,d,True), onLaterPages=lambda c,d: page_chrome(c,d,False))
print(f"Created {target} ({target.stat().st_size} bytes)")

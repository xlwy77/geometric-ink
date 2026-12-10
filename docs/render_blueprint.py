"""Rebuild the offline reading edition from the adjacent Chinese design blueprint."""

import base64
import hashlib
import mimetypes
import xml.etree.ElementTree as ET
from copy import deepcopy
from html import escape
from pathlib import Path
from urllib.parse import unquote, urlsplit

import markdown
from markdown.extensions.toc import slugify_unicode


SOURCE = Path(__file__).with_name("几何墨迹-总设计蓝图.md")


def element_text(element):
    return "".join(element.itertext()).strip()


def html(element):
    return ET.tostring(element, encoding="unicode", method="html")


def roadmap(table):
    """Reflow the source table without duplicating its phase names or milestones."""
    headings = [element_text(cell) for cell in table.findall("./thead/tr/th")]
    output = ET.Element("ol", {"class": "roadmap", "aria-label": "开发顺序"})
    reached_next = False
    for row in table.findall("./tbody/tr"):
        cells = row.findall("td")
        if len(cells) != len(headings) or len(cells) < 2:
            return table
        step = ET.SubElement(output, "li")
        if "已完成" in element_text(cells[0]):
            step.set("class", "done")
        elif not reached_next:
            step.set("class", "next")
            reached_next = True
        for i, cell in enumerate(cells):
            field = ET.SubElement(step, "div", {"class": "phase" if i == 0 else "field"})
            if i:
                ET.SubElement(field, "small").text = headings[i]
            value = ET.SubElement(field, "div")
            value.text = cell.text
            value.extend(deepcopy(child) for child in cell)
    return output


def render(source):
    renderer = markdown.Markdown(
        extensions=["tables", "toc", "fenced_code", "sane_lists"],
        extension_configs={"toc": {"slugify": slugify_unicode}},
        output_format="xhtml", tab_length=2,
    )
    document = ET.fromstring("<document>" + renderer.convert(source) + "</document>")
    # A shared HTML file should carry all of its illustrations. Project links
    # remain relative so they also work beside the source in a checkout.
    for image in document.iter("img"):
        reference = urlsplit(image.attrib["src"])
        if reference.scheme or reference.netloc:
            raise ValueError(f"离线版需要本地图像：{image.attrib['src']}")
        path = (SOURCE.parent / unquote(reference.path)).resolve()
        if not path.is_relative_to(SOURCE.parent.parent.resolve()):
            raise ValueError(f"图像超出项目目录：{path}")
        mime, _ = mimetypes.guess_type(path)
        if not mime or not mime.startswith("image/"):
            raise ValueError(f"无法识别图像类型：{path}")
        data = base64.b64encode(path.read_bytes()).decode("ascii")
        image.set("src", f"data:{mime};base64,{data}")
    for link in document.iter("a"):
        reference = urlsplit(link.get("href", ""))
        if reference.path and not reference.scheme and not reference.netloc:
            link.set("title", "仓库文件 · " + unquote(reference.path))
    title = element_text(document.find("h1"))
    intro = ET.Element("div", {"class": "intro"})
    sections = []
    current = intro
    heading = ""
    for element in document:
        if element.tag == "h1":
            continue
        if element.tag == "h2":
            heading = element_text(element)
            current = ET.Element("section", {"class": "chapter", "aria-labelledby": element.get("id")})
            sections.append((element, current))
        if element.tag == "table" and heading == "开发顺序":
            element = roadmap(element)
        if element.tag == "table":
            wrapper = ET.SubElement(current, "div", {"class": "table-scroll"})
            wrapper.append(element)
        else:
            current.append(element)

    nav = []
    shortcuts = []
    for index, (header, section) in enumerate(sections, start=1):
        nav.append(
            '<a href="#{}"><span>{:02}</span>{}</a>'.format(
                escape(header.get("id"), quote=True), index, escape(element_text(header))
            )
        )
        if element_text(header) == "开发顺序" or element_text(header).startswith("M3 首项"):
            shortcuts.append('<a href="#{}">{}</a>'.format(
                escape(header.get("id"), quote=True), escape(element_text(header).split("｜")[-1])))
    body = html(intro) + "".join(html(section) for _, section in sections)
    return (PAGE.replace("{{TITLE}}", escape(title))
            .replace("{{DIGEST}}", hashlib.sha256(source.encode()).hexdigest())
            .replace("{{NAV}}", "".join(nav))
            .replace("{{SHORTCUTS}}", "".join(shortcuts))
            .replace("{{CONTENT}}", body))


PAGE = """<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="blueprint-sha256" content="{{DIGEST}}">
<title>{{TITLE}}</title>
<style>
:root{color-scheme:light;--ink:#212c2a;--sub:#4c5c58;--teal:#16554e;--link:#115a55;--line:#c8cec5;--paper:#fcfbf3;--orange:#c95637;--rule-bg:#f0f3e8}
*{box-sizing:border-box}
html{scroll-padding-top:18px}
body{margin:0;color:var(--ink);background:var(--paper);font:16px/1.82 "Microsoft YaHei","PingFang SC",system-ui,sans-serif;overflow-wrap:anywhere}
a{color:var(--link);text-underline-offset:.2em}
a:hover{text-decoration-thickness:2px}
button,input,summary{font:inherit}
button,summary{cursor:pointer}
:focus-visible{outline:3px solid #b64326;outline-offset:3px}
.wrap{width:min(1360px,100%);margin:auto;padding-inline:clamp(16px,4vw,70px)}
.hero{background:#123d38;color:#fffbef;overflow:hidden;border-bottom:5px solid #d6bc74}
.hero-inner{display:flex;align-items:center;justify-content:space-between;gap:32px;min-height:180px;padding-block:28px}
.hero h1{font:600 clamp(28px,3.8vw,54px)/1.22 "Songti SC","STSong","SimSun",serif;margin:0;letter-spacing:-.03em}
.hero .tools{display:flex;align-items:center;flex-wrap:wrap;gap:8px 16px;margin-top:16px;font-size:14px}
.hero a{color:inherit;text-decoration:none;border-bottom:1px solid #72938a}
.hero button{border:0;border-bottom:1px solid #72938a;background:none;color:inherit;padding:0}
.hero svg{flex:0 0 min(28%,300px);width:min(28%,300px);height:auto;color:#f5eeca}
.layout{display:grid;grid-template-columns:clamp(190px,23%,284px) minmax(0,1fr);gap:clamp(24px,4.5vw,76px);align-items:start}
.sidebar{position:sticky;top:0;padding:24px 2px 24px 0;max-height:100vh;overflow-y:auto;scrollbar-width:thin}
summary{font-weight:bold;font-size:16px;color:var(--teal);padding:.2em 0}
.finder{position:relative;margin:12px 0}
input[type=search]{border:1px solid #98a89e;background:white;color:var(--ink);border-radius:4px;padding:8px 10px;width:100%;font-size:14px}
#chapter-nav a,.match{display:block;color:var(--ink);font-size:14px;line-height:1.55;text-decoration:none;padding:7px 8px;border-left:2px solid transparent}
#chapter-nav a span{display:inline-block;font:12px/1.5 Consolas,monospace;color:#61756d;margin-right:8px}
#chapter-nav a[aria-current],#chapter-nav a:hover,.match:hover{color:var(--teal);background:var(--rule-bg);border-left-color:var(--teal)}
.match{border-top:1px solid var(--line);margin-top:5px}
.match small{display:block;line-height:1.6;color:var(--sub)}
mark{background:#f9dd96;color:#352d1a}
#result-status{font-size:13px;color:var(--sub)}
.main{min-width:0;padding:24px 0 70px}
.intro{margin-bottom:20px}
p{margin:.65em 0}
.main img{display:block;max-width:100%;height:auto;margin:1em auto}
h2{color:var(--teal);font:650 clamp(24px,2.1vw,32px)/1.35 "Songti SC","STSong","SimSun",serif;margin:0 0 16px}
h3{margin:1.6em 0 .55em;font-size:1.15em;color:#284a42;line-height:1.5}
h4{margin:1.5em 0 .4em}
.chapter{padding:24px 0 28px;border-top:2px solid var(--teal)}
.chapter ul,.chapter ol{padding-left:1.48em}
.chapter li+li{margin-top:.45em}
code{font: .88em/1.5 Consolas,monospace;color:#284b46;background:#eaf0e6;border-radius:3px;padding:.1em .3em}
pre{background:#e8ede7;padding:12px;overflow:auto}
pre code{padding:0}
blockquote{margin:1em 0;padding-left:1em;border-left:3px solid var(--orange)}
.table-scroll{overflow:auto}
table{width:100%;border-collapse:collapse;font-size:.95em}
td,th{text-align:left;vertical-align:top;padding:9px 10px;border-bottom:1px solid var(--line)}
th{color:var(--teal);background:var(--rule-bg);border-top:1px solid var(--line)}
.chapter .roadmap{list-style:none;padding:0 0 0 17px;margin:12px 0 0 4px;border-left:2px solid #8da49b}
.chapter .roadmap li{position:relative;display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1fr);column-gap:20px;margin:0 0 0 4px;padding:0 0 14px}
.roadmap li:before{content:"";position:absolute;left:-28px;top:6px;border:2px solid var(--teal);background:var(--paper);width:10px;height:10px;border-radius:100%}
.roadmap li.done:before{background:var(--teal)}
.roadmap li.next:before{background:var(--orange);border-color:#87412d;outline:3px solid #e6ca94}
.roadmap li.next .phase{color:#8f3925}
.phase{grid-column:1/-1;color:var(--teal);font-weight:bold;border-top:1px solid var(--line);padding:4px 0}
.field{font-size:.92em;line-height:1.65}
.field small{display:block;font-weight:600;letter-spacing:.08em;color:var(--sub)}
body.js #results[hidden],body.js #chapter-nav[hidden]{display:none}
.jump{position:absolute;top:-5em;left:8px;background:white;padding:6px 12px;z-index:2}
.jump:focus{top:8px}
:target{scroll-margin:12px}
[data-flash]{animation:flash 1.4s}
@keyframes flash{0%,55%{background:#ffedbe}100%{background:transparent}}
@media(prefers-reduced-motion:reduce){[data-flash]{animation:none;outline:1px solid var(--teal)}}
@media(max-width:800px){.hero-inner{min-height:140px}.layout{grid-template-columns:1fr;gap:0}.sidebar{position:static;max-height:none;padding:12px 0;border-bottom:1px solid var(--line)}.main{padding-top:10px}#chapter-nav{columns:2}#chapter-nav a{break-inside:avoid}.hero svg{flex-basis:20%;width:20%}}
@media(max-width:520px){.hero svg{display:none}.hero-inner{min-height:120px}.chapter .roadmap li{grid-template-columns:1fr;row-gap:4px}#chapter-nav{columns:1}body{font-size:15px}}
@media print{@page{margin:16mm}.hero{background:none;color:black;border-bottom:2px solid #444}.wrap{width:auto;padding-inline:0}.hero-inner{min-height:0;padding:0 0 12px}.hero h1{font-size:24pt}.hero svg,.sidebar,.hero .tools,.jump{display:none}.layout{display:block}.main{padding:0}.chapter{padding:16px 0;border-width:1px}body{font-size:10pt;background:white}h2,h3,.phase{break-after:avoid}.chapter .roadmap li,tr{break-inside:avoid}.table-scroll{overflow:visible}a{text-decoration:none;color:inherit}code{color:inherit}}
</style>
</head>
<body>
<a href="#opening" class="jump">跳到正文</a>
<header class="hero"><div class="wrap hero-inner"><div><h1>{{TITLE}}</h1>
<div class="tools">{{SHORTCUTS}}<button type="button" id="print" hidden>打印 / 存为 PDF</button></div></div>
<svg viewBox="0 0 300 116" aria-hidden="true" focusable="false">
<defs><pattern id="grid" width="17" height="17" patternUnits="userSpaceOnUse"><path d="M17 0H0V17" fill="none" stroke="#90b2a1" opacity=".32"/></pattern></defs>
<rect width="300" height="116" fill="url(#grid)"/><g stroke="currentColor" fill="none" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"><path d="M25 67L51 28 78 46 53 38Z"/><path d="M117 25L143 51 171 25M143 51V91"/><path d="M214 54L244 25 276 54ZM218 55V88H271V55M236 88V68H250V88"/></g><g fill="#e0b65f"><circle cx="51" cy="28" r="3.7"/><circle cx="143" cy="51" r="3.7"/><circle cx="244" cy="25" r="3.7"/></g>
</svg></div></header>
<div class="wrap layout">
<aside class="sidebar"><details id="menu" open><summary>章节导航</summary>
<div class="finder" hidden><label><input id="query" type="search" aria-label="搜索蓝图全文" placeholder="搜索标题或正文"></label></div>
<div id="result-status" role="status"></div><nav id="results" aria-label="搜索结果" hidden></nav>
<nav id="chapter-nav" aria-label="目录">{{NAV}}</nav></details></aside>
<main class="main" id="opening">{{CONTENT}}</main>
</div>
<script>
(() => {
  const $ = id => document.getElementById(id);
  const menu = $('menu'), query = $('query'), nav = $('chapter-nav'), results = $('results');
  document.body.classList.add('js');
  document.querySelector('.finder').hidden = false;
  $('print').hidden = false;
  $('print').onclick = () => window.print();
  const mobile = window.matchMedia('(max-width: 800px)');
  menu.open = !mobile.matches;
  const chapters = [...document.querySelectorAll('main .chapter')];
  const index = [...document.querySelectorAll('main .intro, main .chapter')].map(section => {
    const header = section.querySelector('h2');
    const blocks = [...section.querySelectorAll('h2,h3,h4,p,li,tr,pre')];
    return {title:header ? header.textContent : '开篇', blocks};
  });
  let number = 0;
  index.forEach(({blocks}) => blocks.forEach(el => {if (!el.id) el.id = 'text-' + ++number;}));

  function search() {
    const term = query.value.trim().toLowerCase();
    results.replaceChildren();
    nav.hidden = !!term;
    results.hidden = !term;
    $('result-status').textContent = '';
    if (!term) return;
    let count = 0;
    for (const {title, blocks} of index) {
      const target = blocks.find(el => el.textContent.toLowerCase().includes(term));
      if (!target) continue;
      count++;
      const text = target.textContent.trim(), position = text.toLowerCase().indexOf(term);
      const result = document.createElement('a'), excerpt = document.createElement('small');
      const mark = document.createElement('mark');
      result.className = 'match';
      result.href = '#' + encodeURIComponent(target.id);
      mark.textContent = text.slice(position, position + term.length);
      excerpt.append((position > 15 ? '…' : '') + text.slice(Math.max(0, position-15), position),
          mark, text.slice(position + term.length, position + term.length + 36));
      result.append(title, excerpt);
      results.append(result);
    }
    $('result-status').textContent = count ? count + ' 个章节含有匹配文字' : '未找到匹配文字';
  }
  query.addEventListener('input', search);
  menu.addEventListener('click', event => {
    const link = event.target.closest('a[href^="#"]');
    if (!link) return;
    if (mobile.matches) menu.open = false;
    const el = $(decodeURIComponent(link.hash.slice(1)));
    if (el) {el.setAttribute('data-flash','');setTimeout(() => el.removeAttribute('data-flash'), 1500);}
  });
  const links = [...nav.querySelectorAll('a')];
  function activeChapter() {
    let active = -1;
    for (let i=0;i<chapters.length;i++) {
      if (chapters[i].getBoundingClientRect().top <= 90) active = i;
    }
    links.forEach((link,i) => {
      if (i===active) link.setAttribute('aria-current','location');
      else link.removeAttribute('aria-current');
    });
  }
  let scheduled = false;
  window.addEventListener('scroll', () => {
    if (!scheduled) requestAnimationFrame(() => {activeChapter(); scheduled=false;});
    scheduled = true;
  }, {passive:true});
  activeChapter();
})();
</script>
</body>
</html>
"""

if __name__ == "__main__":
    source = SOURCE.read_text(encoding="utf-8")
    destination = SOURCE.with_suffix(".html")
    destination.write_bytes(render(source).encode("utf-8"))
    print(destination.name)

// Turns a document into the blocks the pane draws, each with the source lines it covers.
const hljs = require('./highlight-11.11.1.min.js');
const md = require('./markdown-it-14.1.0.min.js')({html: false, linkify: true});
const out = [];

const ENTITIES = {'&lt;': '<', '&gt;': '>', '&quot;': '"', '&#x27;': "'", '&amp;': '&'};
const HL = [
  [/comment|quote/, 'com'], [/string|regexp|addition/, 'str'], [/number|literal|symbol/, 'num'],
  [/keyword|built_in|type|selector-tag|\btag\b|name/, 'kw'], [/title|attr|section|property/, 'fn'], [/deletion/, 'del'],
];

const codeLines = (content, lang) => {
  if (!hljs.getLanguage(lang)) return content.split('\n').map((l) => [[l, '']]);
  const html = hljs.highlight(content, {language: lang, ignoreIllegals: true}).value;
  const lines = [[]];
  const open = [''];
  for (const m of html.matchAll(/<span class="([^"]*)">|<\/span>|\n|[^<\n]+/g)) {
    if (m[0] === '\n') lines.push([]);
    else if (m[0] === '</span>') open.pop();
    else if (m[1] !== undefined) open.push((HL.find(([re]) => re.test(m[1])) || [0, open[open.length - 1]])[1]);
    else lines[lines.length - 1].push([m[0].replace(/&[#\w]+;/g, (e) => ENTITIES[e]), open[open.length - 1]]);
  }
  return lines;
};

const boxes = [];
// a list marker belongs to the first line of its item; every later line is indented under it
const prefix = () => {
  const cont = boxes.map((b) => b.cont).join('');
  const pre = boxes.map((b) => { const p = b.used ? b.cont : b.first; b.used = true; return p; }).join('');
  return {pre, cont};
};

const pushCode = (content, first, lang) => {
  codeLines(content.replace(/\n$/, ''), lang).forEach((spans, i) => {
    out.push({kind: 'code', ls: first + i, le: first + i, spans, ...prefix(), gap: i === 0});
  });
};

const titled = (t) => (t.attrGet('title') ? ' "' + t.attrGet('title') + '"' : '');

const inline = (token) => {
  const spans = [];
  const on = {strong: 0, em: 0, s: 0, link: 0};
  let href = '';
  let title = '';
  for (const t of token.children) {
    const style = on.link ? 'link' : on.strong && on.em ? 'bi' : on.strong ? 'b' : on.em ? 'i' : on.s ? 's' : '';
    const [, tag, end] = /^(strong|em|s|link)_(open|close)$/.exec(t.type) || [];
    if (t.type === 'text') spans.push([t.content, style]);
    else if (t.type === 'code_inline') spans.push([t.content, 'code']);
    else if (t.type === 'softbreak') spans.push([' ', style]);
    else if (t.type === 'hardbreak') spans.push(['\n', '']);
    else if (t.type === 'image') spans.push(['[image: ' + t.content + ']', 'link'], [' (' + t.attrGet('src') + titled(t) + ')', 'dim']);
    else on[tag] += end === 'open' ? 1 : -1;
    if (t.type === 'link_open') [href, title] = [t.attrGet('href'), titled(t)];
    if (t.type === 'link_close' && t.info !== 'auto' && (title || spans.at(-1)?.[0] !== href)) spans.push([' (' + href + title + ')', 'dim']);
  }
  return spans;
};

const markdown = (source) => {
  const srcLines = source.split('\n');
  let body = source;
  const fm = /^---\n[\s\S]*?\n---(\n|$)/.exec(source);
  if (fm) {
    pushCode(fm[0], 1, 'yaml');
    body = '\n'.repeat(fm[0].split('\n').length - 1) + source.slice(fm[0].length);
  }
  const range = (t) => {
    let le = t.map[1];
    while (le > t.map[0] + 1 && srcLines[le - 1].trim() === '') le--;
    return {ls: t.map[0] + 1, le};
  };
  const lists = [];
  const syntax = new Set(); // lines that hold only markup: fences and the line under a table's header
  let row = null;
  const tokens = md.parse(body, {});
  tokens.forEach((t, i) => {
    const next = tokens[i + 1];
    if (t.type === 'bullet_list_open') lists.push({n: null, fresh: true});
    else if (t.type === 'ordered_list_open') lists.push({n: Number(t.attrGet('start') || 1), fresh: true});
    else if (t.type === 'bullet_list_close' || t.type === 'ordered_list_close') lists.pop();
    else if (t.type === 'list_item_open') {
      const l = lists[lists.length - 1];
      const first = l.n === null ? '• ' : l.n++ + '. ';
      boxes.push({first, cont: ' '.repeat(first.length), used: false});
    } else if (t.type === 'blockquote_open') boxes.push({first: '▎ ', cont: '▎ ', used: true});
    else if (t.type === 'list_item_close' || t.type === 'blockquote_close') boxes.pop();
    else if (t.type === 'heading_open') out.push({kind: t.tag, ...range(t), spans: inline(next), ...prefix(), gap: true});
    else if (t.type === 'paragraph_open') {
      const l = lists[lists.length - 1];
      const b = {kind: 'p', ...range(t), spans: inline(next), ...prefix(), gap: !t.hidden || (lists.length === 1 && l.fresh)};
      if (l) l.fresh = false;
      const task = b.spans.length && /^\[([ xX])\] /.exec(b.spans[0][0]);
      if (task && l) {
        b.spans[0][0] = b.spans[0][0].slice(4);
        const box = task[1] === ' ' ? '☐ ' : '☑ ';
        if (b.pre.endsWith('• ')) b.pre = b.pre.slice(0, -2) + box; else b.spans.unshift([box, '']);
      }
      out.push(b);
    } else if (t.type === 'fence') {
      const [lang, ...rest] = t.info.trim().split(/\s+/);
      if (!rest.length) syntax.add(t.map[0] + 1);
      syntax.add(t.map[1]);
      pushCode(t.content, t.map[0] + 2, lang);
    }
    else if (t.type === 'code_block') pushCode(t.content, t.map[0] + 1, '');
    else if (t.type === 'hr') out.push({kind: 'hr', ...range(t), gap: true, ...prefix()});
    else if (t.type === 'tr_open') {
      const head = tokens[i - 1].type === 'thead_open';
      row = {kind: head ? 'th' : 'tr', ...range(t), cells: [], ...prefix(), gap: head};
      out.push(row);
      if (head) syntax.add(row.le + 1);
    } else if (t.type === 'th_open' || t.type === 'td_open') row.cells.push(inline(next));
  });
  // whatever markdown leaves out of the page is shown as it is written, so nothing in the file goes unseen
  for (const r of out) {
    const raw = srcLines[r.ls - 1];
    if (r.kind === 'tr' && raw.trim().replace(/^\||(?<!\\)\|$/g, '').split(/(?<!\\)\|/).length > r.cells.length) Object.assign(r, {kind: 'p', cells: undefined, spans: [[raw.trim(), '']]});
  }
  const shown = new Set(out.flatMap((b) => Array.from({length: b.le - b.ls + 1}, (_, i) => b.ls + i)));
  srcLines.forEach((line, i) => {
    if (!shown.has(i + 1) && !syntax.has(i + 1) && !/^[\s>]*$/.test(line)) out.push({kind: 'code', ls: i + 1, le: i + 1, spans: [[line, '']], pre: '', cont: '', gap: !/\S/.test(srcLines[i - 1] || '')});
  });
  out.sort((a, b) => a.ls - b.ls);
};

module.exports = (source, kind) => {
  if (kind === 'markdown') markdown(source);
  else pushCode(source, 1, '');
  return out;
};

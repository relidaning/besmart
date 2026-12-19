// Only this renderer produces rich text. Source HTML, code and note text are
// escaped. Links contain indices, never user-supplied URLs or resource paths.
import { unified } from 'unified'
import remarkParse from 'remark-parse'
import remarkGfm from 'remark-gfm'
import Prism from 'prismjs'
import 'prismjs/components/prism-python.js'
import 'prismjs/components/prism-bash.js'
import 'prismjs/components/prism-json.js'
import 'prismjs/components/prism-sql.js'
import 'prismjs/components/prism-typescript.js'
import 'prismjs/components/prism-c.js'
import 'prismjs/components/prism-cpp.js'
import { readFileSync } from 'node:fs'

const parser = unified().use(remarkParse).use(remarkGfm)
const escape = s => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;')
const palette = new Map([
  ['keyword', '#c58cfa'], ['string', '#70cca6'], ['comment', '#8694aa'],
  ['function', '#74adfa'], ['number', '#f0a878'], ['boolean', '#f0a878'],
  ['class-name', '#fabf40'], ['property', '#74adfa'], ['operator', '#ec8a8a']
])

function highlight(code, language) {
  function spans(token) {
    if (typeof token === 'string') return escape(token)
    if (Array.isArray(token)) return token.map(spans).join('')
    const color = palette.get(token.type)
    const inner = spans(token.content)
    return color ? '<font color="' + color + '">' + inner + '</font>' : inner
  }
  const grammar = Object.hasOwn(Prism.languages, language) && Prism.languages[language]
  if (!grammar || typeof grammar !== 'object' || code.length > 32000) return escape(code)
  return spans(Prism.tokenize(code, grammar))
}

function render(source) {
  const markdown = source.replace(/^\uFEFF/, '').replace(/^---[ \t]*\r?\n(?:[\s\S]*?\n)?---[ \t]*(?:\r?\n|$)/, '')
  const tree = parser.parse(markdown)
  const definitions = new Map()
  for (const node of tree.children)
    if (node.type === 'definition') definitions.set(node.identifier, node.url)
  const links = []
  const blocks = []
  const children = node => node.children.map(html).join('')
  function html(node) {
    switch (node.type) {
      case 'text': return escape(node.value)
        .replace(/==([^=\n]+)==/g, '<span style="background-color:#685225;color:#fff1bd">$1</span>')
        .replace(/\[\[(?:[^\[\]|]+\|)?([^\[\]]+)\]\]/g, '<font color="#c58cfa">$1</font>')
      case 'html': return /^<br\s*\/?>$/i.test(node.value) ? '<br>' : escape(node.value)
      case 'break': return '<br>'
      case 'strong': return '<b>' + children(node) + '</b>'
      case 'emphasis': return '<i>' + children(node) + '</i>'
      case 'delete': return '<s>' + children(node) + '</s>'
      case 'inlineCode': return '<code style="color:#c58cfa">' + escape(node.value) + '</code>'
      case 'code': return '<pre>' + highlight(node.value, node.lang?.toLowerCase()) + '</pre>'
      case 'heading': return '<b>' + children(node) + '</b>'
      case 'paragraph': return '<p style="margin:0">' + children(node) + '</p>'
      case 'blockquote': return children(node)
      case 'list': {
        const tag = node.ordered ? 'ol' : 'ul'
        const start = Number.isSafeInteger(node.start) ? ' start="' + node.start + '"' : ''
        return '<' + tag + start + '>' + children(node) + '</' + tag + '>'
      }
      case 'listItem': {
        const check = node.checked == null ? '' : node.checked ? '☑ ' : '☐ '
        const body = node.children.map(child => child.type === 'paragraph' ? children(child) : html(child)).join('')
        return '<li>' + check + body + '</li>'
      }
      case 'link':
      case 'linkReference': {
        const url = node.url ?? definitions.get(node.identifier)
        const text = children(node)
        if (!/^https?:\/\//i.test(url ?? '') || url.length > 2048) return text
        return '<a href="link:' + (links.push(url) - 1) + '">' + text + '</a>'
      }
      case 'image':
      case 'imageReference': return escape(node.alt || '▧')
      case 'table': {
        const rows = node.children.map((row, i) => '<tr>' + row.children.map(cell =>
          '<td style="border:1px solid #58647a">' + (i ? children(cell) : '<b>' + children(cell) + '</b>') + '</td>'
        ).join('') + '</tr>')
        return '<table width="100%" cellspacing="0" cellpadding="8" border="1" style="border-collapse:collapse">' + rows.join('') + '</table>'
      }
      case 'thematicBreak': return ''
      case 'footnoteReference': return '<sup>' + escape(node.label || node.identifier) + '</sup>'
      default: return node.children ? children(node) : escape(node.value ?? '')
    }
  }
  for (const node of tree.children) {
    if (node.type === 'definition') continue
    if (node.type === 'paragraph') {
      let paragraph = []
      function flush() {
        if (paragraph.length && paragraph.some(n => n.type !== 'text' || n.value.trim()))
          blocks.push({kind: 'paragraph', html: html({...node, children: paragraph})})
        paragraph = []
      }
      for (const child of node.children) {
        const image = child.type === 'link' && child.children.length === 1 ? child.children[0] : child
        if (image.type === 'image' || image.type === 'imageReference') {
          flush()
          blocks.push({kind: 'image', src: image.url ?? definitions.get(image.identifier), alt: image.alt || '▧'})
        } else if (child.type === 'text' && child.value.includes('![[')) {
          let from = 0
          for (const match of child.value.matchAll(/!\[\[([^|\]\n]+)(?:\|(\d+))?\]\]/g)) {
            paragraph.push({type: 'text', value: child.value.slice(from, match.index)})
            flush()
            blocks.push({kind: 'image', src: match[1], alt: match[1], width: Math.min(Number(match[2]) || 1600, 1600)})
            from = match.index + match[0].length
          }
          paragraph.push({type: 'text', value: child.value.slice(from)})
        } else paragraph.push(child)
      }
      flush()
      continue
    }
    blocks.push({kind: node.type, depth: node.depth, html: html(node)})
  }
  return {blocks, links}
}

const input = readFileSync(0, 'utf8')
if (input.length > 512000) throw Error('Oversized note')
const result = JSON.stringify(render(input))
if (result.length > 4000000) throw Error('Oversized output')
process.stdout.write(result)

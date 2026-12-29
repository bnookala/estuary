import { readFileSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { Script } from 'node:vm'
import assert from 'node:assert/strict'

const [, , directory, file] = process.argv
if (!file) throw new Error('Usage: node tools/airport-operations.mjs <airport-ops directory> <output.html>')
const airports = JSON.parse(readFileSync(join(directory, 'airports.json')))
const photos = {}
let paths = 0
for (const {id, stands, ends, traffic, lanes} of airports) {
  const names = new Set(lanes.map(segment => segment[2]))
  assert(traffic.length && traffic.every(f => stands[f.stand].gate && f.points.length > 0))
  for (const stand of stands) {
    assert.equal(stand.routes.length, ends.length)
    for (const route of stand.routes) {
      assert(route.path.length > 1 && route.names.length && route.names.every(name => names.has(name)))
      paths++
    }
  }
  const views = ['', '-dusk']
  if (['satellites','delta','starfish'].includes(id)) {
    views.push('-sign-dusk','-hold','-final-dusk','-lineup-dusk','-departure','-queue','-queue-dusk')
  }
  for (const suffix of views) {
    const name = id + suffix
    const data = readFileSync(join(directory, name + '.jpg'))
    assert.equal(data.readUInt16BE(0), 0xffd8)
    photos[name] = 'data:image/jpeg;base64,' + data.toString('base64')
  }
}
const template = readFileSync(new URL('airport-operations.template.html', import.meta.url), 'utf8')
const encode = value => JSON.stringify(value).replaceAll('<', '\\u003c')
const html = template.replace('/*DATA*/[]', () => encode(airports)).replace('/*IMAGES*/{}', () => encode(photos))
new Script(html.split('<script>')[1].split('</script>')[0])
writeFileSync(file, html)
console.log(airports.length, 'fields,', paths, 'two-way routes,', Object.keys(photos).length, 'renders')

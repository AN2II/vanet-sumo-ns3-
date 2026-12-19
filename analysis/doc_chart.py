"""Génère le module claude.Visualize (une ligne) d'un graphique en lignes
multi-séries pour le doc : rows = [{x, serie, v}], x catégoriel (numérique)."""
import json


def line_chart(slug, title, rows, xlabel, ylabel, accent_serie, ymax=100, decimals=0,
               unit="", x_suffix="", shades=False):
    data = json.dumps(rows, ensure_ascii=False).replace('"', "'")
    code = (
        "export default () => <claude.Visualize data-claude-component='" + slug + "' "
        "sources={{rows:{kind:'data', data:" + data + "}}}>"
        "{({rows, datum}) => { " + f"const accentName = '{accent_serie}'; " + 
        "const xs = [...new Set(rows.map(r => r.x))].sort((a, b) => a - b); "
        "const names0 = [...new Set(rows.map(r => r.serie))]; const names = [...names0.filter(n => n !== accentName), ...names0.filter(n => n === accentName)]; "
        "const left = 64, right = 140, y0 = 64, h = 240, w = 760 - left - right; "
        "const X = x => left + xs.indexOf(x) * (w / Math.max(1, xs.length - 1)); "
        f"const ymax = {ymax}; "
        "const Y = v => y0 + h - Math.min(v, ymax) / ymax * h; "
        "const ink = 'var(--cds-text-primary)', quiet = 'var(--cds-text-secondary)', grid = 'var(--cds-chart-grid)', axis = 'var(--cds-chart-axis)', accent = 'var(--cds-chart-categorical-1)', muted = 'var(--cds-chart-muted)'; "
        + (("const col = n => accent; const op = n => 0.3 + 0.7 * names.indexOf(n) / Math.max(1, names.length - 1); ") if shades else
         ("const col = n => n === accentName ? accent : muted; "
          "const op = n => n === accentName ? 1 : (names.indexOf(n) === 0 ? 0.9 : 0.55); ")) +
        "const ticks = [0, 0.25, 0.5, 0.75, 1].map(t => t * ymax); "
        "const ends = names.map(n => { const p = rows.filter(r => r.serie === n).sort((a, b) => a.x - b.x).at(-1); return {n, y: Y(p.v)}; }).sort((a, b) => a.y - b.y); "
        "let prev = -99; const ly = new Map(); ends.forEach(e => { const y = Math.max(e.y, prev + 15); ly.set(e.n, y); prev = y; }); "
        f"const fmt = v => v.toFixed({decimals}) + '{unit}'; const showLabels = {'false' if shades else 'true'}; "
        "return <svg viewBox='0 0 760 360' role='img' aria-label='" + title.replace("'", "\\'") + "' fontSize='12'>"
        "<text data-claude-text-id='title' x='24' y='28' fontSize='15' fontWeight='600' fill={ink}>" + title + "</text>"
        "<g data-claude-anchor='y-axis'>{ticks.map(t => <g key={t}><line x1={left} x2={left + w} y1={Y(t)} y2={Y(t)} stroke={grid}/><text x={left - 8} y={Y(t) + 4} textAnchor='end' fontSize='11' fill={quiet}>{fmt(t)}</text></g>)}"
        "<text data-claude-text-id='y-label' x='24' y={y0 - 14} fontSize='11' fill={quiet}>" + ylabel + "</text></g>"
        "<g data-claude-anchor='x-axis'><line x1={left} x2={left + w} y1={y0 + h} y2={y0 + h} stroke={axis}/>"
        "{xs.map(x => <text key={x} x={X(x)} y={y0 + h + 18} textAnchor='middle' fontSize='11.5' fill={ink}>{x + '" + x_suffix + "'}</text>)}"
        "<text data-claude-text-id='x-label' x={left + w / 2} y={y0 + h + 40} textAnchor='middle' fontSize='11.5' fill={quiet}>" + xlabel + "</text></g>"
        "{names.map(n => { const pts = rows.filter(r => r.serie === n).sort((a, b) => a.x - b.x); const last = pts.at(-1); "
        "return <g key={n} data-claude-anchor={`serie-${n.toLowerCase().replace(/[^a-z0-9]+/g, '-')}`}>"
        "<path d={pts.map((r, i) => (i ? 'L' : 'M') + X(r.x) + ' ' + Y(r.v)).join(' ')} fill='none' stroke={col(n)} strokeOpacity={op(n)} strokeWidth='2'/>"
        "{pts.map(r => <circle key={r.x} cx={X(r.x)} cy={Y(r.v)} r='4' fill={col(n)} fillOpacity={op(n)} {...datum(r, 'v')}><title>{`${n} · ${r.x}" + x_suffix + " : ${fmt(r.v)}`}</title></circle>)}"
        "{n === accentName && showLabels ? pts.map(r => <text key={'l' + r.x} x={X(r.x)} y={Y(r.v) - 10} textAnchor='middle' fontSize='11' fontWeight='600' fill={ink} {...datum(r, 'v')}>{fmt(r.v)}</text>) : null}"
        "<text x={X(last.x) + 10} y={ly.get(n) + 4} fontSize='11.5' fill={n === accentName ? ink : quiet} {...datum(last)}>{n}</text>"
        "</g>; })}"
        "</svg>; }}</claude.Visualize>;"
    )
    return code


if __name__ == "__main__":
    print(line_chart("t", "Titre", [{"x": 20, "serie": "A", "v": 80}, {"x": 40, "serie": "A", "v": 70}], "N", "PDR (%)", "A"))

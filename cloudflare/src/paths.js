// Convierte trazos SVG en las líneas y curvas de Bézier que dibuja la app.
const sizes = { M: 2, L: 2, H: 1, V: 1, C: 6, S: 4, Q: 4, T: 2, A: 7, Z: 0 };
const round = n => Math.round(n * 10) / 10;

// Un arco SVG se aproxima con una curva por cada cuarto de vuelta.
function arc(x1, y1, rx, ry, turn, large, sweep, x2, y2) {
  rx = Math.abs(rx); ry = Math.abs(ry);
  if (!rx || !ry || (x1 === x2 && y1 === y2)) return [];
  const phi = turn * Math.PI / 180, cos = Math.cos(phi), sin = Math.sin(phi);
  const dx = (x1 - x2) / 2, dy = (y1 - y2) / 2;
  const u = cos * dx + sin * dy, v = cos * dy - sin * dx;
  const grow = Math.sqrt(Math.max(1, (u / rx) ** 2 + (v / ry) ** 2));
  rx *= grow; ry *= grow;
  const base = (rx * v) ** 2 + (ry * u) ** 2;
  const k = (large === sweep ? -1 : 1) * Math.sqrt(Math.max(0, (rx * ry) ** 2 - base) / base);
  const cu = k * rx * v / ry, cv = -k * ry * u / rx;
  const cx = cos * cu - sin * cv + (x1 + x2) / 2, cy = sin * cu + cos * cv + (y1 + y2) / 2;
  const start = Math.atan2((v - cv) / ry, (u - cu) / rx);
  let span = Math.atan2((-v - cv) / ry, (-u - cu) / rx) - start;
  if (sweep && span < 0) span += 2 * Math.PI;
  if (!sweep && span > 0) span -= 2 * Math.PI;
  const parts = Math.max(1, Math.ceil(Math.abs(span) / (Math.PI / 2) - 1e-6)), step = span / parts;
  const t = 4 / 3 * Math.tan(step / 4);
  const at = (a, b) => [cx + rx * a * cos - ry * b * sin, cy + rx * a * sin + ry * b * cos];
  return Array.from({ length: parts }, (_, i) => {
    const a = start + i * step, b = a + step;
    return [...at(Math.cos(a), Math.sin(a)),
      ...at(Math.cos(a) - t * Math.sin(a), Math.sin(a) + t * Math.cos(a)),
      ...at(Math.cos(b) + t * Math.sin(b), Math.sin(b) - t * Math.cos(b)), ...at(Math.cos(b), Math.sin(b))];
  });
}

/// Añade un trazo a la capa. Devuelve false si el texto no es un trazo válido.
export function addPath(layer, text) {
  if (typeof text !== "string" || !/^\s*[Mm]/.test(text) || /[^MmLlHhVvCcSsQqTtAaZz0-9eE+.,\s-]/.test(text)) return false;
  const lines = [], curves = [];
  let x = 0, y = 0, startX = 0, startY = 0, line = null, last = "", px = 0, py = 0;
  const finish = () => { if (line?.length >= 4) lines.push(line); line = null; };
  const lineTo = (u, v) => { line ??= [x, y]; line.push(u, v); x = u; y = v; };
  const curveTo = p => { finish(); curves.push([x, y, ...p]); x = p[4]; y = p[5]; };
  for (const [, letter, tail] of text.matchAll(/([MmLlHhVvCcSsQqTtAaZz])([^MmLlHhVvCcSsQqTtAaZz]*)/g)) {
    let type = letter.toUpperCase();
    const relative = letter !== type, size = sizes[type];
    // Los indicadores de un arco pueden venir pegados al número siguiente.
    const source = type === "A" ? tail.replace(/((?:[-+.\deE]+[\s,]+){3})([01])[\s,]*([01])[\s,]*/g, "$1$2 $3 ") : tail;
    const n = (source.match(/[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?/g) ?? []).map(Number);
    if (type === "Z") { if (x !== startX || y !== startY) lineTo(startX, startY); finish(); last = "Z"; continue; }
    if (!n.length || n.length % size) return false;
    for (let i = 0; i < n.length; i += size) {
      const p = n.slice(i, i + size);
      if (relative) {
        if (type === "H") p[0] += x;
        else if (type === "V") p[0] += y;
        else if (type === "A") { p[5] += x; p[6] += y; }
        else for (let j = 0; j < size; j++) p[j] += j % 2 ? y : x;
      }
      if (type === "M") { finish(); [x, y] = p; startX = x; startY = y; last = "M"; type = "L"; continue; }
      if (type === "L") lineTo(...p);
      else if (type === "H") lineTo(p[0], y);
      else if (type === "V") lineTo(x, p[0]);
      else if (type === "A") {
        const pieces = arc(x, y, ...p);
        if (!pieces.length) lineTo(p[5], p[6]);
        for (const piece of pieces) curveTo(piece.slice(2));
        x = p[5]; y = p[6];
      } else if (type === "C" || type === "S") {
        const first = type === "C" ? p.slice(0, 2) : /[CS]/.test(last) ? [2 * x - px, 2 * y - py] : [x, y];
        const rest = type === "C" ? p.slice(2) : p;
        curveTo([...first, ...rest]); px = rest[0]; py = rest[1];
      } else {
        const [qx, qy] = type === "Q" ? p : /[QT]/.test(last) ? [2 * x - px, 2 * y - py] : [x, y];
        const [ex, ey] = p.slice(-2);
        curveTo([x + 2 / 3 * (qx - x), y + 2 / 3 * (qy - y), ex + 2 / 3 * (qx - ex), ey + 2 / 3 * (qy - ey), ex, ey]);
        px = qx; py = qy;
      }
      last = type;
    }
  }
  finish();
  layer.lines.push(...lines.map(p => p.map(round)));
  layer.curves.push(...curves.map(p => p.map(round)));
  return lines.length + curves.length > 0;
}

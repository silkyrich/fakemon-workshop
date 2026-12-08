// Original creature parts from Fakemon Friends, composed for the workshop.
window.FK = window.FK || {};

(function () {
  const INK = "#3B3354";
  const S = 'stroke="' + INK + '" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"';

  /* ---------- bodies (200×200 canvas) ---------- */

  const BODIES = {
    blob: {
      label: "blob",
      path: "M100,60 C140,60 165,90 165,125 C165,165 135,185 100,185 C65,185 35,165 35,125 C35,90 60,60 100,60 Z",
      faceY: 115, topY: 62, topX: 100
    },
    round: {
      label: "ball",
      path: "M35,120 a65,65 0 1,0 130,0 a65,65 0 1,0 -130,0 Z",
      faceY: 113, topY: 57, topX: 100
    },
    tall: {
      label: "tall",
      path: "M100,45 C130,45 145,65 145,95 L145,150 C145,175 125,188 100,188 C75,188 55,175 55,150 L55,95 C55,65 70,45 100,45 Z",
      faceY: 95, topY: 47, topX: 100
    },
    bean: {
      label: "bean",
      path: "M95,55 C135,50 160,80 158,115 C156,155 130,185 95,185 C60,185 40,160 45,130 C50,105 50,60 95,55 Z",
      faceY: 105, topY: 55, topX: 98
    },
    pear: {
      label: "pear",
      path: "M100,55 C115,55 125,68 125,82 C125,92 122,98 118,104 C140,114 152,135 152,152 C152,175 130,188 100,188 C70,188 48,175 48,152 C48,135 60,114 82,104 C78,98 75,92 75,82 C75,68 85,55 100,55 Z",
      faceY: 140, topY: 56, topX: 100
    }
  };

  /* ---------- eyes ---------- */

  function eyes(kind, y) {
    const L = 100 - 24, R = 100 + 24;
    if (kind === "dot") return [L, R].map(x =>
      '<circle cx="' + x + '" cy="' + y + '" r="7" fill="' + INK + '"/>' +
      '<circle cx="' + (x + 2.5) + '" cy="' + (y - 2.5) + '" r="2.2" fill="#fff"/>').join("");
    if (kind === "big") return [L, R].map(x =>
      '<circle cx="' + x + '" cy="' + y + '" r="14" fill="#fff" ' + S + '/>' +
      '<circle cx="' + x + '" cy="' + (y + 2) + '" r="6.5" fill="' + INK + '"/>' +
      '<circle cx="' + (x + 3) + '" cy="' + (y - 1) + '" r="2.5" fill="#fff"/>').join("");
    if (kind === "sleepy") return [L, R].map(x =>
      '<path d="M' + (x - 9) + "," + y + " Q" + x + "," + (y + 9) + " " + (x + 9) + "," + y + '" fill="none" ' + S + "/>").join("");
    if (kind === "star") return [L, R].map(x => star(x, y, 10)).join("");
    return "";
  }

  function star(cx, cy, r) {
    let p = "";
    for (let i = 0; i < 8; i++) {
      const rr = i % 2 ? r * 0.45 : r;
      const a = (Math.PI / 4) * i - Math.PI / 2;
      p += (i ? "L" : "M") + (cx + rr * Math.cos(a)).toFixed(1) + "," + (cy + rr * Math.sin(a)).toFixed(1);
    }
    return '<path d="' + p + 'Z" fill="' + INK + '"/><circle cx="' + cx + '" cy="' + cy + '" r="2.2" fill="#fff"/>';
  }

  /* ---------- mouths ---------- */

  function mouth(kind, y) {
    const my = y + 23;
    if (kind === "smile") return '<path d="M86,' + my + " Q100," + (my + 12) + " 114," + my + '" fill="none" ' + S + "/>";
    if (kind === "open") return '<ellipse cx="100" cy="' + (my + 4) + '" rx="13" ry="10" fill="' + INK + '"/>' +
      '<path d="M92,' + (my + 8) + " Q100," + (my + 16) + " 108," + (my + 8) + ' Z" fill="#FF8787"/>';
    if (kind === "fang") return '<path d="M84,' + my + " Q100," + (my + 13) + " 116," + my + '" fill="none" ' + S + "/>" +
      '<path d="M91,' + (my + 4) + " l5,9 l5,-8 Z" + '" fill="#fff" stroke="' + INK + '" stroke-width="3"/>';
    if (kind === "cat") return '<path d="M86,' + my + " Q93," + (my + 9) + " 100," + my + " Q107," + (my + 9) + " 114," + my + '" fill="none" ' + S + "/>";
    return "";
  }

  function cheeks(y) {
    return '<ellipse cx="62" cy="' + (y + 14) + '" rx="9" ry="6" fill="#FAA2C1" opacity=".8"/>' +
           '<ellipse cx="138" cy="' + (y + 14) + '" rx="9" ry="6" fill="#FAA2C1" opacity=".8"/>';
  }

  /* ---------- head bits ---------- */

  function head(kind, b, c1, c2) {
    const x = b.topX, y = b.topY;
    if (kind === "ears") return [
      '<path d="M' + (x - 30) + "," + (y + 14) + " C" + (x - 48) + "," + (y - 28) + " " + (x - 30) + "," + (y - 42) + " " + (x - 20) + "," + (y - 30) + " C" + (x - 13) + "," + (y - 20) + " " + (x - 12) + "," + (y + 2) + " " + (x - 16) + "," + (y + 12) + ' Z" fill="' + c1 + '" ' + S + "/>",
      '<path d="M' + (x + 30) + "," + (y + 14) + " C" + (x + 48) + "," + (y - 28) + " " + (x + 30) + "," + (y - 42) + " " + (x + 20) + "," + (y - 30) + " C" + (x + 13) + "," + (y - 20) + " " + (x + 12) + "," + (y + 2) + " " + (x + 16) + "," + (y + 12) + ' Z" fill="' + c1 + '" ' + S + "/>"
    ].join("");
    if (kind === "horns") return [
      '<path d="M' + (x - 34) + "," + (y + 16) + " L" + (x - 44) + "," + (y - 14) + " L" + (x - 18) + "," + (y + 4) + ' Z" fill="' + c2 + '" ' + S + "/>",
      '<path d="M' + (x + 34) + "," + (y + 16) + " L" + (x + 44) + "," + (y - 14) + " L" + (x + 18) + "," + (y + 4) + ' Z" fill="' + c2 + '" ' + S + "/>"
    ].join("");
    if (kind === "leaf") return '<path d="M' + x + "," + (y + 6) + " C" + x + "," + (y - 10) + " " + (x + 4) + "," + (y - 18) + " " + (x + 10) + "," + (y - 24) + '" fill="none" ' + S + "/>" +
      '<path d="M' + (x + 10) + "," + (y - 24) + " C" + (x + 36) + "," + (y - 44) + " " + (x + 52) + "," + (y - 28) + " " + (x + 30) + "," + (y - 12) + " C" + (x + 22) + "," + (y - 7) + " " + (x + 14) + "," + (y - 14) + " " + (x + 10) + "," + (y - 24) + ' Z" fill="#69DB7C" ' + S + "/>";
    if (kind === "fin") return '<path d="M' + (x - 16) + "," + (y + 10) + " C" + (x - 10) + "," + (y - 26) + " " + (x + 14) + "," + (y - 26) + " " + (x + 18) + "," + (y + 10) + ' Z" fill="' + c2 + '" ' + S + "/>";
    if (kind === "antennae") return [
      '<path d="M' + (x - 14) + "," + (y + 8) + " C" + (x - 22) + "," + (y - 14) + " " + (x - 30) + "," + (y - 20) + " " + (x - 34) + "," + (y - 26) + '" fill="none" ' + S + "/>",
      '<circle cx="' + (x - 35) + '" cy="' + (y - 28) + '" r="7" fill="' + c2 + '" ' + S + "/>",
      '<path d="M' + (x + 14) + "," + (y + 8) + " C" + (x + 22) + "," + (y - 14) + " " + (x + 30) + "," + (y - 20) + " " + (x + 34) + "," + (y - 26) + '" fill="none" ' + S + "/>",
      '<circle cx="' + (x + 35) + '" cy="' + (y - 28) + '" r="7" fill="' + c2 + '" ' + S + "/>"
    ].join("");
    return "";
  }

  /* ---------- tails ---------- */

  function tail(kind, c1, c2) {
    if (kind === "curl") return '<path d="M160,150 C185,145 192,122 175,115 C163,110 158,122 168,126" fill="none" ' + S + ' />';
    if (kind === "fintail") return '<path d="M158,138 L190,118 C186,132 186,144 190,158 L158,148 Z" fill="' + c2 + '" ' + S + "/>";
    if (kind === "bolt") return '<path d="M158,140 L184,118 L176,134 L196,128 L172,156 L178,142 Z" fill="#FFD43B" ' + S + ' />';
    if (kind === "fluff") return '<circle cx="172" cy="138" r="14" fill="' + c2 + '" ' + S + "/>" +
      '<circle cx="184" cy="124" r="10" fill="' + c2 + '" ' + S + "/>" +
      '<circle cx="186" cy="146" r="8" fill="' + c2 + '" ' + S + "/>";
    return "";
  }

  /* ---------- body patterns (clipped to the body) ---------- */

  function pattern(kind, b, c2, clipId) {
    if (kind === "none") return "";
    let inner = "";
    if (kind === "belly") inner = '<ellipse cx="100" cy="170" rx="44" ry="38" fill="' + c2 + '"/>';
    if (kind === "spots") inner =
      '<circle cx="70" cy="150" r="10" fill="' + c2 + '"/>' +
      '<circle cx="125" cy="165" r="12" fill="' + c2 + '"/>' +
      '<circle cx="145" cy="115" r="8" fill="' + c2 + '"/>' +
      '<circle cx="58" cy="105" r="7" fill="' + c2 + '"/>';
    if (kind === "stripes") inner =
      '<path d="M20,140 L180,120 L180,134 L20,154 Z" fill="' + c2 + '"/>' +
      '<path d="M20,168 L180,148 L180,162 L20,182 Z" fill="' + c2 + '"/>';
    return '<g clip-path="url(#' + clipId + ')">' + inner + "</g>";
  }

  /* ---------- the catalog the creator uses ---------- */

  FK.CATALOG = {
    body:    ["blob", "round", "tall", "bean", "pear"],
    eyes:    ["dot", "big", "sleepy", "star"],
    mouth:   ["smile", "open", "fang", "cat"],
    head:    ["none", "ears", "horns", "leaf", "fin", "antennae"],
    tail:    ["none", "curl", "fintail", "bolt", "fluff"],
    pattern: ["none", "belly", "spots", "stripes"]
  };

  FK.COLORS = ["#FF6B6B", "#FFA94D", "#FFD43B", "#69DB7C", "#3BC9DB", "#4DABF7", "#B197FC", "#FAA2C1", "#CDAA7D", "#E7F5FF"];

  let clipSeq = 0;

  /* ---------- the one true fakemon renderer ---------- */

  FK.renderFakemon = function (def) {
    const p = def.parts, c1 = def.colors[0], c2 = def.colors[1];
    const b = BODIES[p.body] || BODIES.blob;
    const clipId = "bclip" + (++clipSeq);
    const evolved = def.stage >= 1;
    const champion = def.stage >= 2;
    const wings = evolved
      ? '<g ' + S + ' fill="' + c2 + '"><path d="M55 126Q14 129 9 60Q45 62 67 104Z"/><path d="M145 126Q186 129 191 60Q155 62 133 104Z"/></g>'
      : '';
    const crown = champion
      ? '<path d="M84 45L80 28L94 35L100 17L106 35L120 28L116 45Z" fill="#ffc966" ' + S + '/>'
      : '';
    const feet = '<g ' + S + ' fill="' + c1 + '"><ellipse cx="76" cy="176" rx="19" ry="13"/><ellipse cx="125" cy="176" rx="19" ry="13"/></g>';
    return '<svg viewBox="0 0 200 210" xmlns="http://www.w3.org/2000/svg">' +
      '<defs><clipPath id="' + clipId + '"><path d="' + b.path + '"/></clipPath></defs>' +
      '<ellipse cx="100" cy="194" rx="52" ry="9" fill="rgba(59,51,84,.12)"/>' +
      wings + tail(p.tail, c1, c2) + feet +
      head(p.head, b, c1, c2) +
      '<path d="' + b.path + '" fill="' + c1 + '" ' + S + "/>" +
      pattern(p.pattern, b, c2, clipId) +
      eyes(p.eyes, b.faceY) +
      cheeks(b.faceY) +
      mouth(p.mouth, b.faceY) + crown +
      "</svg>";
  };

})();

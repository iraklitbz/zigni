// Motivos en coordenadas locales, centrados en el origen. Ninguna coordenada viene del modelo.
function pen(art, x, y, scale = 1, angle = 0) {
  const a = scale * Math.cos(angle), b = scale * Math.sin(angle);
  const round = n => Math.round(n * 100) / 100;
  const path = (layer, kind) => (...points) => {
    const out = [];
    for (let i = 0; i < points.length; i += 2) {
      const u = points[i], v = points[i+1];
      out.push(round(x + a*u - b*v), round(y + b*u + a*v));
    }
    layer[kind].push(out);
  };
  return {
    line: path(art.ink, "lines"), curve: path(art.ink, "curves"),
    hatch: path(art.shade, "lines"), fine: path(art.shade, "curves"),
    ring(u,v,r) { art.ink.circles.push([round(x+a*u-b*v),round(y+b*u+a*v),round(scale*r)]); }
  };
}

function butterfly({curve, fine, ring, line}) {
  for (const s of [-1,1]) {
    const wing = (draw,...p) => draw(...p.map((n,i) => i%2 ? n : s*n));
    wing(curve, 3,-9, 20,-43, 82,-76, 80,-48);
    wing(curve, 80,-48, 73,-13, 61,1, 41,5);
    wing(curve, 41,5, 65,26, 43,54, 29,49);
    wing(curve, 29,49, 12,48, 6,23, 3,8);
    wing(curve, 3,4, 17,-1, 28,7, 41,5);
    wing(curve, 0,-12, 4,-6, 3,24, 0,32);
    wing(curve, 0,-16, 3,-31, 11,-32, 13,-38);
    ring(13*s,-38,1.1);
    for (const [x,y] of [[74,-49],[67,-31],[57,-15],[43,-2],[44,18],[38,35],[27,43],[17,37]]) {
      wing(fine, 3,4, x/3,y/2, x*.65,y*.83, x,y);
    }
    wing(fine, 6,-10, 30,-40, 67,-57, 74,-49);
    wing(fine, 74,-49, 66,-12, 52,-4, 38,0);
    wing(fine, 38,7, 62,32, 29,65, 12,28);
    for (let i=0;i<5;i++) ring(s*(69-i*4),-40+i*7,1.6);
    ring(s*33,27,5); ring(s*33,27,2);
  }
  ring(0,-14,2);
  line(0,-10,0,24);
}

function rose({curve, fine, line, hatch}) {
  curve(0,68,-7,34,8,2,0,-15);
  fine(3,68,-4,34,11,2,3,-15);
  curve(0,-15,-24,-14,-30,-41,-36,-51);
  curve(-36,-51,-20,-54,0,-40,11,-20);
  curve(0,-15,28,-15,27,-43,36,-55);
  curve(36,-55,16,-56,-4,-34,-10,-17);
  curve(-28,-49,-27,-69,15,-74,26,-54);
  curve(-23,-48,-18,-64,21,-63,16,-48);
  curve(-12,-44,-13,-55,12,-57,8,-44);
  curve(-4,-40,-6,-49,6,-49,4,-43);
  line(-20,-24,-25,-14,-8,-17,0,-10,10,-16,25,-14,20,-24);
  for (const s of [-1,1]) {
    const y = s>0 ? 24 : 44;
    curve(0,y,12*s,y-27,30*s,y-27,48*s,y-30);
    curve(48*s,y-30,33*s,y-6,29*s,y+1,0,y);
    fine(0,y,18*s,y-12,32*s,y-16,48*s,y-30);
    for (let i=0;i<5;i++) hatch(s*(9+5*i),y-6-i*3,s*(12+5*i),y-15-i*2);
    for (let i=0;i<6;i++) fine(10*s,-18,18*s,-21,(19+i)*s,-29,(19+i)*s,-37-i);
  }
}

function eye({curve,ring,fine,hatch}) {
  for (const s of [-1,1]) {
    curve(-86,0,-38,55*s,38,55*s,86,0);
    fine(-78,9*s,-32,61*s,32,61*s,78,9*s);
  }
  for(const r of [12,15,34,37]) ring(0,0,r);
  ring(-5,-5,3);
  for(let i=0;i<60;i++) {
    const t=i*Math.PI/30, r=28+5*Math.sin(i*7);
    hatch(15*Math.cos(t),15*Math.sin(t),r*Math.cos(t),r*Math.sin(t));
  }
}

function book({curve,line,fine,hatch}) {
  line(0,-29,0,50);
  for(const s of [-1,1]) {
    curve(0,-29,22*s,-52,49*s,-49,77*s,-43);
    curve(0,50,22*s,27,49*s,30,77*s,36);
    line(77*s,-43,77*s,36);
    line(77*s,-36,84*s,-35,84*s,46);
    curve(84*s,46,54*s,38,25*s,41,0,53);
    for(let i=0;i<8;i++){
      const y=i*7-18;
      fine(10*s,y,27*s,y-12,46*s,y-13,(i===7?48:68)*s,y-10);
    }
    for(let i=1;i<5;i++) hatch(s*i,-25-i,s*i,47-i);
    fine(0,51,25*s,35,54*s,36,81*s,41);
  }
}

function clock({ring,line,hatch}) {
  for(const r of [3,57,62,65]) ring(0,0,r);
  for(let i=0;i<60;i++){
    const t=i*Math.PI/30, r=i%5?53:47;
    (i%5?hatch:line)(r*Math.cos(t),r*Math.sin(t),56*Math.cos(t),56*Math.sin(t));
  }
  line(-25,-17,0,0,36,-23);
  hatch(0,0,10,42);
}

function letter({line,hatch,ring}) {
  line(-73,-44,73,-44,73,44,-73,44,-73,-44,0,4,73,-44);
  line(-73,44,-18,-8); line(73,44,18,-8);
  ring(0,10,7); ring(0,10,10);
  for(let i=0;i<6;i++) hatch(-65+i*3,40,-24+i*2,2+i*3);
}

function windowFrame({line,curve,hatch,ring}) {
  for(const s of [-1,1]) {
    for(const r of [43,49]) {
      curve(0,-72,27*s,-72,r*s,-52,r*s,-23);
      line(r*s,-23,r*s,61,0,61);
    }
    for(let i=0;i<10;i++) hatch(s*(16+i*3),55,s*(12+i*3),60);
    line(0,-20,43*s,-20); line(0,18,43*s,18);
  }
  line(0,-72,0,61); line(-60,61,60,61,60,66,-60,66,-60,61);
  ring(22,-39,8);
}

function compass({line,ring,hatch}) {
  ring(0,0,54); ring(0,0,58);
  for(let i=0;i<8;i++) {
    const t=Math.PI*i/4, c=Math.cos(t), s=Math.sin(t), r=i%2?40:76;
    line(10*c-5*s,10*s+5*c,r*c,r*s,10*c+5*s,10*s-5*c);
    hatch(0,0,r*c,r*s);
    for(let j=0;j<6;j++){
      const a=t+j*Math.PI/24;
      hatch(49*Math.cos(a),49*Math.sin(a),54*Math.cos(a),54*Math.sin(a));
    }
  }
  ring(0,0,10);
}

function tree({curve,fine,hatch}) {
  // Árbol de invierno. Cada ramificación nace en el extremo de su rama.
  function branch(x,y,len,angle,depth) {
    const u=x+len*Math.sin(angle), v=y-len*Math.cos(angle);
    const bend=Math.sin(x*1.7+y)*len*.12;
    (depth>2?curve:fine)(x,y,x+(u-x)*.3+bend,y+(v-y)*.3,u-bend,v+len*.22,u,v);
    if(depth>0) {
      branch(u,v,len*.73,angle-.44+.1*Math.sin(y),depth-1);
      branch(u,v,len*.69,angle+.53+.14*Math.cos(x),depth-1);
    }
  }
  for(const s of [-1,1]){
    curve(35*s,64,5*s,60,6*s,36,4*s,12);
    branch(4*s,12,39,.88*s,4);
    fine(14*s,63,3*s,54,4*s,32,2*s,20);
    for(let i=0;i<5;i++) hatch(s*(7+i*6),64+i*2,s*(74-i*7),63+i*2);
  }
  branch(0,21,34,.06,5);
}

function ship({line,curve,fine,hatch}) {
  line(-74,32,76,32,52,54,-55,54,-74,32);
  line(-8,32,-8,-68,19,-62,-8,-55);
  curve(-13,-49,-25,-18,-45,10,-61,23);
  line(-61,23,-13,23,-13,-49);
  curve(-2,-52,32,-36,38,-10,61,22);
  curve(61,22,40,13,16,15,-2,25);
  line(-2,25,-2,-52);
  for(let i=0;i<5;i++) {
    hatch(-68+4*i,36+i*4,68-4*i,36+i*4);
    fine(1,-47+i*12,18,-34+i*11,27,-17+i*8,37,2+i*3);
    fine(-85,60+i*4,-20,53+i*4,30,67+i*4,85,58+i*4);
  }
}

function tower({line,ring,curve,hatch}) {
  line(-32,62,-18,-27,18,-27,32,62,-32,62);
  line(-24,-27,-24,-34,24,-34,24,-27,-24,-27);
  line(-15,-34,-15,-55,15,-55,15,-34,-15,-34);
  line(-20,-55,0,-70,20,-55,-20,-55);
  ring(0,-44,6);
  line(-6,62,-6,42,6,42,6,62);
  for(let i=0;i<18;i++) hatch(7,-24+i*4,18+i*.55,-24+i*4);
  for(const s of [-1,1]) {
    line(s*19,-47,s*83,-61); line(s*19,-40,s*83,-26);
    curve(0,63,34*s,62,54*s,67,86*s,70);
  }
}

function key({line,ring,hatch}) {
  ring(-43,0,29); ring(-43,0,22);
  line(-14,-4,76,-4,76,16,68,16,68,9,59,9,59,20,50,20,50,4,-14,4);
  for(let i=0;i<4;i++) hatch(-10,i,73,i);
  for(let i=0;i<18;i++) {
    const a=i*Math.PI/9;
    hatch(-43+22*Math.cos(a),22*Math.sin(a),-43+29*Math.cos(a),29*Math.sin(a));
  }
}

function mountains({line,hatch,ring}) {
  line(-91,46,-46,-26,-33,-9,-5,-59,32,-3,49,-29,91,46,-91,46);
  line(-24,-25,-15,-19,-6,-30,3,-18,9,-21,23,-16);
  line(-67,46,-33,-9); line(2,46,32,-3);
  ring(45,-51,14);
  for(let i=0;i<14;i++) hatch(-5+i*2,-54+i*3,-23+i*3,-20+i*4);
}

const motifs = { eye, book, clock, letter, window:windowFrame, compass, butterfly, rose, tree, ship, lighthouse:tower, key, mountains };
export const subjects = Object.keys(motifs);
export const settings = ["asteroid","stars","flight","sun","alone"];
export function render({subject,setting,tilt}) {
  if (!subjects.includes(subject) || !settings.includes(setting) || ![-1,0,1].includes(tilt))
    throw new Error("Unknown composition");
  const layer = () => ({lines:[],curves:[],circles:[]});
  const art = {ink:layer(),shade:layer()};
  const planet = setting === "asteroid" && subject === "rose";
  const flight = setting === "flight" && subject === "butterfly";
  const scale = planet ? .72 : flight ? .89 : 1.08;
  const angle = ["butterfly","key"].includes(subject) ? tilt*.32 : 0;
  motifs[subject](pen(art,flight ? 155 : 180,planet ? 72 : 116,scale,angle));
  const p = pen(art,180,118);
  if (planet) {
    p.ring(0,43,40);
    for (let i=0;i<8;i++) p.fine(-37+i*2,53,-28,80-i,13,88-i,32,63-i);
    p.curve(-29,24,-26,14,-4,18,-15,24);
    p.curve(-15,24,-20,28,-31,28,-29,24);
    p.ring(18,42,5); p.ring(24,28,2);
  }
  if (planet || setting === "stars") {
    for (const [x,y,r] of [[-98,-46,7],[79,-68,5],[109,14,9],[-77,33,4],[-126,4,2],[65,54,3]]) {
      p.line(x,y-r*1.6,x+r*.23,y-r*.25,x+r,y,x+r*.23,y+r*.25,x,y+r*1.6,x-r*.23,y+r*.25,x-r,y,x-r*.23,y-r*.25,x,y-r*1.6);
    }
  } else if (flight) {
    butterfly(pen(art,250,57,.32,.5));
    butterfly(pen(art,286,102,.19,-.25));
    p.fine(-120,65,-97,63,-96,45,-84,52);
    p.fine(-84,52,-69,61,-98,69,-78,42);
  } else if (setting === "sun") {
    p.ring(-94,-57,19);
    for(let y=-15;y<=15;y+=3) {
      const w=Math.sqrt(361-y*y);
      p.hatch(-94-w,y-57,-94+w,y-57);
    }
  }
  return art;
}

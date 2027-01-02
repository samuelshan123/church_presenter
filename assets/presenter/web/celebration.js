/* Celebration slides (birthday, Christmas, ...) and effects such as confetti.

   index.html owns the transport and the background. This file draws the moving
   effects on #effects-canvas and the words in #celebration. It uses only what
   the payload says: colours, sizes and text areas are resolved by the app in
   lib/models/celebration.dart.

   The app's own preview draws the same effects in
   lib/views/features/celebrations/utils/effect_system.dart. Change both
   together, or the preview will no longer match the display. */
(function () {
  'use strict';

  /* Slides are designed on a 1280 x 720 stage. The drawing fills the window,
     cropping the edges on other shapes, exactly like the scene behind it. */
  const STAGE_W = 1280;
  const STAGE_H = 720;
  /* Effects look the same at 1080p, and a 4K canvas would stall a TV stick. */
  const MAX_CANVAS_WIDTH = 1920;
  const TAU = Math.PI * 2;

  const PER_SLIDE = { confetti: 110, petals: 56, balloons: 13, snow: 130, sparkles: 34 };
  const PER_BURST = { confetti: 200, balloons: 20, fireworks: 7, sparkles: 60 };
  const SPARKS = 46;         /* from one rocket */
  /* Tapping an effect over and over, or while this page is in the background
     and draws nothing, would pile up thousands of pieces and hang the browser. */
  const MAX_BURSTS = 3;
  const DEFAULT_PALETTE = ['#ffd84d', '#2ec4b6', '#ff6f91', '#ffffff', '#5b8cff'];

  const canvas = document.getElementById('effects-canvas');
  const ctx = canvas.getContext('2d');
  const layer = document.getElementById('celebration');
  const area = document.getElementById('celebration-area');
  const box = document.getElementById('celebration-box');
  const words = document.getElementById('celebration-words');
  const photo = document.getElementById('celebration-photo');
  const heading = document.getElementById('celebration-heading');
  const nameEl = document.getElementById('celebration-name');
  const message = document.getElementById('celebration-message');

  let slide = null;        /* metadata of the slide on screen, or null */
  let playedId = null;     /* playId whose entrance has already been shown */
  let ambient = [];        /* pieces that belong to the slide */
  let shots = [];          /* pieces from a burst, and rockets */
  let nextRocket = 0;
  let clock = 0;
  let frame = null;
  let lastTime = 0;

  function random(from, to) { return from + Math.random() * (to - from); }
  function pick(list) { return list[Math.floor(Math.random() * list.length)]; }
  function palette() { return slide ? slide.layout.palette : DEFAULT_PALETTE; }

  /* ---------------------------------------------------------------- pieces */

  function makePiece(kind) {
    const colors = palette();
    switch (kind) {
      case 'confetti':
        return {
          kind: kind, x: random(0, 1280), y: random(-760, -20),
          vx: random(-25, 25), vy: random(95, 190), w: random(9, 17), h: random(14, 26),
          angle: random(0, TAU), spin: random(-2.5, 2.5), phase: random(0, TAU), rate: random(3, 8),
          color: pick(colors)
        };
      case 'petals':
        return {
          kind: kind, x: random(0, 1280), y: random(-760, -20),
          vx: random(10, 45), vy: random(50, 105), w: random(8, 13), h: random(14, 22),
          angle: random(0, TAU), spin: random(-1.4, 1.4), phase: random(0, TAU), rate: random(1.5, 3),
          color: pick(colors.slice(0, 3))
        };
      case 'balloons':
        return {
          kind: kind, x: random(40, 1240), y: random(780, 1660), vy: random(75, 135),
          w: random(34, 52), phase: random(0, TAU), rate: random(0.7, 1.4), color: pick(colors)
        };
      case 'snow':
        return {
          kind: kind, x: random(0, 1280), y: random(-740, -10), vy: random(45, 115),
          w: random(2, 6.5), phase: random(0, TAU), rate: random(0.5, 1.4), alpha: random(0.55, 0.95)
        };
      default:
        return {
          kind: 'sparkles', x: random(30, 1250), y: random(20, 640), w: random(9, 26),
          age: -random(0, 2), life: random(1.2, 2.6), color: pick(colors.slice(0, 2))
        };
    }
  }

  function makeRocket(delay) {
    return {
      kind: 'rocket', x: random(130, 1150), y: STAGE_H + delay * 560,
      top: random(90, 320), color: pick(palette())
    };
  }

  /* A piece that has left the screen comes back at the edge it started from. */
  function recycle(kind) {
    const piece = makePiece(kind);
    if (kind === 'balloons') piece.y = 800;
    else if (kind === 'sparkles') piece.age = 0;
    else piece.y = -30;
    return piece;
  }

  function explode(rocket) {
    const sparks = [];
    for (let i = 0; i < SPARKS; i++) {
      const inner = i % 3 === 0;
      const angle = i / SPARKS * TAU;
      const speed = inner ? random(70, 150) : random(190, 260);
      sparks.push({
        kind: 'spark', x: rocket.x, y: rocket.y,
        vx: Math.cos(angle) * speed, vy: Math.sin(angle) * speed,
        age: 0, life: random(1.1, 1.8), color: inner ? '#ffffff' : rocket.color
      });
    }
    return sparks;
  }

  /* Moves a piece. False once it has left the screen or burnt out. */
  function move(p, dt) {
    if (p.kind === 'rocket') { p.y -= 560 * dt; return p.y > p.top; }
    if (p.kind === 'spark') {
      const drag = 1 - 1.5 * dt;
      p.vx *= drag;
      p.vy = p.vy * drag + 95 * dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.age += dt;
      return p.age < p.life;
    }
    if (p.kind === 'sparkles') { p.age += dt; return p.age < p.life; }

    p.phase += p.rate * dt;
    if (p.kind === 'balloons') {
      p.y -= p.vy * dt;
      p.x += Math.sin(p.phase) * 16 * dt;
      return p.y > -170;
    }
    if (p.kind === 'snow') {
      p.y += p.vy * dt;
      p.x += Math.sin(p.phase) * 18 * dt;
      return p.y < 735;
    }
    p.angle += p.spin * dt;
    if (p.maxFall) {           /* fired from a cannon: rises, then flutters down */
      p.vx *= 1 - 1.1 * dt;
      p.vy = Math.min(p.maxFall, p.vy + 780 * dt);
    }
    p.x += (p.vx + Math.sin(p.phase) * 26) * dt;
    p.y += p.vy * dt;
    return p.y < 750;
  }

  function step(dt) {
    clock += dt;
    const kind = slide ? slide.effect : 'none';
    const amount = slide ? slide.amount : 0;
    const wanted = Math.round((PER_SLIDE[kind] || 0) * amount / 50);

    if (ambient.length && ambient[0].kind !== kind) ambient = [];
    while (ambient.length < wanted) ambient.push(makePiece(kind));
    ambient.length = wanted;

    if (kind === 'fireworks') {
      nextRocket -= dt;
      if (nextRocket <= 0) {
        shots.push(makeRocket(0));
        nextRocket = random(0.45, 1.2) * 50 / amount;
      }
    }

    for (let i = 0; i < ambient.length; i++) {
      if (!move(ambient[i], dt)) ambient[i] = recycle(kind);
    }
    let sparks = [];
    shots = shots.filter(function (p) {
      if (move(p, dt)) return true;
      if (p.kind === 'rocket') sparks = sparks.concat(explode(p));
      return false;
    }).concat(sparks);
  }

  /* --------------------------------------------------------------- drawing */

  function circle(x, y, r) { ctx.beginPath(); ctx.arc(x, y, r, 0, TAU); ctx.fill(); }

  function drawStar(x, y, r) {
    const pinch = r * 0.12;
    ctx.beginPath();
    ctx.moveTo(x, y - r);
    ctx.quadraticCurveTo(x + pinch, y - pinch, x + r, y);
    ctx.quadraticCurveTo(x + pinch, y + pinch, x, y + r);
    ctx.quadraticCurveTo(x - pinch, y + pinch, x - r, y);
    ctx.quadraticCurveTo(x - pinch, y - pinch, x, y - r);
    ctx.fill();
  }

  function drawBalloon(p) {
    const w = p.w;
    const h = w * 1.22;
    ctx.save();
    ctx.translate(p.x, p.y);
    ctx.rotate(Math.sin(p.phase) * 0.07);
    ctx.strokeStyle = 'rgba(255, 255, 255, 0.7)';
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.moveTo(0, h);
    ctx.quadraticCurveTo(-14, h + 40, 4, h + 92);
    ctx.stroke();
    ctx.beginPath();
    ctx.ellipse(0, 0, w, h, 0, 0, TAU);
    ctx.fill();
    ctx.beginPath();
    ctx.moveTo(-7, h + 9);
    ctx.lineTo(7, h + 9);
    ctx.lineTo(0, h - 5);
    ctx.fill();
    ctx.globalAlpha = 0.5;
    ctx.fillStyle = '#ffffff';
    ctx.beginPath();
    ctx.ellipse(-w * 0.38, -h * 0.42, w * 0.13, h * 0.24, 0.5, 0, TAU);
    ctx.fill();
    ctx.restore();
  }

  function draw(p) {
    ctx.globalAlpha = 1;
    ctx.fillStyle = p.color || '#ffffff';
    if (p.kind === 'snow') { ctx.globalAlpha = p.alpha; circle(p.x, p.y, p.w); return; }
    if (p.kind === 'balloons') { drawBalloon(p); return; }
    if (p.kind === 'rocket') {
      if (p.y < STAGE_H) { ctx.globalAlpha = 0.9; ctx.fillRect(p.x - 2, p.y, 4, 26); }
      return;
    }
    if (p.kind === 'sparkles') {
      if (p.age < 0) return;
      const glow = Math.sin(Math.PI * p.age / p.life);
      ctx.globalAlpha = Math.max(0, glow);
      drawStar(p.x, p.y, p.w * (0.6 + glow * 0.4));
      return;
    }
    if (p.kind === 'spark') {
      const left = Math.max(0, 1 - p.age / p.life);
      ctx.globalAlpha = left;
      ctx.strokeStyle = p.color;
      ctx.lineWidth = 2 + left * 3;
      ctx.lineCap = 'round';
      ctx.beginPath();
      ctx.moveTo(p.x, p.y);
      ctx.lineTo(p.x - p.vx * 0.07, p.y - p.vy * 0.07);
      ctx.stroke();
      return;
    }
    ctx.save();
    ctx.translate(p.x, p.y);
    ctx.rotate(p.angle);
    const turn = Math.cos(p.phase);
    if (p.kind === 'petals') {
      ctx.globalAlpha = 0.9;
      ctx.scale(0.45 + Math.abs(turn) * 0.55, 1);
      ctx.beginPath();
      ctx.moveTo(0, -p.h / 2);
      ctx.quadraticCurveTo(p.w, 0, 0, p.h / 2);
      ctx.quadraticCurveTo(-p.w, 0, 0, -p.h / 2);
      ctx.fill();
    } else {
      ctx.globalAlpha = turn < 0 ? 0.72 : 1;
      ctx.scale(1, Math.max(0.12, Math.abs(turn)));
      ctx.fillRect(-p.w / 2, -p.h / 2, p.w, p.h);
    }
    ctx.restore();
  }

  function paint() {
    const scale = Math.max(canvas.width / STAGE_W, canvas.height / STAGE_H);
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, canvas.width, canvas.height);
    ctx.setTransform(
      scale, 0, 0, scale,
      (canvas.width - STAGE_W * scale) / 2,
      (canvas.height - STAGE_H * scale) / 2
    );
    /* Candle flames and the star shimmer. */
    (slide ? slide.layout.glows : []).forEach(function (glow, i) {
      const pulse = Math.sin(clock * 5 + i * 1.9);
      ctx.fillStyle = '#ffe9a8';
      ctx.globalAlpha = 0.12 + pulse * 0.07;
      circle(glow[0], glow[1], glow[2] * (1.12 + pulse * 0.08));
    });
    ambient.forEach(draw);
    shots.forEach(draw);
    ctx.globalAlpha = 1;
  }

  /* The loop runs only while something moves: this page can sit on a plain
     verse for a whole sermon. */
  function busy() {
    return shots.length > 0 ||
      (slide !== null && (slide.effect !== 'none' || slide.layout.glows.length > 0));
  }

  function tick(now) {
    const dt = Math.min(0.05, (now - lastTime) / 1000);
    lastTime = now;
    step(dt);
    paint();
    frame = busy() ? requestAnimationFrame(tick) : null;
    if (frame === null) canvas.style.display = 'none';
  }

  function run() {
    if (frame !== null || !busy()) return;
    canvas.style.display = 'block';
    lastTime = performance.now();
    frame = requestAnimationFrame(tick);
  }

  /* ----------------------------------------------------------------- words */

  function textWidth() {
    const range = document.createRange();
    return Math.max.apply(null, [heading, nameEl, message].map(function (el) {
      if (!el.offsetWidth) return 0;
      range.selectNodeContents(el);
      /* The entrance may have scaled the line; undo that. */
      const scale = el.getBoundingClientRect().width / el.offsetWidth;
      return Math.ceil(range.getBoundingClientRect().width / scale);
    }));
  }

  /* Sizes are in hundredths of the 16:9 slide that fits inside the window. */
  function layOut() {
    const width = window.innerWidth;
    const height = window.innerHeight;
    const ratio = Math.min(window.devicePixelRatio || 1, MAX_CANVAS_WIDTH / width);
    const canvasW = Math.round(width * ratio);
    const canvasH = Math.round(height * ratio);
    /* Setting the size wipes the canvas, so only do it when it changed. */
    if (canvas.width !== canvasW || canvas.height !== canvasH) {
      canvas.width = canvasW;
      canvas.height = canvasH;
    }

    if (!slide) return;
    const layout = slide.layout;
    const slideW = Math.min(width, height * STAGE_W / STAGE_H);
    const slideH = slideW * STAGE_H / STAGE_W;
    const unit = slideW / 100;
    area.style.left = ((width - slideW) / 2 + layout.area[0] * slideW) + 'px';
    area.style.top = ((height - slideH) / 2 + layout.area[1] * slideH) + 'px';
    area.style.width = (layout.area[2] * slideW) + 'px';
    area.style.height = (layout.area[3] * slideH) + 'px';

    heading.style.fontSize = (layout.headingSize * unit) + 'px';
    nameEl.style.fontSize = (layout.nameSize * unit) + 'px';
    message.style.fontSize = (2.5 * unit) + 'px';
    photo.style.width = photo.style.height = (23 * unit) + 'px';
    photo.style.marginRight = (3.4 * unit) + 'px';
    photo.style.borderWidth = (0.7 * unit) + 'px';
    photo.style.borderRadius = slide.photoShape === 'circle' ? '50%' : (1.6 * unit) + 'px';
    layer.style.textShadow = layout.shadow
      ? '0 ' + (0.25 * unit) + 'px ' + (0.9 * unit) + 'px rgba(0, 0, 0, 0.3)'
      : 'none';

    box.style.transform = 'none';
    words.style.width = 'auto';
    /* A long Tamil heading can be a single word that is wider than its area.
       Shrink just that line, not the verse with it. */
    [heading, nameEl].forEach(function (el) {
      if (el.scrollWidth > el.clientWidth) {
        el.style.fontSize = (parseFloat(el.style.fontSize) * el.clientWidth / el.scrollWidth) + 'px';
      }
    });
    /* Wrapped text keeps the full width, which leaves a hole beside a photo. */
    if (photo.style.display !== 'none') words.style.width = (textWidth() + 2) + 'px';

    /* Then shrink the whole block until it fits. */
    const fit = Math.min(
      1,
      area.clientHeight / box.offsetHeight,
      area.clientWidth / box.scrollWidth
    );
    if (fit < 1) box.style.transform = 'scale(' + fit + ')';
  }

  function playEntrance() {
    const frames = {
      pop: [
        { opacity: 0, transform: 'scale(0.5)' },
        { opacity: 1, transform: 'scale(1.07)', offset: 0.7 },
        { opacity: 1, transform: 'scale(1)' }
      ],
      rise: [
        { opacity: 0, transform: 'translateY(70%)' },
        { opacity: 1, transform: 'translateY(0)' }
      ]
    }[slide.entrance] || [{ opacity: 0 }, { opacity: 1 }];

    [photo, heading, nameEl, message]
      .filter(function (el) { return el.animate && el.style.display !== 'none'; })
      .forEach(function (el, i) {
        el.animate(frames, {
          duration: slide.entrance === 'fade' ? 1300 : 700,
          delay: 120 + i * 170,
          easing: 'cubic-bezier(0.2, 0.8, 0.3, 1)',
          fill: 'backwards'
        });
      });
  }

  function setText(el, text) {
    el.textContent = text || '';
    el.style.display = text ? 'block' : 'none';
  }

  /* Shows a slide, or with null takes it away. Safe to call again with the
     same slide, which every re-broadcast does. */
  function show(metadata, photoUrl) {
    slide = metadata;
    layer.style.display = slide ? 'block' : 'none';
    if (!slide) { playedId = null; return; }

    const layout = slide.layout;
    setText(heading, slide.heading);
    setText(nameEl, slide.name);
    setText(message, slide.message);
    layer.style.color = layout.ink;
    nameEl.style.color = layout.accent;
    area.className = layout.left ? 'left' : '';

    photo.style.display = photoUrl ? 'block' : 'none';
    if (photoUrl && photo.getAttribute('src') !== photoUrl) photo.src = photoUrl;

    layOut();
    if (slide.playId !== playedId) {
      playedId = slide.playId;
      playEntrance();
    }
    run();
  }

  /* How many pieces a burst may add: fewer than usual, or none, while the
     bursts before it are still on screen. A rocket counts as all its sparks. */
  function burstSize(kind) {
    const usual = PER_BURST[kind] || 0;
    const weight = kind === 'fireworks' ? SPARKS : 1;
    let room = usual * weight * MAX_BURSTS;
    shots.forEach(function (p) {
      if (p.kind === kind || (kind === 'fireworks' && p.kind === 'spark')) room--;
      else if (kind === 'fireworks' && p.kind === 'rocket') room -= SPARKS;
    });
    return Math.max(0, Math.min(usual, Math.floor(room / weight)));
  }

  /* Fires one effect over whatever is on screen. */
  function fire(kind) {
    const count = burstSize(kind);
    let i;
    if (kind === 'confetti') {
      for (i = 0; i < count; i++) {
        const fromLeft = i % 2 === 0;
        const angle = random(0.85, 1.4);
        const speed = random(560, 1250);
        const piece = makePiece('confetti');
        piece.x = fromLeft ? -10 : 1290;
        piece.y = 730;
        piece.vx = Math.cos(angle) * speed * (fromLeft ? 1 : -1);
        piece.vy = -Math.sin(angle) * speed;
        piece.maxFall = random(130, 230);
        shots.push(piece);
      }
    } else if (kind === 'balloons') {
      for (i = 0; i < count; i++) {
        const balloon = makePiece('balloons');
        balloon.y = random(770, 1050);
        balloon.vy = random(170, 270);
        shots.push(balloon);
      }
    } else if (kind === 'fireworks') {
      for (i = 0; i < count; i++) shots.push(makeRocket(i * 0.28));
    } else if (kind === 'sparkles') {
      for (i = 0; i < count; i++) {
        const sparkle = makePiece('sparkles');
        sparkle.age = -random(0, 0.8);
        shots.push(sparkle);
      }
    }
    run();
  }

  window.addEventListener('resize', layOut);
  photo.addEventListener('load', layOut);
  /* The font is only fetched once there is text to show: measure again then. */
  if (document.fonts && document.fonts.addEventListener) {
    document.fonts.addEventListener('loadingdone', layOut);
  }
  layOut();

  window.Celebration = { show: show, fire: fire };
})();

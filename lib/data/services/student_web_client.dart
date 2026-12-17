/// Self-contained offline HTML5 + CSS + JS web client served to the student's
/// browser (iPhone Safari, Android Chrome, or desktop) over local Wi-Fi / Hotspot.
///
/// Mirrors the Trainer Flutter app visually 1:1 (arrows with solid black borders,
/// L-shaped knight arrows, 4 square highlight colors, ×/○ marks, burgundy check,
/// fallen king + `#` mate sticker, legal move hints, and promotion modal).
class StudentWebClient {
  const StudentWebClient._();

  static String buildHtml() => _htmlTemplate;

  static const String _htmlTemplate = r'''<!DOCTYPE html>
<html lang="ru">
<head>
<meta charset="UTF-8" />
<meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no" />
<meta name="apple-mobile-web-app-capable" content="yes" />
<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent" />
<title>Chess Trainer — Ученик</title>
<style>
  :root {
    --bg: #16181D;
    --surface: #1F232B;
    --elevated: #2A2F3A;
    --accent: #4CAF50;
    --light-sq: #EEEED2;
    --dark-sq: #769656;
    --last-light: #F6F669;
    --last-dark: #BACA2B;
  }
  * { box-sizing: border-box; -webkit-tap-highlight-color: transparent; user-select: none; -webkit-user-select: none; }
  html, body {
    margin: 0; padding: 0;
    background: var(--bg); color: #fff;
    font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
    min-height: 100dvh;
    overscroll-behavior: none;
  }
  .app {
    max-width: 540px;
    margin: 0 auto;
    padding: 10px 12px 20px;
    display: flex;
    flex-direction: column;
    gap: 8px;
  }
  .topbar {
    display: flex;
    align-items: center;
    justify-content: space-between;
    background: var(--surface);
    padding: 9px 12px;
    border-radius: 12px;
    gap: 8px;
  }
  .brand {
    display: flex; align-items: center; gap: 8px;
    font-weight: 700; font-size: 15px;
  }
  .conn-badge {
    display: inline-flex; align-items: center; gap: 6px;
    font-size: 12px; font-weight: 600;
    padding: 4px 9px; border-radius: 999px;
    background: var(--elevated); color: #cbd5e1;
  }
  .dot {
    width: 8px; height: 8px; border-radius: 50%;
    background: #f59e0b;
  }
  .dot.ok { background: #22c55e; }
  .dot.err { background: #ef4444; }

  .status-bar {
    display: flex; align-items: center; gap: 8px;
    background: var(--elevated);
    padding: 9px 12px; border-radius: 10px;
    font-size: 13px; font-weight: 600;
  }
  .turn-dot {
    width: 12px; height: 12px; border-radius: 50%;
    border: 1.5px solid rgba(255,255,255,0.55);
    flex-shrink: 0;
  }
  .status-text { flex: 1; }
  .kw-check { color: #FFCA28; font-weight: 800; }
  .kw-mate { color: #FF5252; font-weight: 800; }
  .kw-stale { color: #90CAF9; font-weight: 700; }

  .history-banner {
    display: none;
    align-items: center; gap: 8px;
    padding: 7px 10px; border-radius: 9px;
    background: rgba(255, 193, 7, 0.14);
    border: 1px solid rgba(255, 193, 7, 0.45);
    color: #ffca28; font-size: 12px; font-weight: 600;
  }
  .history-banner.visible { display: flex; }

  .board-wrap {
    position: relative;
    width: 100%;
    aspect-ratio: 1 / 1;
    border-radius: 10px;
    overflow: hidden;
    touch-action: none;
    background: var(--dark-sq);
  }
  .squares-grid {
    display: grid;
    grid-template-columns: repeat(8, 1fr);
    grid-template-rows: repeat(8, 1fr);
    width: 100%; height: 100%;
  }
  .sq {
    position: relative;
    width: 100%; height: 100%;
  }
  .sq.light { background: var(--light-sq); }
  .sq.dark { background: var(--dark-sq); }
  .sq.last.light { background: var(--last-light); }
  .sq.last.dark { background: var(--last-dark); }
  .sq.selected::after {
    content: "";
    position: absolute; inset: 0;
    background: rgba(255, 235, 59, 0.52);
    pointer-events: none;
  }
  .sq-check {
    position: absolute; inset: 0;
    background: rgba(127, 29, 44, 0.65);
    border: 2px solid rgba(159, 18, 57, 0.8);
    pointer-events: none;
  }
  .sq-fill {
    position: absolute; inset: 0;
    pointer-events: none;
  }
  .sq-fill.greenFill { background: rgba(28, 232, 138, 0.53); border: 2px solid rgba(15, 169, 96, 0.7); }
  .sq-fill.redFill { background: rgba(239, 68, 68, 0.50); border: 2px solid rgba(198, 40, 40, 0.7); }
  .sq-fill.blueFill { background: rgba(59, 130, 246, 0.50); border: 2px solid rgba(29, 78, 216, 0.7); }
  .sq-fill.purpleFill { background: rgba(168, 85, 247, 0.50); border: 2px solid rgba(126, 34, 206, 0.7); }

  .coord-rank, .coord-file {
    position: absolute;
    font-size: 10px; font-weight: 700; line-height: 1;
    pointer-events: none;
  }
  .coord-rank { top: 2px; left: 3px; }
  .coord-file { bottom: 2px; right: 3px; }

  .pieces-layer, .hints-layer, .overlay-svg {
    position: absolute; inset: 0;
    width: 100%; height: 100%;
    pointer-events: none;
  }
  .piece-box {
    position: absolute;
    width: 12.5%; height: 12.5%;
    padding: 0.6%;
    display: flex; align-items: center; justify-content: center;
  }
  .piece-box img {
    width: 100%; height: 100%;
    object-fit: contain;
    pointer-events: none;
  }
  .piece-box.mated img {
    transform: translate(4%, 8%) rotate(66deg);
  }
  .mate-badge {
    position: absolute; top: 2px; right: 2px;
    width: 36%; height: 36%;
    border-radius: 50%;
    background: #8E1B2B;
    border: 1.5px solid #fff;
    color: #fff;
    font-weight: 900; font-size: 11px;
    display: flex; align-items: center; justify-content: center;
    box-shadow: 0 1px 3px rgba(0,0,0,0.45);
  }
  .hint-cell {
    position: absolute;
    width: 12.5%; height: 12.5%;
    display: flex; align-items: center; justify-content: center;
  }
  .hint-dot {
    width: 30%; height: 30%;
    border-radius: 50%;
    background: rgba(0, 0, 0, 0.34);
  }
  .hint-ring {
    width: 88%; height: 88%;
    border-radius: 50%;
    border: 4px solid rgba(0, 0, 0, 0.38);
  }
  .drag-ghost {
    position: absolute;
    width: 15%; height: 15%;
    pointer-events: none;
    opacity: 0.92;
    transform: translate(-50%, -60%);
    display: none;
  }
  .drag-ghost img { width: 100%; height: 100%; object-fit: contain; }

  .panel {
    background: var(--surface);
    border-radius: 14px;
    padding: 10px;
    display: flex;
    flex-direction: column;
    gap: 10px;
  }
  .tabs {
    display: flex; gap: 6px;
  }
  .tab-btn {
    flex: 1;
    border: 1.5px solid transparent;
    background: var(--elevated);
    color: #cbd5e1;
    border-radius: 10px;
    padding: 9px 8px;
    font-size: 13px; font-weight: 600;
    cursor: pointer;
  }
  .tab-btn.active {
    background: rgba(76, 175, 80, 0.24);
    border-color: var(--accent);
    color: #fff;
  }
  .tab-btn:disabled {
    opacity: 0.4;
    cursor: not-allowed;
  }
  .row-actions {
    display: flex; align-items: center; justify-content: center;
    flex-wrap: wrap; gap: 8px;
  }
  .chip-btn {
    border: 1px solid rgba(255,255,255,0.12);
    background: var(--elevated);
    color: #e2e8f0;
    border-radius: 10px;
    padding: 7px 11px;
    font-size: 12px; font-weight: 600;
    cursor: pointer;
  }
  .chip-btn:active { transform: scale(0.97); }
  .palette {
    display: flex; align-items: center; justify-content: space-evenly;
    gap: 8px;
  }
  .swatch {
    width: 34px; height: 34px; border-radius: 50%;
    border: 2px solid rgba(255,255,255,0.25);
    cursor: pointer;
  }
  .swatch.active {
    border: 3px solid #fff;
    box-shadow: 0 0 10px rgba(255,255,255,0.45);
  }
  .tip {
    text-align: center; font-size: 11px; color: #94a3b8;
  }

  .modal-backdrop {
    position: fixed; inset: 0;
    background: rgba(0,0,0,0.65);
    display: none; align-items: center; justify-content: center;
    z-index: 99; padding: 16px;
  }
  .modal-backdrop.open { display: flex; }
  .modal-card {
    background: var(--surface);
    border-radius: 16px; padding: 16px;
    width: 100%; max-width: 320px;
    text-align: center;
  }
  .modal-title { font-size: 15px; font-weight: 700; margin-bottom: 12px; }
  .promo-grid { display: flex; justify-content: space-evenly; gap: 8px; }
  .promo-btn {
    width: 58px; height: 58px; padding: 6px;
    border-radius: 10px; border: 1px solid rgba(255,255,255,0.12);
    background: var(--elevated); cursor: pointer;
  }
  .promo-btn img { width: 100%; height: 100%; }
</style>
</head>
<body>
<div class="app">
  <div class="topbar">
    <div class="brand">♟ Chess Trainer</div>
    <div class="conn-badge">
      <span id="connDot" class="dot"></span>
      <span id="connText">Подключение...</span>
    </div>
  </div>

  <div class="status-bar">
    <span id="turnDot" class="turn-dot"></span>
    <span id="statusText" class="status-text">Ожидание доски тренера...</span>
    <span id="roleTag" style="font-size:11px;color:#94a3b8;"></span>
  </div>

  <div id="historyBanner" class="history-banner"></div>

  <div id="boardWrap" class="board-wrap">
    <div id="squaresGrid" class="squares-grid"></div>
    <div id="piecesLayer" class="pieces-layer"></div>
    <div id="hintsLayer" class="hints-layer"></div>
    <svg id="overlaySvg" class="overlay-svg" viewBox="0 0 800 800"></svg>
    <div id="dragGhost" class="drag-ghost"><img id="dragGhostImg" alt="" /></div>
  </div>

  <div class="panel">
    <div class="tabs">
      <button id="tabMove" class="tab-btn active" type="button">Ход</button>
      <button id="tabArrow" class="tab-btn" type="button">Стрелки</button>
      <button id="btnFlip" class="tab-btn" style="flex:0 0 auto;padding:9px 12px;" type="button" title="Перевернуть доску">⇅</button>
    </div>

    <div id="moveControls" class="row-actions">
      <button id="btnClearMineMove" class="chip-btn" type="button" style="display:none;">Убрать мои стрелки</button>
      <span id="moveHintText" class="tip">Нажмите на фигуру или перетащите её</span>
    </div>

    <div id="arrowControls" style="display:none;">
      <div id="colorPalette" class="palette"></div>
      <div class="row-actions" style="margin-top:8px;">
        <button id="btnClearMineArrow" class="chip-btn" type="button">Убрать мои стрелки</button>
      </div>
      <div class="tip" style="margin-top:6px;">Проведите от клетки к клетке. Для коня стрелка рисуется буквой «Г».</div>
    </div>
  </div>
</div>

<div id="promoModal" class="modal-backdrop">
  <div class="modal-card">
    <div class="modal-title">Превращение пешки</div>
    <div id="promoGrid" class="promo-grid"></div>
  </div>
</div>

<script>
(() => {
  const FILES = ['a','b','c','d','e','f','g','h'];
  const ARROW_COLORS = {
    green: '#2E9E5B',
    orange: '#E67E22',
    blue: '#2D8CFF',
    red: '#E53935',
    purple: '#8E44AD',
  };

  let state = null;
  let ws = null;
  let reconnectTimer = null;

  let orientation = 'black';
  let userFlippedManually = false;
  let lastAutoStudentSide = null;
  let toolMode = 'move'; // 'move' | 'arrow'
  let activeArrowColor = 'blue';
  let selectedSquare = null;
  let pendingPromo = null; // {from, to, side}

  // Pointer tracking
  let activePointerId = null;
  let pointerDownPos = null;
  let pointerDownSq = null;
  let hasDragged = false;
  let arrowStart = null;
  let arrowHover = null;
  let arrowVisited = [];
  let dragOrigin = null;

  const boardWrap = document.getElementById('boardWrap');
  const squaresGrid = document.getElementById('squaresGrid');
  const piecesLayer = document.getElementById('piecesLayer');
  const hintsLayer = document.getElementById('hintsLayer');
  const overlaySvg = document.getElementById('overlaySvg');
  const dragGhost = document.getElementById('dragGhost');
  const dragGhostImg = document.getElementById('dragGhostImg');

  const connDot = document.getElementById('connDot');
  const connText = document.getElementById('connText');
  const turnDot = document.getElementById('turnDot');
  const statusText = document.getElementById('statusText');
  const roleTag = document.getElementById('roleTag');
  const historyBanner = document.getElementById('historyBanner');

  const tabMove = document.getElementById('tabMove');
  const tabArrow = document.getElementById('tabArrow');
  const btnFlip = document.getElementById('btnFlip');
  const moveControls = document.getElementById('moveControls');
  const arrowControls = document.getElementById('arrowControls');
  const colorPalette = document.getElementById('colorPalette');
  const btnClearMineMove = document.getElementById('btnClearMineMove');
  const btnClearMineArrow = document.getElementById('btnClearMineArrow');
  const moveHintText = document.getElementById('moveHintText');
  const promoModal = document.getElementById('promoModal');
  const promoGrid = document.getElementById('promoGrid');

  // Build arrow color swatches
  Object.entries(ARROW_COLORS).forEach(([key, hex]) => {
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'swatch' + (key === activeArrowColor ? ' active' : '');
    btn.style.background = hex;
    btn.dataset.color = key;
    btn.addEventListener('click', () => {
      activeArrowColor = key;
      updatePaletteUI();
    });
    colorPalette.appendChild(btn);
  });

  function updatePaletteUI() {
    colorPalette.querySelectorAll('.swatch').forEach(el => {
      el.classList.toggle('active', el.dataset.color === activeArrowColor);
    });
  }

  tabMove.addEventListener('click', () => {
    toolMode = 'move';
    selectedSquare = null;
    updateToolUI();
    render();
  });

  tabArrow.addEventListener('click', () => {
    if (!state || !state.studentArrowsEnabled) return;
    toolMode = 'arrow';
    selectedSquare = null;
    updateToolUI();
    render();
  });

  btnFlip.addEventListener('click', () => {
    orientation = orientation === 'white' ? 'black' : 'white';
    userFlippedManually = true;
    render();
  });

  function clearMyArrows() {
    send({ type: 'clear_student_arrows' });
  }
  btnClearMineMove.addEventListener('click', clearMyArrows);
  btnClearMineArrow.addEventListener('click', clearMyArrows);

  function updateToolUI() {
    const arrowsAllowed = state ? !!state.studentArrowsEnabled : false;
    if (!arrowsAllowed && toolMode === 'arrow') {
      toolMode = 'move';
    }
    tabArrow.disabled = !arrowsAllowed;
    tabArrow.textContent = arrowsAllowed ? 'Стрелки' : 'Стрелки 🔒';
    tabMove.classList.toggle('active', toolMode === 'move');
    tabArrow.classList.toggle('active', toolMode === 'arrow');
    moveControls.style.display = toolMode === 'move' ? 'flex' : 'none';
    arrowControls.style.display = toolMode === 'arrow' ? 'block' : 'none';

    const hasStudentArrows = state && state.annotations &&
      (state.annotations.arrows || []).some(a => a.author === 'student');
    btnClearMineMove.style.display = hasStudentArrows ? 'inline-block' : 'none';
  }

  function connect() {
    if (reconnectTimer) { clearTimeout(reconnectTimer); reconnectTimer = null; }
    const proto = location.protocol === 'https:' ? 'wss:' : 'ws:';
    const url = `${proto}//${location.host}/ws`;
    connDot.className = 'dot';
    connText.textContent = 'Подключение...';

    try {
      ws = new WebSocket(url);
    } catch (_) {
      scheduleReconnect();
      return;
    }

    ws.onopen = () => {
      connDot.className = 'dot ok';
      connText.textContent = 'Подключено';
    };

    ws.onmessage = (evt) => {
      try {
        const msg = JSON.parse(evt.data);
        if (msg.type === 'state') {
          applyState(msg);
        }
      } catch (_) {}
    };

    ws.onclose = () => {
      connDot.className = 'dot err';
      connText.textContent = 'Переподключение...';
      scheduleReconnect();
    };

    ws.onerror = () => {
      try { ws.close(); } catch (_) {}
    };
  }

  function scheduleReconnect() {
    if (!reconnectTimer) {
      reconnectTimer = setTimeout(connect, 2000);
    }
  }

  function send(obj) {
    if (ws && ws.readyState === WebSocket.OPEN) {
      ws.send(JSON.stringify(obj));
    }
  }

  function applyState(next) {
    state = next;
    selectedSquare = null;

    if (next.studentSide !== lastAutoStudentSide) {
      lastAutoStudentSide = next.studentSide;
      if (!userFlippedManually) {
        orientation = next.studentSide === 'white' ? 'white' : 'black';
      }
    }

    updateToolUI();
    render();
  }

  // FEN board parser -> { e2: 'wP', ... }
  function parseBoardFen(boardFen) {
    const map = {};
    if (!boardFen) return map;
    const ranks = boardFen.split('/');
    for (let r = 0; r < 8; r++) {
      const rankNum = 8 - r;
      let f = 0;
      for (const ch of (ranks[r] || '')) {
        if (ch >= '1' && ch <= '8') {
          f += parseInt(ch, 10);
        } else {
          const isWhite = ch === ch.toUpperCase();
          const code = (isWhite ? 'w' : 'b') + ch.toUpperCase();
          map[FILES[f] + rankNum] = code;
          f++;
        }
      }
    }
    return map;
  }

  function sqToCoords(sq) {
    return { f: sq.charCodeAt(0) - 97, r: parseInt(sq[1], 10) - 1 };
  }

  function coordsToSq(f, r) {
    return FILES[f] + (r + 1);
  }

  function sqToVisual(sq) {
    const { f, r } = sqToCoords(sq);
    const col = orientation === 'white' ? f : 7 - f;
    const row = orientation === 'white' ? 7 - r : r;
    return { col, row };
  }

  function sqCenter800(sq) {
    const { col, row } = sqToVisual(sq);
    return { x: (col + 0.5) * 100, y: (row + 0.5) * 100 };
  }

  function canStudentMovePiece(pieceCode) {
    if (!state || !pieceCode) return false;
    if (state.isViewingHistory) return false;
    const side = pieceCode[0] === 'w' ? 'white' : 'black';
    if (state.studentSide === 'both') return true;
    return state.studentSide === side;
  }

  function legalDestsFor(sq) {
    if (!state || !state.legalMoves || state.isViewingHistory) return [];
    const board = parseBoardFen(state.snapshot.boardFen);
    if (!canStudentMovePiece(board[sq])) return [];
    return state.legalMoves[sq] || [];
  }

  function detectKnightElbow(from, to) {
    const a = sqToCoords(from);
    const b = sqToCoords(to);
    const df = Math.abs(b.f - a.f);
    const dr = Math.abs(b.r - a.r);
    if (!((df === 1 && dr === 2) || (df === 2 && dr === 1))) return null;

    const vertCorner = coordsToSq(a.f, b.r);
    const horizCorner = coordsToSq(b.f, a.r);

    for (let i = arrowVisited.length - 1; i >= 0; i--) {
      if (arrowVisited[i] === vertCorner) return vertCorner;
      if (arrowVisited[i] === horizCorner) return horizCorner;
    }
    for (const sq of arrowVisited) {
      if (sq === from || sq === to) continue;
      const c = sqToCoords(sq);
      if (c.f === a.f && c.r !== a.r) return vertCorner;
      if (c.r === a.r && c.f !== a.f) return horizCorner;
    }
    return dr > df ? vertCorner : horizCorner;
  }

  function resolveArrowElbow(arrow) {
    const a = sqToCoords(arrow.from);
    const b = sqToCoords(arrow.to);
    const df = Math.abs(b.f - a.f);
    const dr = Math.abs(b.r - a.r);
    const isKnight = (df === 1 && dr === 2) || (df === 2 && dr === 1);
    if (!isKnight) return arrow.via || null;
    if (arrow.via) return arrow.via;
    return dr > df ? coordsToSq(a.f, b.r) : coordsToSq(b.f, a.r);
  }

  function render() {
    if (!state) return;
    const snap = state.snapshot;
    const board = parseBoardFen(snap.boardFen);
    const marks = (state.annotations && state.annotations.marks) || {};
    const packParam = encodeURIComponent(state.piecePackId || 'classic');

    // Status bar
    turnDot.style.background = snap.turn === 'white' ? '#fff' : '#222';
    const sideLabel = snap.turn === 'white' ? 'ход белых' : 'ход чёрных';
    if (snap.isCheckmate) {
      const winner = snap.turn === 'white' ? 'Чёрные' : 'Белые';
      statusText.innerHTML = `<span class="kw-mate">Мат!</span> Победили ${winner}`;
    } else if (snap.isStalemate) {
      statusText.innerHTML = `<span class="kw-stale">Пат</span> — ничья`;
    } else if (snap.isCheck) {
      statusText.innerHTML = `<span class="kw-check">Шах</span> — ${sideLabel}`;
    } else if (state.mode === 'practice' && Object.keys(board).length === 0) {
      statusText.textContent = 'Практика: тренер расставляет фигуры...';
    } else {
      statusText.textContent = snap.turn === 'white' ? 'Ход белых' : 'Ход чёрных';
    }

    roleTag.textContent = state.studentSide === 'white'
      ? 'Вы: Белые'
      : state.studentSide === 'black'
        ? 'Вы: Чёрные'
        : 'Практика';

    if (state.isViewingHistory) {
      historyBanner.textContent = `Тренер показывает ход ${state.viewIndex} из ${state.totalSteps - 1}`;
      historyBanner.classList.add('visible');
    } else {
      historyBanner.classList.remove('visible');
    }

    // Move hint text
    if (state.isViewingHistory) {
      moveHintText.textContent = 'Идёт разбор прошлого хода тренером';
    } else if (state.studentSide !== 'both' && snap.turn !== state.studentSide) {
      moveHintText.textContent = 'Сейчас ход тренера';
    } else {
      moveHintText.textContent = 'Ваш ход — нажмите или перетащите фигуру';
    }

    // 1. Squares + fills + check tint
    squaresGrid.innerHTML = '';
    for (let row = 0; row < 8; row++) {
      for (let col = 0; col < 8; col++) {
        const f = orientation === 'white' ? col : 7 - col;
        const r = orientation === 'white' ? 7 - row : row;
        const sq = coordsToSq(f, r);
        const isLight = (f + r) % 2 === 1;
        const isLast = sq === snap.lastFrom || sq === snap.lastTo;
        const isChecked = snap.isCheck && snap.checkedKing === sq;

        const el = document.createElement('div');
        el.className = `sq ${isLight ? 'light' : 'dark'}${isLast ? ' last' : ''}${sq === selectedSquare ? ' selected' : ''}`;

        if (isChecked) {
          const chk = document.createElement('div');
          chk.className = 'sq-check';
          el.appendChild(chk);
        }

        const mark = marks[sq];
        if (mark && mark.fill) {
          const fill = document.createElement('div');
          fill.className = `sq-fill ${mark.fill}`;
          el.appendChild(fill);
        }

        const coordColor = isChecked ? 'rgba(255,255,255,0.75)' : (isLight ? '#769656' : '#EEEED2');
        if (col === 0) {
          const cr = document.createElement('span');
          cr.className = 'coord-rank';
          cr.style.color = coordColor;
          cr.textContent = String(r + 1);
          el.appendChild(cr);
        }
        if (row === 7) {
          const cf = document.createElement('span');
          cf.className = 'coord-file';
          cf.style.color = coordColor;
          cf.textContent = FILES[f];
          el.appendChild(cf);
        }

        squaresGrid.appendChild(el);
      }
    }

    // 2. Pieces
    piecesLayer.innerHTML = '';
    const matedKingSq = snap.isCheckmate ? snap.checkedKing : null;
    for (const [sq, code] of Object.entries(board)) {
      if (sq === dragOrigin) continue;
      const { col, row } = sqToVisual(sq);
      const box = document.createElement('div');
      box.className = 'piece-box' + (sq === matedKingSq ? ' mated' : '');
      box.style.left = `${col * 12.5}%`;
      box.style.top = `${row * 12.5}%`;

      const img = document.createElement('img');
      img.src = `/pieces/${code}.svg?pack=${packParam}`;
      img.alt = code;
      box.appendChild(img);

      if (sq === matedKingSq) {
        const badge = document.createElement('div');
        badge.className = 'mate-badge';
        badge.textContent = '#';
        box.appendChild(badge);
      }
      piecesLayer.appendChild(box);
    }

    // 3. Legal move hints
    hintsLayer.innerHTML = '';
    if (state.showLegalMoveHints && selectedSquare && toolMode === 'move') {
      const dests = legalDestsFor(selectedSquare);
      for (const dest of dests) {
        const { col, row } = sqToVisual(dest);
        const cell = document.createElement('div');
        cell.className = 'hint-cell';
        cell.style.left = `${col * 12.5}%`;
        cell.style.top = `${row * 12.5}%`;
        const marker = document.createElement('div');
        marker.className = board[dest] ? 'hint-ring' : 'hint-dot';
        cell.appendChild(marker);
        hintsLayer.appendChild(cell);
      }
    }

    // 4. Overlay SVG (×, ○, and unified arrows with solid thin black borders)
    renderOverlaySvg(marks);
  }

  function renderOverlaySvg(marks) {
    let svgParts = [];

    // Marks: dark-gray × and ○
    for (const [sq, mark] of Object.entries(marks)) {
      if (!mark || !mark.symbol) continue;
      const { col, row } = sqToVisual(sq);
      const x = col * 100;
      const y = row * 100;
      if (mark.symbol === 'cross') {
        const d = `M ${x+22} ${y+22} L ${x+78} ${y+78} M ${x+78} ${y+22} L ${x+22} ${y+78}`;
        svgParts.push(`<path d="${d}" stroke="rgba(255,255,255,0.55)" stroke-width="15" stroke-linecap="round" fill="none"/>`);
        svgParts.push(`<path d="${d}" stroke="rgba(58,63,71,0.90)" stroke-width="10.5" stroke-linecap="round" fill="none"/>`);
      } else if (mark.symbol === 'circle') {
        svgParts.push(`<circle cx="${x+50}" cy="${y+50}" r="34" stroke="rgba(255,255,255,0.55)" stroke-width="14" fill="none"/>`);
        svgParts.push(`<circle cx="${x+50}" cy="${y+50}" r="34" stroke="rgba(58,63,71,0.90)" stroke-width="9.5" fill="none"/>`);
      }
    }

    const arrows = (state && state.annotations && state.annotations.arrows) ? [...state.annotations.arrows] : [];
    const preview = (arrowStart && arrowHover && arrowStart !== arrowHover)
      ? { from: arrowStart, to: arrowHover, color: activeArrowColor, via: detectKnightElbow(arrowStart, arrowHover), _preview: true }
      : null;
    if (preview) arrows.push(preview);

    arrows.forEach((arrow, idx) => {
      const hex = ARROW_COLORS[arrow.color] || ARROW_COLORS.green;
      const opacity = arrow._preview ? 0.62 : 0.90;
      const borderAlpha = arrow._preview ? 0.72 : 1.0;
      const elbow = resolveArrowElbow(arrow);
      let d = '';
      if (elbow) {
        d = buildLArrowPath(arrow.from, elbow, arrow.to);
      } else {
        const shift = computeLateralOffset(arrow, idx, arrows);
        d = buildStraightArrowPath(arrow.from, arrow.to, shift);
      }
      if (d) {
        svgParts.push(
          `<path d="${d}" fill="${hex}" fill-opacity="${opacity}" stroke="#0A0A0A" stroke-opacity="${borderAlpha}" stroke-width="3.2" stroke-linejoin="round" stroke-linecap="round"/>`
        );
      }
    });

    overlaySvg.innerHTML = svgParts.join('');
  }

  function computeLateralOffset(arrow, idx, list) {
    const hasOpp = list.some(o => !resolveArrowElbow(o) && o.from === arrow.to && o.to === arrow.from);
    if (hasOpp) return 13;

    const a1 = sqToCoords(arrow.from), a2 = sqToCoords(arrow.to);
    const dx1 = a2.f - a1.f, dy1 = a2.r - a1.r;
    let order = 0;
    for (let j = 0; j < idx; j++) {
      const o = list[j];
      if (resolveArrowElbow(o)) continue;
      const b1 = sqToCoords(o.from), b2 = sqToCoords(o.to);
      const dx2 = b2.f - b1.f, dy2 = b2.r - b1.r;
      if (dx1 * dy2 - dy1 * dx2 !== 0) continue;
      const rx = b1.f - a1.f, ry = b1.r - a1.r;
      if (dx1 * ry - dy1 * rx !== 0) continue;
      const overlap = dx1 !== 0
        ? Math.min(a1.f, a2.f) < Math.max(b1.f, b2.f) && Math.min(b1.f, b2.f) < Math.max(a1.f, a2.f)
        : Math.min(a1.r, a2.r) < Math.max(b1.r, b2.r) && Math.min(b1.r, b2.r) < Math.max(a1.r, a2.r);
      if (overlap) order++;
    }
    if (order > 0) {
      const sign = order % 2 === 1 ? 1 : -1;
      const tier = Math.floor((order + 1) / 2);
      return sign * 15 * tier;
    }
    return 0;
  }

  function buildStraightArrowPath(fromSq, toSq, lateralShift) {
    const p0 = sqCenter800(fromSq), p1 = sqCenter800(toSq);
    const dx = p1.x - p0.x, dy = p1.y - p0.y;
    const len = Math.hypot(dx, dy);
    if (len < 1) return '';
    const ux = dx / len, uy = dy / len;
    const px = -uy, py = ux;

    const sx = p0.x + ux * 16 + px * lateralShift;
    const sy = p0.y + uy * 16 + py * lateralShift;
    const tx = p1.x - ux * 10 + px * lateralShift;
    const ty = p1.y - uy * 10 + py * lateralShift;

    const headLen = 36, headHW = 24, shaftHW = 9.5;
    const ex = tx - ux * headLen, ey = ty - uy * headLen;

    return [
      `M ${(sx + px*shaftHW).toFixed(1)} ${(sy + py*shaftHW).toFixed(1)}`,
      `L ${(ex + px*shaftHW).toFixed(1)} ${(ey + py*shaftHW).toFixed(1)}`,
      `L ${(ex + px*headHW).toFixed(1)} ${(ey + py*headHW).toFixed(1)}`,
      `L ${tx.toFixed(1)} ${ty.toFixed(1)}`,
      `L ${(ex - px*headHW).toFixed(1)} ${(ey - py*headHW).toFixed(1)}`,
      `L ${(ex - px*shaftHW).toFixed(1)} ${(ey - py*shaftHW).toFixed(1)}`,
      `L ${(sx - px*shaftHW).toFixed(1)} ${(sy - py*shaftHW).toFixed(1)}`,
      'Z'
    ].join(' ');
  }

  function buildLArrowPath(fromSq, elbowSq, toSq) {
    const p0 = sqCenter800(fromSq), c = sqCenter800(elbowSq), p2 = sqCenter800(toSq);
    const s1x = c.x - p0.x, s1y = c.y - p0.y, l1 = Math.hypot(s1x, s1y);
    const s2x = p2.x - c.x, s2y = p2.y - c.y, l2 = Math.hypot(s2x, s2y);
    if (l1 < 1 || l2 < 1) return '';
    const d1x = s1x / l1, d1y = s1y / l1;
    const d2x = s2x / l2, d2y = s2y / l2;
    const p1x = -d1y, p1y = d1x;
    const p2x = -d2y, p2y = d2x;

    const sx = p0.x + d1x * 16, sy = p0.y + d1y * 16;
    const tx = p2.x - d2x * 10, ty = p2.y - d2y * 10;
    const headLen = 36, headHW = 24, hw = 9.5;
    const hbx = tx - d2x * headLen, hby = ty - d2y * headLen;

    const ipx = c.x + p1x*hw + p2x*hw, ipy = c.y + p1y*hw + p2y*hw;
    const imx = c.x - p1x*hw - p2x*hw, imy = c.y - p1y*hw - p2y*hw;
    const plusOuter = (p2x * d1x + p2y * d1y) > 0;

    const spx = sx + p1x*hw, spy = sy + p1y*hw;
    const smx = sx - p1x*hw, smy = sy - p1y*hw;
    const hpx = hbx + p2x*hw, hpy = hby + p2y*hw;
    const hmx = hbx - p2x*hw, hmy = hby - p2y*hw;

    const rPlus = Math.min(plusOuter ? 24 : 8, Math.hypot(ipx-spx, ipy-spy)*0.45, Math.hypot(hpx-ipx, hpy-ipy)*0.45);
    const rMinus = Math.min(plusOuter ? 8 : 24, Math.hypot(imx-smx, imy-smy)*0.45, Math.hypot(hmx-imx, hmy-imy)*0.45);

    return [
      `M ${spx.toFixed(1)} ${spy.toFixed(1)}`,
      `L ${(ipx - d1x*rPlus).toFixed(1)} ${(ipy - d1y*rPlus).toFixed(1)}`,
      `Q ${ipx.toFixed(1)} ${ipy.toFixed(1)} ${(ipx + d2x*rPlus).toFixed(1)} ${(ipy + d2y*rPlus).toFixed(1)}`,
      `L ${hpx.toFixed(1)} ${hpy.toFixed(1)}`,
      `L ${(hbx + p2x*headHW).toFixed(1)} ${(hby + p2y*headHW).toFixed(1)}`,
      `L ${tx.toFixed(1)} ${ty.toFixed(1)}`,
      `L ${(hbx - p2x*headHW).toFixed(1)} ${(hby - p2y*headHW).toFixed(1)}`,
      `L ${hmx.toFixed(1)} ${hmy.toFixed(1)}`,
      `L ${(imx + d2x*rMinus).toFixed(1)} ${(imy + d2y*rMinus).toFixed(1)}`,
      `Q ${imx.toFixed(1)} ${imy.toFixed(1)} ${(imx - d1x*rMinus).toFixed(1)} ${(imy - d1y*rMinus).toFixed(1)}`,
      `L ${smx.toFixed(1)} ${smy.toFixed(1)}`,
      'Z'
    ].join(' ');
  }

  function clientPosToSq(clientX, clientY) {
    const rect = boardWrap.getBoundingClientRect();
    const x = clientX - rect.left;
    const y = clientY - rect.top;
    if (x < 0 || y < 0 || x >= rect.width || y >= rect.height) return null;
    const col = Math.min(7, Math.max(0, Math.floor((x / rect.width) * 8)));
    const row = Math.min(7, Math.max(0, Math.floor((y / rect.height) * 8)));
    const f = orientation === 'white' ? col : 7 - col;
    const r = orientation === 'white' ? 7 - row : row;
    return coordsToSq(f, r);
  }

  function tryExecuteMove(from, to) {
    if (!state) return;
    const dests = legalDestsFor(from);
    if (!dests.includes(to)) return;

    const board = parseBoardFen(state.snapshot.boardFen);
    const code = board[from];
    const isPawn = code && code[1] === 'P';
    const isBackRank = to[1] === '8' || to[1] === '1';

    if (isPawn && isBackRank) {
      openPromotionModal(from, to, code[0]);
      return;
    }

    send({ type: 'move', from, to });
    selectedSquare = null;
  }

  function openPromotionModal(from, to, sidePrefix) {
    pendingPromo = { from, to };
    const packParam = encodeURIComponent((state && state.piecePackId) || 'classic');
    const roles = [
      { key: 'queen', code: sidePrefix + 'Q' },
      { key: 'rook', code: sidePrefix + 'R' },
      { key: 'bishop', code: sidePrefix + 'B' },
      { key: 'knight', code: sidePrefix + 'N' },
    ];
    promoGrid.innerHTML = '';
    roles.forEach(r => {
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = 'promo-btn';
      btn.innerHTML = `<img src="/pieces/${r.code}.svg?pack=${packParam}" alt="${r.key}" />`;
      btn.addEventListener('click', () => {
        promoModal.classList.remove('open');
        if (pendingPromo) {
          send({ type: 'move', from: pendingPromo.from, to: pendingPromo.to, promotion: r.key });
          pendingPromo = null;
          selectedSquare = null;
        }
      });
      promoGrid.appendChild(btn);
    });
    promoModal.classList.add('open');
  }

  promoModal.addEventListener('click', (e) => {
    if (e.target === promoModal) {
      promoModal.classList.remove('open');
      pendingPromo = null;
    }
  });

  // Pointer events on board
  boardWrap.addEventListener('pointerdown', (e) => {
    if (!state || activePointerId !== null) return;
    const sq = clientPosToSq(e.clientX, e.clientY);
    if (!sq) return;

    activePointerId = e.pointerId;
    boardWrap.setPointerCapture(e.pointerId);
    pointerDownPos = { x: e.clientX, y: e.clientY };
    pointerDownSq = sq;
    hasDragged = false;
    arrowVisited = [sq];

    if (toolMode === 'arrow' && state.studentArrowsEnabled) {
      arrowStart = sq;
      arrowHover = sq;
    }
  });

  boardWrap.addEventListener('pointermove', (e) => {
    if (e.pointerId !== activePointerId || !pointerDownPos || !state) return;
    const rect = boardWrap.getBoundingClientRect();
    const sqSize = rect.width / 8;
    const dist = Math.hypot(e.clientX - pointerDownPos.x, e.clientY - pointerDownPos.y);
    const curSq = clientPosToSq(e.clientX, e.clientY);

    if (!hasDragged && dist >= sqSize * 0.16) {
      hasDragged = true;
      if (toolMode === 'move' && pointerDownSq) {
        const board = parseBoardFen(state.snapshot.boardFen);
        const code = board[pointerDownSq];
        if (code && legalDestsFor(pointerDownSq).length > 0) {
          selectedSquare = pointerDownSq;
          dragOrigin = pointerDownSq;
          const packParam = encodeURIComponent(state.piecePackId || 'classic');
          dragGhostImg.src = `/pieces/${code}.svg?pack=${packParam}`;
          dragGhost.style.display = 'block';
          render();
        }
      }
    }

    if (toolMode === 'arrow' && arrowStart && curSq && curSq !== arrowHover) {
      arrowHover = curSq;
      if (arrowVisited[arrowVisited.length - 1] !== curSq) {
        arrowVisited.push(curSq);
      }
      renderOverlaySvg((state.annotations && state.annotations.marks) || {});
      return;
    }

    if (dragOrigin) {
      dragGhost.style.left = `${e.clientX - rect.left}px`;
      dragGhost.style.top = `${e.clientY - rect.top}px`;
    }
  });

  function finishPointer(e, cancelled) {
    if (e.pointerId !== activePointerId) return;
    const startSq = pointerDownSq;
    const wasDrag = hasDragged;
    const dropSq = cancelled ? null : clientPosToSq(e.clientX, e.clientY);
    const aStart = arrowStart;
    const aEnd = arrowHover;
    const elbow = (!cancelled && aStart && aEnd && aStart !== aEnd)
      ? detectKnightElbow(aStart, aEnd)
      : null;
    const origin = dragOrigin;

    activePointerId = null;
    pointerDownPos = null;
    pointerDownSq = null;
    hasDragged = false;
    arrowStart = null;
    arrowHover = null;
    arrowVisited = [];
    dragOrigin = null;
    dragGhost.style.display = 'none';

    if (cancelled || !state) {
      render();
      return;
    }

    if (toolMode === 'arrow') {
      if (aStart && aEnd && aStart !== aEnd && state.studentArrowsEnabled) {
        send({ type: 'arrow', from: aStart, to: aEnd, color: activeArrowColor, via: elbow });
      }
      render();
      return;
    }

    if (origin && dropSq && dropSq !== origin) {
      tryExecuteMove(origin, dropSq);
      render();
      return;
    }

    if (!wasDrag && startSq) {
      if (!selectedSquare) {
        if (legalDestsFor(startSq).length > 0) {
          selectedSquare = startSq;
        }
      } else if (selectedSquare === startSq) {
        selectedSquare = null;
      } else if (legalDestsFor(selectedSquare).includes(startSq)) {
        tryExecuteMove(selectedSquare, startSq);
      } else if (legalDestsFor(startSq).length > 0) {
        selectedSquare = startSq;
      } else {
        selectedSquare = null;
      }
    }
    render();
  }

  boardWrap.addEventListener('pointerup', (e) => finishPointer(e, false));
  boardWrap.addEventListener('pointercancel', (e) => finishPointer(e, true));

  connect();
})();
</script>
</body>
</html>''';
}

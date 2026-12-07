// Bloom Survivors touch input. The Odin side (survivors/touch.odin) polls the
// fingers on the canvas once a frame with bs_touch_poll.
//
// Each finger is reported as four floats: id, x, y, phase, with x and y in
// canvas pixels (the same space as the mouse) and phase 0 = went down this
// frame, 1 = held, 2 = lifted this frame, 3 = went down and lifted since the
// last frame (a quick tap).

addToLibrary({
  $BSTouch: {
    fingers: null,
    asked: false,

    install() {
      if (BSTouch.fingers) return;
      BSTouch.fingers = new Map();
      const canvas = Module.canvas;
      // No scrolling, pinch zoom or double-tap zoom over the game
      canvas.style.touchAction = 'none';
      document.documentElement.style.touchAction = 'none';
      document.body.style.overscrollBehavior = 'none';
      const at = (t) => {
        const r = canvas.getBoundingClientRect();
        return [(t.clientX - r.left) * canvas.width / r.width, (t.clientY - r.top) * canvas.height / r.height];
      };
      const down = (ev) => {
        for (const t of ev.changedTouches) {
          const [x, y] = at(t);
          BSTouch.fingers.set(t.identifier, { x, y, began: true, ended: false });
        }
        ev.preventDefault();
      };
      const move = (ev) => {
        for (const t of ev.changedTouches) {
          const f = BSTouch.fingers.get(t.identifier);
          if (f) [f.x, f.y] = at(t);
        }
        ev.preventDefault();
      };
      const up = (ev) => {
        for (const t of ev.changedTouches) {
          const f = BSTouch.fingers.get(t.identifier);
          if (f) {
            [f.x, f.y] = at(t);
            f.ended = true;
          }
        }
        ev.preventDefault();
        // Phones: go full screen (and sideways where allowed) on the first tap,
        // since the browser's bars leave very little room for a 16:9 game
        if (!BSTouch.asked) {
          BSTouch.asked = true;
          const root = document.documentElement;
          if (!document.fullscreenElement && root.requestFullscreen) {
            root.requestFullscreen({ navigationUI: 'hide' })
              .then(() => screen.orientation && screen.orientation.lock && screen.orientation.lock('landscape'))
              .catch(() => {});
          }
        }
      };
      canvas.addEventListener('touchstart', down, { passive: false });
      canvas.addEventListener('touchmove', move, { passive: false });
      canvas.addEventListener('touchend', up, { passive: false });
      canvas.addEventListener('touchcancel', up, { passive: false });
    },
  },

  bs_touch_poll__deps: ['$BSTouch'],
  bs_touch_poll: function (ptr, capacity) {
    BSTouch.install();
    let n = 0;
    const base = ptr >> 2;
    for (const [id, f] of BSTouch.fingers) {
      if (n >= capacity) break;
      const i = base + n * 4;
      HEAPF32[i] = id;
      HEAPF32[i + 1] = f.x;
      HEAPF32[i + 2] = f.y;
      HEAPF32[i + 3] = f.began ? (f.ended ? 3 : 0) : (f.ended ? 2 : 1);
      f.began = false;
      if (f.ended) BSTouch.fingers.delete(id);
      n++;
    }
    return n;
  },
});

// Bloom Survivors online play: WebRTC data channels between browsers.
//
// The host's browser runs the game; up to three friends connect straight to it.
// signal.php (next to index.html) is only used to swap the connection offer and
// answer under a 4-character room code. Each connection has two channels:
//   0 "rel"   reliable and ordered (lobby, chat, level-up choices)
//   1 "unrel" unordered with no retransmits (inputs and world snapshots)
// Connection changes are reported as channel 2 messages: [1] connected, [2] left.
//
// The Odin side (survivors/net.odin) polls this with bs_net_recv every frame.

addToLibrary({
  $BSNet: {
    state: null,

    reset() {
      BSNet.state = {
        role: 'none',      // 'host' | 'client'
        status: 0,         // 0 idle, 1 working, 2 ready, -1 error
        code: '',
        token: '',
        slot: 0,
        error: '',
        inbox: [],
        peers: {},         // host: slot -> { pc, rel, unrel, id }
        host: null,        // client: { pc, rel, unrel }
        polling: null,
        closed: false,
      };
    },

    async signal(body) {
      const response = await fetch('signal.php', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(body),
      });
      let json = null;
      try { json = await response.json(); } catch (e) {}
      if (!response.ok || !json || json.error) {
        throw new Error((json && json.error) || ('signalling failed (' + response.status + ')'));
      }
      return json;
    },

    fail(message) {
      const s = BSNet.state;
      if (!s || s.closed) return;
      s.status = -1;
      s.error = String(message || 'connection failed');
      console.warn('[net]', s.error);
    },

    newConnection() {
      return new RTCPeerConnection({ iceServers: [{ urls: 'stun:stun.l.google.com:19302' }] });
    },

    // Waits until the browser has found its connection candidates, so the
    // offer/answer can be sent in one go (no trickle ICE through PHP)
    gathered(pc) {
      if (pc.iceGatheringState === 'complete') return Promise.resolve();
      return new Promise((resolve) => {
        const done = () => { pc.removeEventListener('icegatheringstatechange', check); resolve(); };
        const check = () => { if (pc.iceGatheringState === 'complete') done(); };
        pc.addEventListener('icegatheringstatechange', check);
        setTimeout(done, 4000);
      });
    },

    push(peer, channel, data) {
      const s = BSNet.state;
      if (!s || s.closed) return;
      s.inbox.push({ peer, channel, data: new Uint8Array(data) });
      if (s.inbox.length > 4096) s.inbox.splice(0, s.inbox.length - 4096);
    },

    wire(channel, peer, index) {
      channel.binaryType = 'arraybuffer';
      channel.onmessage = (ev) => {
        if (ev.data instanceof ArrayBuffer) BSNet.push(peer, index, ev.data);
      };
    },

    // ---- host -------------------------------------------------------------

    async host() {
      const s = BSNet.state;
      s.role = 'host';
      s.status = 1;
      try {
        const room = await BSNet.signal({ action: 'host' });
        if (s.closed) return;
        s.code = room.code;
        s.token = room.token;
        s.status = 2;
        console.log('[net] hosting room', s.code);
        s.polling = setInterval(BSNet.hostPoll, 1200);
      } catch (e) {
        BSNet.fail(e.message);
      }
    },

    async hostPoll() {
      const s = BSNet.state;
      if (!s || s.closed || s.busy) return;
      s.busy = true;
      try {
        const reply = await BSNet.signal({ action: 'poll', code: s.code, token: s.token });
        for (const message of reply.messages) {
          if (message.data && message.data.type === 'offer') {
            await BSNet.acceptOffer(message.from, message.data.sdp);
          }
        }
      } catch (e) {
        console.warn('[net] poll failed', e.message);
      } finally {
        s.busy = false;
      }
    },

    async acceptOffer(peerId, sdp) {
      const s = BSNet.state;
      let slot = 0;
      for (let i = 1; i <= 3; i++) {
        if (!s.peers[i]) { slot = i; break; }
      }
      if (!slot) {
        await BSNet.signal({ action: 'send', code: s.code, token: s.token, to: peerId, data: { type: 'full' } });
        return;
      }
      const pc = BSNet.newConnection();
      const peer = { pc, id: peerId, rel: null, unrel: null, open: false };
      s.peers[slot] = peer;
      pc.ondatachannel = (ev) => {
        const channel = ev.channel;
        if (channel.label === 'rel') {
          peer.rel = channel;
          BSNet.wire(channel, slot, 0);
          const opened = () => {
            if (peer.open) return;
            peer.open = true;
            BSNet.push(slot, 2, [1]);
          };
          channel.onopen = opened;
          if (channel.readyState === 'open') opened();
          channel.onclose = () => BSNet.dropPeer(slot, peer);
        } else {
          peer.unrel = channel;
          BSNet.wire(channel, slot, 1);
        }
      };
      pc.onconnectionstatechange = () => {
        if (pc.connectionState === 'failed' || pc.connectionState === 'closed') BSNet.dropPeer(slot, peer);
      };
      try {
        await pc.setRemoteDescription({ type: 'offer', sdp });
        await pc.setLocalDescription(await pc.createAnswer());
        await BSNet.gathered(pc);
        await BSNet.signal({ action: 'send', code: s.code, token: s.token, to: peerId,
          data: { type: 'answer', sdp: pc.localDescription.sdp, slot } });
      } catch (e) {
        console.warn('[net] could not answer', e);
        BSNet.dropPeer(slot, peer);
      }
    },

    dropPeer(slot, peer) {
      const s = BSNet.state;
      if (!s || s.peers[slot] !== peer) return;
      delete s.peers[slot];
      try { peer.pc.close(); } catch (e) {}
      if (peer.open) BSNet.push(slot, 2, [2]);
    },

    // ---- client -----------------------------------------------------------

    async join(code) {
      const s = BSNet.state;
      s.role = 'client';
      s.status = 1;
      s.code = code;
      try {
        const ticket = await BSNet.signal({ action: 'join', code });
        if (s.closed) return;
        s.token = ticket.token;
        const pc = BSNet.newConnection();
        const host = { pc, rel: pc.createDataChannel('rel'), unrel: pc.createDataChannel('unrel', { ordered: false, maxRetransmits: 0 }) };
        s.host = host;
        BSNet.wire(host.rel, 0, 0);
        BSNet.wire(host.unrel, 0, 1);
        host.rel.onopen = () => {
          s.status = 2;
          BSNet.push(0, 2, [1]);
          // Signalling is done: the room no longer needs to hear from us
          BSNet.signal({ action: 'close', code: s.code, token: s.token }).catch(() => {});
        };
        host.rel.onclose = () => {
          if (s.status === 2) BSNet.push(0, 2, [2]);
          else BSNet.fail('could not connect to the host');
        };
        pc.onconnectionstatechange = () => {
          if (pc.connectionState === 'failed') {
            if (s.status === 2) BSNet.push(0, 2, [2]);
            else BSNet.fail('could not connect to the host (their network may block direct connections)');
          }
        };
        await pc.setLocalDescription(await pc.createOffer());
        await BSNet.gathered(pc);
        await BSNet.signal({ action: 'send', code, token: s.token, to: 'host', data: { type: 'offer', sdp: pc.localDescription.sdp } });

        // Wait for the host's answer
        const started = Date.now();
        while (!s.closed && s.status === 1) {
          if (Date.now() - started > 20000) throw new Error('the host did not answer');
          await new Promise((r) => setTimeout(r, 800));
          const reply = await BSNet.signal({ action: 'poll', code, token: s.token });
          for (const message of reply.messages) {
            const data = message.data || {};
            if (data.type === 'full') throw new Error('that game is full');
            if (data.type === 'answer' && !pc.currentRemoteDescription) {
              s.slot = data.slot | 0;
              await pc.setRemoteDescription({ type: 'answer', sdp: data.sdp });
            }
          }
          if (pc.currentRemoteDescription) break;
        }
        // Give the connection a little while to open
        const opened = Date.now();
        while (!s.closed && s.status === 1) {
          if (Date.now() - opened > 15000) throw new Error('could not connect to the host (their network may block direct connections)');
          await new Promise((r) => setTimeout(r, 200));
        }
      } catch (e) {
        BSNet.fail(e.message);
      }
    },

    leave() {
      const s = BSNet.state;
      if (!s) return;
      s.closed = true;
      if (s.polling) clearInterval(s.polling);
      for (const slot in s.peers) {
        try { s.peers[slot].pc.close(); } catch (e) {}
      }
      if (s.host) {
        try { s.host.pc.close(); } catch (e) {}
      }
      if (s.role === 'host' && s.code && s.token) {
        BSNet.signal({ action: 'close', code: s.code, token: s.token }).catch(() => {});
      }
      BSNet.reset();
    },
  },

  // ---- Odin-facing functions ----------------------------------------------

  bs_net_host__deps: ['$BSNet'],
  bs_net_host: function () {
    if (BSNet.state) BSNet.leave();
    BSNet.reset();
    BSNet.host();
  },

  bs_net_join__deps: ['$BSNet'],
  bs_net_join: function (ptr, len) {
    if (BSNet.state) BSNet.leave();
    BSNet.reset();
    const code = new TextDecoder().decode(HEAPU8.slice(ptr, ptr + len)).toUpperCase();
    BSNet.join(code);
  },

  bs_net_leave__deps: ['$BSNet'],
  bs_net_leave: function () {
    BSNet.leave();
  },

  bs_net_status__deps: ['$BSNet'],
  bs_net_status: function () {
    return BSNet.state ? BSNet.state.status : 0;
  },

  bs_net_slot__deps: ['$BSNet'],
  bs_net_slot: function () {
    return BSNet.state ? BSNet.state.slot : 0;
  },

  // Writes the 4-character room code; returns its length
  bs_net_code__deps: ['$BSNet'],
  bs_net_code: function (ptr) {
    const code = BSNet.state ? BSNet.state.code : '';
    for (let i = 0; i < code.length && i < 4; i++) HEAPU8[ptr + i] = code.charCodeAt(i);
    return Math.min(code.length, 4);
  },

  bs_net_error__deps: ['$BSNet'],
  bs_net_error: function (ptr, cap) {
    const text = new TextEncoder().encode(BSNet.state ? BSNet.state.error : '');
    const n = Math.min(text.length, cap);
    HEAPU8.set(text.subarray(0, n), ptr);
    return n;
  },

  bs_net_send__deps: ['$BSNet'],
  bs_net_send: function (peer, channel, ptr, len) {
    const s = BSNet.state;
    if (!s) return 0;
    const link = s.role === 'host' ? s.peers[peer] : s.host;
    if (!link) return 0;
    const target = channel === 0 ? link.rel : link.unrel;
    if (!target || target.readyState !== 'open') return 0;
    // Don't let unreliable snapshots pile up behind a slow connection
    if (channel === 1 && target.bufferedAmount > 256 * 1024) return 0;
    try {
      target.send(HEAPU8.slice(ptr, ptr + len));
      return 1;
    } catch (e) {
      return 0;
    }
  },

  // Copies the next message into ptr (up to cap bytes) and writes its peer and
  // channel as two i32s at meta. Returns the length, or -1 when the inbox is empty.
  bs_net_recv__deps: ['$BSNet'],
  bs_net_recv: function (ptr, cap, meta) {
    const s = BSNet.state;
    if (!s || s.inbox.length === 0) return -1;
    const message = s.inbox.shift();
    const n = Math.min(message.data.length, cap);
    HEAPU8.set(message.data.subarray(0, n), ptr);
    HEAP32[meta >> 2] = message.peer;
    HEAP32[(meta >> 2) + 1] = message.channel;
    return n;
  },

  // While online, keep the game running when the tab is in the background
  // (browsers stop requestAnimationFrame there, which would freeze everyone)
  bs_net_set_keepalive: function (on) {
    Module.keepAlive = !!on;
    if (on && !Module.keepAliveWorker && window.__keepAliveFrame) {
      const source = 'setInterval(() => postMessage(0), 16);';
      Module.keepAliveWorker = new Worker(URL.createObjectURL(new Blob([source], { type: 'text/javascript' })));
      Module.keepAliveWorker.onmessage = () => {
        if (Module.keepAlive && document.hidden) window.__keepAliveFrame();
      };
    }
  },
});

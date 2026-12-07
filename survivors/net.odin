package bloomsurvivors

import "core:math"

// =============================================================================
// Online play (web only): the host's browser runs the game, friends connect
// straight to it over WebRTC (see web/net_library.js and web/signal.php).
//
//   friend -> host  inputs (30Hz, unreliable), level-up picks (reliable)
//   host -> friend  world snapshots (20Hz, unreliable), chat, banners,
//                   achievements and level-up choices (reliable)
//
// Friends predict their own movement and smooth everything else between
// snapshots. Snapshots only carry what's near each friend.
// =============================================================================

Net_Role :: enum u8 {
    None,
    Host,
    Client,
}

MSG_WELCOME :: 1
MSG_LOBBY :: 2
MSG_START :: 3
MSG_CHAT :: 4
MSG_BANNER :: 5
MSG_UNLOCK :: 6
MSG_CHOICES :: 7
MSG_TO_LOBBY :: 8
MSG_PICK :: 20
MSG_REROLL :: 21
MSG_INPUT :: 30
MSG_SNAPSHOT :: 31

CH_RELIABLE :: 0
CH_FAST :: 1
CH_CONTROL :: 2

SNAPSHOT_TICKS :: 3
SNAPSHOT_INTERVAL : f32 : f32(SNAPSHOT_TICKS) * SIM_DT
INPUT_INTERVAL : f32 : 1.0 / 30
SNAPSHOT_BUDGET :: 15000
CULL_X : f32 : 900
CULL_Y : f32 : 560
MENU_SAFE_TIME : f32 : 8

Fx_Event :: struct {
    kind:   Fx_Kind,
    a, b:   Vector2,
    life:   f32,
    radius: f32,
    colour: Colour,
}

Number_Event :: struct {
    pos:   Vector2,
    value: int,
    crit:  bool,
}

Trail_Event :: struct {
    pos:  Vector2,
    life: f32,
    hue:  u8,
}

Input_Record :: struct {
    seq:  u16,
    move: Vector2,
}

Net :: struct {
    role:          Net_Role,
    slot:          int, // our player (the host is 0)
    status:        i32, // from JS: 0 idle, 1 working, 2 ready, -1 error
    connected:     [MAX_PLAYERS]bool, // seats taken (host: peers, client: from the lobby)
    host_left:     bool,

    // Host
    run_active:    bool,
    remote_move:   [MAX_PLAYERS]Vector2,
    last_input:    [MAX_PLAYERS]u16,
    tick_count:    int,
    sfx_mask:      u32,
    fx_events:     [96]Fx_Event,
    fx_n:          int,
    numbers:       [128]Number_Event,
    numbers_n:     int,
    trails:        [64]Trail_Event,
    trails_n:      int,
    sent_unlocks:  [64]bool,

    // Client
    in_run:        bool,
    menu_open:     bool,
    input_timer:   f32,
    input_seq:     u16,
    history:       [64]Input_Record,
    snap_age:      f32,
    got_snapshot:  bool,
    ack:           u16,
    pred:          Vector2,
    server_pos:    Vector2,
    enemy_from:    [MAX_ENEMIES]Vector2,
    enemy_to:      [MAX_ENEMIES]Vector2,
    proj_from:     [MAX_PROJECTILES]Vector2,
    proj_to:       [MAX_PROJECTILES]Vector2,
    player_from:   [MAX_PLAYERS]Vector2,
    player_to:     [MAX_PLAYERS]Vector2,
    stats_saved:   bool,

    // Join screen
    code_entry:    [4]u8,
    code_len:      int,
}

net: Net

net_buffer: [32768]u8
seen_buffer: [MAX_ENEMIES]bool

is_online :: proc() -> bool {
    return net.role != .None
}

is_host :: proc() -> bool {
    return net.role == .Host
}

is_client :: proc() -> bool {
    return net.role == .Client
}

// -----------------------------------------------------------------------------
// The JS side (web only)
// -----------------------------------------------------------------------------

when ODIN_OS == .JS {
    ONLINE_SUPPORTED :: true

    foreign import bsnet "env"

    @(default_calling_convention = "c")
    foreign bsnet {
        bs_net_host :: proc() ---
        bs_net_join :: proc(code: [^]u8, length: i32) ---
        bs_net_leave :: proc() ---
        bs_net_status :: proc() -> i32 ---
        bs_net_slot :: proc() -> i32 ---
        bs_net_code :: proc(out: [^]u8) -> i32 ---
        bs_net_error :: proc(out: [^]u8, capacity: i32) -> i32 ---
        bs_net_send :: proc(peer, channel: i32, data: [^]u8, length: i32) -> i32 ---
        bs_net_recv :: proc(out: [^]u8, capacity: i32, meta: [^]i32) -> i32 ---
        bs_net_set_keepalive :: proc(on: i32) ---
    }
} else {
    // Desktop builds are solo and local co-op only
    ONLINE_SUPPORTED :: false

    bs_net_host :: proc() {}
    bs_net_join :: proc(code: [^]u8, length: i32) {}
    bs_net_leave :: proc() {}
    bs_net_status :: proc() -> i32 {return -1}
    bs_net_slot :: proc() -> i32 {return 0}
    bs_net_code :: proc(out: [^]u8) -> i32 {return 0}
    bs_net_error :: proc(out: [^]u8, capacity: i32) -> i32 {return 0}
    bs_net_send :: proc(peer, channel: i32, data: [^]u8, length: i32) -> i32 {return 0}
    bs_net_recv :: proc(out: [^]u8, capacity: i32, meta: [^]i32) -> i32 {return -1}
    bs_net_set_keepalive :: proc(on: i32) {}
}

net_code :: proc(buf: []u8) -> string {
    n := bs_net_code(raw_data(buf))
    return string(buf[:n])
}

net_error :: proc(buf: []u8) -> string {
    n := bs_net_error(raw_data(buf), i32(len(buf)))
    return string(buf[:n])
}

// -----------------------------------------------------------------------------
// Byte packing
// -----------------------------------------------------------------------------

Writer :: struct {
    buf:  []u8,
    n:    int,
    full: bool,
}

w_u8 :: proc(w: ^Writer, v: u8) {
    if w.n >= len(w.buf) {
        w.full = true
        return
    }
    w.buf[w.n] = v
    w.n += 1
}

w_u16 :: proc(w: ^Writer, v: u16) {
    w_u8(w, u8(v))
    w_u8(w, u8(v >> 8))
}

w_i16 :: proc(w: ^Writer, v: i16) {
    w_u16(w, transmute(u16)v)
}

w_u32 :: proc(w: ^Writer, v: u32) {
    w_u16(w, u16(v))
    w_u16(w, u16(v >> 16))
}

w_f32 :: proc(w: ^Writer, v: f32) {
    w_u32(w, transmute(u32)v)
}

w_f64 :: proc(w: ^Writer, v: f64) {
    bits := transmute(u64)v
    w_u32(w, u32(bits))
    w_u32(w, u32(bits >> 32))
}

w_str :: proc(w: ^Writer, s: string) {
    n := min(len(s), 1000)
    w_u16(w, u16(n))
    for i in 0 ..< n {
        w_u8(w, s[i])
    }
}

// Positions are sent relative to the receiving player, as whole pixels
w_rel :: proc(w: ^Writer, p, origin: Vector2) {
    d := p - origin
    w_i16(w, i16(clamp(d.x, -32000, 32000)))
    w_i16(w, i16(clamp(d.y, -32000, 32000)))
}

w_patch_u16 :: proc(w: ^Writer, at: int, v: u16) {
    if at + 1 < len(w.buf) {
        w.buf[at] = u8(v)
        w.buf[at + 1] = u8(v >> 8)
    }
}

Reader :: struct {
    buf: []u8,
    n:   int,
    bad: bool,
}

r_u8 :: proc(r: ^Reader) -> u8 {
    if r.n >= len(r.buf) {
        r.bad = true
        return 0
    }
    v := r.buf[r.n]
    r.n += 1
    return v
}

r_u16 :: proc(r: ^Reader) -> u16 {
    lo := u16(r_u8(r))
    hi := u16(r_u8(r))
    return lo | hi << 8
}

r_i16 :: proc(r: ^Reader) -> i16 {
    return transmute(i16)r_u16(r)
}

r_u32 :: proc(r: ^Reader) -> u32 {
    lo := u32(r_u16(r))
    hi := u32(r_u16(r))
    return lo | hi << 16
}

r_f32 :: proc(r: ^Reader) -> f32 {
    v := transmute(f32)r_u32(r)
    return math.is_nan(v) || math.is_inf(v) ? 0 : v
}

r_f64 :: proc(r: ^Reader) -> f64 {
    lo := u64(r_u32(r))
    hi := u64(r_u32(r))
    v := transmute(f64)(lo | hi << 32)
    return math.is_nan(v) || math.is_inf(v) ? 0 : v
}

// A view into the message buffer: clone it to keep it
r_str :: proc(r: ^Reader) -> string {
    n := int(r_u16(r))
    if r.n + n > len(r.buf) {
        r.bad = true
        return ""
    }
    s := string(r.buf[r.n:r.n + n])
    r.n += n
    return s
}

r_rel :: proc(r: ^Reader, origin: Vector2) -> Vector2 {
    x := f32(r_i16(r))
    y := f32(r_i16(r))
    return origin + {x, y}
}

// -----------------------------------------------------------------------------
// Sending
// -----------------------------------------------------------------------------

send_to :: proc(peer: int, channel: int, w: ^Writer) {
    if w.full || w.n == 0 {
        return
    }
    bs_net_send(i32(peer), i32(channel), raw_data(w.buf), i32(w.n))
}

broadcast :: proc(channel: int, w: ^Writer) {
    for slot in 1 ..< MAX_PLAYERS {
        if net.connected[slot] {
            send_to(slot, channel, w)
        }
    }
}

message :: proc(buf: []u8, kind: u8) -> Writer {
    w := Writer{buf = buf}
    w_u8(&w, kind)
    return w
}

net_broadcast_chat :: proc(author: int, text: string) {
    buf: [1100]u8
    w := message(buf[:], MSG_CHAT)
    w_u8(&w, u8(i8(author)))
    w_str(&w, text)
    broadcast(CH_RELIABLE, &w)
}

net_broadcast_banner :: proc(title, text: string, colour: Colour) {
    buf: [1100]u8
    w := message(buf[:], MSG_BANNER)
    w_u8(&w, colour.r)
    w_u8(&w, colour.g)
    w_u8(&w, colour.b)
    w_u8(&w, colour.a)
    w_str(&w, title)
    w_str(&w, text)
    broadcast(CH_RELIABLE, &w)
}

net_broadcast_unlock :: proc(a: Achievement) {
    if net.sent_unlocks[int(a)] {
        return
    }
    net.sent_unlocks[int(a)] = true
    buf: [4]u8
    w := message(buf[:], MSG_UNLOCK)
    w_u8(&w, u8(a))
    broadcast(CH_RELIABLE, &w)
}

net_send_simple :: proc(peer: int, kind: u8) {
    buf: [4]u8
    w := message(buf[:], kind)
    send_to(peer, CH_RELIABLE, &w)
}

net_broadcast_lobby :: proc() {
    buf: [4]u8
    w := message(buf[:], MSG_LOBBY)
    mask: u8 = 1
    for slot in 1 ..< MAX_PLAYERS {
        if net.connected[slot] {
            mask |= 1 << u8(slot)
        }
    }
    w_u8(&w, mask)
    broadcast(CH_RELIABLE, &w)
}

net_send_choices :: proc(slot: int) {
    p := &run.players[slot]
    buf: [48]u8
    w := message(buf[:], MSG_CHOICES)
    w_u8(&w, u8(p.choice_count))
    w_u8(&w, u8(p.rerolls))
    w_u16(&w, u16(run.level))
    for i in 0 ..< p.choice_count {
        c := p.choices[i]
        w_u8(&w, u8(c.kind))
        w_u8(&w, u8(c.weapon))
        w_u8(&w, u8(c.passive))
        w_u8(&w, u8(c.special))
    }
    send_to(slot, CH_RELIABLE, &w)
}

// The host records cosmetic events so friends see them too
net_record_fx :: proc(kind: Fx_Kind, a, b: Vector2, life, radius: f32, colour: Colour) {
    if net.fx_n < len(net.fx_events) {
        net.fx_events[net.fx_n] = {kind, a, b, life, radius, colour}
        net.fx_n += 1
    }
}

net_record_number :: proc(pos: Vector2, value: int, crit: bool) {
    if net.numbers_n < len(net.numbers) {
        net.numbers[net.numbers_n] = {pos, value, crit}
        net.numbers_n += 1
    }
}

net_record_trail :: proc(pos: Vector2, life: f32, hue: u8) {
    if net.trails_n < len(net.trails) {
        net.trails[net.trails_n] = {pos, life, hue}
        net.trails_n += 1
    }
}

// Chat lines and banners from the host arrive in the message buffer; copy
// them somewhere that lasts as long as they're on screen
kept_strings: [24][256]u8
kept_next: int

keep_string :: proc(s: string) -> string {
    slot := &kept_strings[kept_next]
    kept_next = (kept_next + 1) % len(kept_strings)
    n := min(len(s), len(slot))
    copy(slot[:n], s[:n])
    return string(slot[:n])
}

// What the screen is centred on: everyone offline, your own player online
view_cam: Vector2

update_view_cam :: proc(dt: f32) {
    update_view_zoom(dt)
    target := run.cam
    if is_online() {
        me := &run.players[net.slot]
        if me.active {
            target = me.pos
        }
    }
    if !is_online() || run.time < 0.2 || length_sq(target - view_cam) > 1200 * 1200 {
        view_cam = target
    } else {
        view_cam += (target - view_cam) * min(dt * 12, 1)
    }
}

// -----------------------------------------------------------------------------
// Starting, joining and leaving
// -----------------------------------------------------------------------------

net_host_start :: proc() {
    net = {}
    net.role = .Host
    net.slot = 0
    net.status = 1
    bs_net_host()
    bs_net_set_keepalive(1)
    set_screen(.Lobby)
}

net_join_start :: proc() {
    code := net.code_entry
    net = {}
    net.role = .Client
    net.status = 1
    net.code_entry = code
    net.code_len = 4
    bs_net_join(raw_data(net.code_entry[:]), 4)
    bs_net_set_keepalive(1)
    set_screen(.Lobby)
}

net_leave :: proc() {
    bs_net_leave()
    bs_net_set_keepalive(0)
    net = {}
}

// Host: back to the lobby after a run, keeping everyone connected
net_back_to_lobby :: proc() {
    net.run_active = false
    for slot in 1 ..< MAX_PLAYERS {
        if net.connected[slot] {
            net_send_simple(slot, MSG_TO_LOBBY)
        }
    }
    set_screen(.Lobby)
}

// Host: called from run_start
net_start_run :: proc() {
    net.run_active = true
    net.tick_count = 0
    net.sent_unlocks = {}
    net.fx_n = 0
    net.numbers_n = 0
    net.trails_n = 0
    net.sfx_mask = 0
    for slot in 1 ..< MAX_PLAYERS {
        if net.connected[slot] {
            add_remote_player(slot)
            net_send_simple(slot, MSG_START)
        }
    }
}

add_remote_player :: proc(slot: int) {
    player_join(slot, -2)
    p := &run.players[slot]
    p.remote = true
    give_weapon(p, .Bloom_Aura)
    give_weapon(p, .Lens_Flare)
    net.remote_move[slot] = {}
    run.coop = true
}

// -----------------------------------------------------------------------------
// Every frame
// -----------------------------------------------------------------------------

net_update :: proc(dt: f32) {
    net.status = bs_net_status()
    meta: [2]i32
    for _ in 0 ..< 512 {
        n := bs_net_recv(raw_data(net_buffer[:]), len(net_buffer), raw_data(meta[:]))
        if n < 0 {
            break
        }
        r := Reader{buf = net_buffer[:n]}
        peer := int(meta[0])
        channel := int(meta[1])
        if is_host() {
            host_receive(peer, channel, &r)
        } else if is_client() {
            client_receive(channel, &r)
        }
        if !is_online() {
            break // we left while handling a message
        }
    }
    if is_client() {
        client_frame(dt)
    }
}

host_receive :: proc(slot, channel: int, r: ^Reader) {
    if slot < 1 || slot >= MAX_PLAYERS {
        return
    }
    if channel == CH_CONTROL {
        switch r_u8(r) {
        case 1:
            net.connected[slot] = true
            buf: [8]u8
            w := message(buf[:], MSG_WELCOME)
            w_u8(&w, u8(slot))
            send_to(slot, CH_RELIABLE, &w)
            net_broadcast_lobby()
            audio_play(.Pickup)
            if net.run_active {
                // Drop straight into the run in progress
                add_remote_player(slot)
                net_send_simple(slot, MSG_START)
                chat_post(AUTHOR_SYSTEM, PLAYER_JOIN_LINES[slot])
                unlock(.Co_Op)
            }
        case 2:
            net.connected[slot] = false
            net_broadcast_lobby()
            if net.run_active && run.players[slot].active {
                run.players[slot].active = false
                chat_post(AUTHOR_SYSTEM, PLAYER_LEAVE_LINES[slot])
            }
        }
        return
    }

    kind := r_u8(r)
    p := &run.players[slot]
    switch kind {
    case MSG_INPUT:
        seq := r_u16(r)
        mx := f32(i8(r_u8(r))) / 100
        my := f32(i8(r_u8(r))) / 100
        if r.bad {
            return
        }
        move := Vector2{mx, my}
        if length(move) > 1 {
            move = normalise(move)
        }
        if i16(seq - net.last_input[slot]) > 0 || net.last_input[slot] == 0 {
            net.last_input[slot] = seq
            net.remote_move[slot] = move
        }
    case MSG_PICK:
        index := int(r_u8(r))
        if !r.bad && net.run_active && p.active && p.menu_open && index < p.choice_count {
            apply_choice(p, p.choices[index])
            p.pending_picks -= 1
            p.menu_open = false
        }
    case MSG_REROLL:
        if net.run_active && p.active && p.menu_open && p.rerolls > 0 {
            p.rerolls -= 1
            unlock(.Reset_To_Defaults)
            roll_choices(p, false)
            net_send_choices(slot)
        }
    }
}

PLAYER_LEAVE_LINES := [MAX_PLAYERS]string{"", "Bloom Bro 2 left #bloom-survivors", "Bloom Bro 3 left #bloom-survivors", "Bloom Bro 4 left #bloom-survivors"}

// Host: after each simulation tick
net_after_tick :: proc() {
    // Level-ups don't pause an online run: each player gets their own menu
    for &p, i in run.players {
        if !p.active || p.down || p.menu_open || p.pending_picks <= 0 {
            continue
        }
        roll_choices(&p)
        p.menu_open = true
        p.menu_time = 0
        if p.remote {
            net_send_choices(i)
        } else {
            g.menu_index = 0
            audio_play(.Level_Up)
        }
    }

    net.tick_count += 1
    if net.tick_count % SNAPSHOT_TICKS != 0 {
        return
    }
    for slot in 1 ..< MAX_PLAYERS {
        if net.connected[slot] {
            send_snapshot(slot)
        }
    }
    net.fx_n = 0
    net.numbers_n = 0
    net.trails_n = 0
    net.sfx_mask = 0
}

in_cull :: proc(p, origin: Vector2) -> bool {
    d := p - origin
    return abs(d.x) < CULL_X && abs(d.y) < CULL_Y
}

send_snapshot :: proc(slot: int) {
    w := Writer{buf = net_buffer[:SNAPSHOT_BUDGET + 600]}
    origin := run.players[slot].active ? run.players[slot].pos : run.cam

    w_u8(&w, MSG_SNAPSHOT)
    w_f32(&w, run.time)
    w_u16(&w, u16(run.level))
    w_u32(&w, u32(run.xp))
    w_u32(&w, u32(run.xp_next))
    w_u32(&w, u32(run.kills))
    w_f64(&w, run.score)
    w_f32(&w, run.bloom)
    w_f32(&w, run.bloom_shown)
    w_f32(&w, run.bloom_peak)
    w_f32(&w, run.sunglasses)
    w_f32(&w, run.patch)
    w_f32(&w, run.whiteout)
    w_f32(&w, run.eclipse)
    w_f32(&w, run.end_timer)
    w_i16(&w, i16(run.boss_index))
    if run.boss_index >= 0 {
        w_f32(&w, run.enemies[run.boss_index].hp)
        w_f32(&w, run.enemies[run.boss_index].max_hp)
    }
    w_u8(&w, (run.over ? 1 : 0) | (run.won ? 2 : 0))
    w_u8(&w, u8(run.bosses_beaten))
    w_u16(&w, u16(min(run.potatoes, 65535)))
    w_u16(&w, net.last_input[slot])
    w_f32(&w, origin.x)
    w_f32(&w, origin.y)

    for p in run.players {
        w_u8(&w, p.active ? 1 : 0)
        if !p.active {
            continue
        }
        w_u8(&w, (p.down ? 1 : 0) | (p.menu_open ? 2 : 0) | (p.remote ? 4 : 0) | (p.stealth > 0 ? 8 : 0))
        w_f32(&w, p.pos.x)
        w_f32(&w, p.pos.y)
        w_f32(&w, p.facing.x)
        w_f32(&w, p.facing.y)
        w_f32(&w, p.fog.x)
        w_f32(&w, p.fog.y)
        w_f32(&w, p.train)
        w_u16(&w, transmute(u16)p.specials)
        w_u8(&w, u8(p.early))
        w_f32(&w, p.hp)
        w_f32(&w, p.max_hp)
        w_f32(&w, p.iframes)
        w_f32(&w, p.hurt_flash)
        w_f32(&w, p.down_timer)
        w_f32(&w, p.spin)
        w_f32(&w, p.nerf_timer)
        w_u8(&w, u8(p.nerfed))
        for w_level in p.weapons {
            w_u8(&w, u8(w_level))
        }
        for level in p.passives {
            w_u8(&w, u8(level))
        }
        evolved: u32
        for ev, k in p.evolved {
            if ev {
                evolved |= 1 << u32(k)
            }
        }
        w_u32(&w, evolved)
        w_u8(&w, u8(p.weapon_count))
        for k in 0 ..< MAX_WEAPON_SLOTS {
            w_u8(&w, u8(p.weapon_order[k]))
        }
        w_u8(&w, u8(p.passive_count))
        for k in 0 ..< MAX_PASSIVE_SLOTS {
            w_u8(&w, u8(p.passive_order[k]))
        }
    }

    // Enemies near this player (and always the boss, for its health bar)
    at := w.n
    w_u16(&w, 0)
    count := 0
    for e, i in run.enemies {
        if !e.alive || (!in_cull(e.pos, origin) && i != run.boss_index) {
            continue
        }
        if w.n > SNAPSHOT_BUDGET - 3000 {
            break
        }
        w_u16(&w, u16(i))
        w_u8(&w, u8(e.kind))
        status := (e.freeze > 0 ? 16 : 0) | (e.confuse > 0 ? 32 : 0) | (e.tilt > 0 ? 64 : 0) | (e.slow > 0 ? 128 : 0)
        w_u8(&w, (e.elite ? 1 : 0) | (e.flash > 0 ? 2 : 0) | u8(clamp(e.phase, 0, 3)) << 2 | u8(status))
        w_u8(&w, u8(min(e.shred, 10)))
        w_rel(&w, e.pos, origin)
        count += 1
    }
    w_patch_u16(&w, at, u16(count))

    at = w.n
    w_u16(&w, 0)
    count = 0
    for pr, i in run.projectiles {
        if !pr.alive || !in_cull(pr.pos, origin) || w.n > SNAPSHOT_BUDGET - 2000 {
            continue
        }
        w_u16(&w, u16(i))
        w_u8(&w, u8(pr.kind))
        w_u8(&w, u8(clamp(pr.life * 100, 0, 255)))
        w_u8(&w, u8(clamp(pr.radius, 0, 255)))
        w_rel(&w, pr.pos, origin)
        count += 1
    }
    w_patch_u16(&w, at, u16(count))

    at = w.n
    w_u16(&w, 0)
    count = 0
    for gem in run.gems {
        if !gem.alive || !in_cull(gem.pos, origin) || w.n > SNAPSHOT_BUDGET - 1000 {
            continue
        }
        w_u8(&w, gem.value >= 20 ? 2 : (gem.value >= 3 ? 1 : 0))
        w_rel(&w, gem.pos, origin)
        count += 1
    }
    w_patch_u16(&w, at, u16(count))

    at = w.n
    w_u16(&w, 0)
    count = 0
    for item in run.pickups {
        if !item.alive {
            continue
        }
        w_u8(&w, u8(item.kind))
        w_rel(&w, item.pos, origin)
        count += 1
    }
    w_patch_u16(&w, at, u16(count))

    at = w.n
    w_u16(&w, 0)
    count = 0
    for ev in net.fx_events[:net.fx_n] {
        if !in_cull(ev.a, origin) && !in_cull(ev.b, origin) {
            continue
        }
        w_u8(&w, u8(ev.kind))
        w_rel(&w, ev.a, origin)
        w_rel(&w, ev.b, origin)
        w_u8(&w, u8(clamp(ev.life * 50, 0, 255)))
        w_u16(&w, u16(clamp(ev.radius, 0, 65535)))
        w_u8(&w, ev.colour.r)
        w_u8(&w, ev.colour.g)
        w_u8(&w, ev.colour.b)
        w_u8(&w, ev.colour.a)
        count += 1
    }
    w_patch_u16(&w, at, u16(count))

    at = w.n
    w_u16(&w, 0)
    count = 0
    for ev in net.numbers[:net.numbers_n] {
        if !in_cull(ev.pos, origin) {
            continue
        }
        w_rel(&w, ev.pos, origin)
        w_u16(&w, u16(clamp(ev.value, 0, 65535)))
        w_u8(&w, ev.crit ? 1 : 0)
        count += 1
    }
    w_patch_u16(&w, at, u16(count))

    at = w.n
    w_u16(&w, 0)
    count = 0
    for ev in net.trails[:net.trails_n] {
        if !in_cull(ev.pos, origin) {
            continue
        }
        w_rel(&w, ev.pos, origin)
        w_u8(&w, u8(clamp(ev.life * 100, 0, 255)))
        w_u8(&w, ev.hue)
        count += 1
    }
    w_patch_u16(&w, at, u16(count))

    w_u32(&w, net.sfx_mask)
    send_to(slot, CH_FAST, &w)
}

// -----------------------------------------------------------------------------
// Client
// -----------------------------------------------------------------------------

client_receive :: proc(channel: int, r: ^Reader) {
    if channel == CH_CONTROL {
        if r_u8(r) == 2 {
            net.host_left = true
            net.in_run = false
            net.menu_open = false
            if g.screen != .Title {
                set_screen(.Lobby)
            }
        }
        return
    }
    switch r_u8(r) {
    case MSG_WELCOME:
        net.slot = clamp(int(r_u8(r)), 1, MAX_PLAYERS - 1)
    case MSG_LOBBY:
        mask := r_u8(r)
        for i in 0 ..< MAX_PLAYERS {
            net.connected[i] = mask & (1 << u8(i)) != 0
        }
    case MSG_START:
        run = {}
        grid_build()
        run.boss_index = -1
        chat_clear()
        net.in_run = true
        net.got_snapshot = false
        net.menu_open = false
        net.stats_saved = false
        net.snap_age = 0
        save.runs += 1
        save_write()
        unlock(.Lights_On)
        unlock(.Co_Op)
        set_screen(.Playing)
    case MSG_TO_LOBBY:
        net.in_run = false
        net.menu_open = false
        set_screen(.Lobby)
    case MSG_CHAT:
        author := int(i8(r_u8(r)))
        text := r_str(r)
        if !r.bad && len(text) > 0 {
            chat_post(author, keep_string(text))
        }
    case MSG_BANNER:
        colour := Colour{r_u8(r), r_u8(r), r_u8(r), r_u8(r)}
        title := r_str(r)
        text := r_str(r)
        if !r.bad {
            run.banner = {title = keep_string(title), text = keep_string(text), t = 0, colour = colour}
        }
    case MSG_UNLOCK:
        a := int(r_u8(r))
        if !r.bad && a < len(Achievement) {
            unlock(Achievement(a))
        }
    case MSG_CHOICES:
        p := &run.players[net.slot]
        count := min(int(r_u8(r)), 4)
        p.rerolls = int(r_u8(r))
        run.level = max(run.level, int(r_u16(r)))
        for i in 0 ..< count {
            kind := r_u8(r)
            weapon := r_u8(r)
            passive := r_u8(r)
            special := r_u8(r)
            if kind >= len(Choice_Kind) || weapon >= len(Weapon) || passive >= len(Passive) || special >= len(Special) {
                r.bad = true
            } else {
                p.choices[i] = {kind = Choice_Kind(kind), weapon = Weapon(weapon), passive = Passive(passive), special = Special(special)}
            }
        }
        if !r.bad {
            p.choice_count = count
            net.menu_open = true
            g.menu_index = 0
            audio_play(.Level_Up)
        }
    case MSG_SNAPSHOT:
        if net.in_run {
            decode_snapshot(r)
        }
    }
}

client_pick :: proc(index: int) {
    buf: [4]u8
    w := message(buf[:], MSG_PICK)
    w_u8(&w, u8(index))
    send_to(0, CH_RELIABLE, &w)
    net.menu_open = false
}

client_reroll :: proc() {
    net_send_simple(0, MSG_REROLL)
}

decode_snapshot :: proc(r: ^Reader) {
    run.time = r_f32(r)
    run.level = int(r_u16(r))
    run.xp = int(r_u32(r))
    run.xp_next = int(r_u32(r))
    run.kills = int(r_u32(r))
    run.score = r_f64(r)
    run.bloom = r_f32(r)
    run.bloom_shown = r_f32(r)
    run.bloom_peak = r_f32(r)
    run.sunglasses = r_f32(r)
    run.patch = r_f32(r)
    run.whiteout = r_f32(r)
    run.eclipse = r_f32(r)
    run.end_timer = r_f32(r)
    boss := int(r_i16(r))
    boss_hp, boss_max: f32
    if boss >= 0 {
        boss_hp = r_f32(r)
        boss_max = r_f32(r)
    }
    run.boss_index = boss >= 0 && boss < MAX_ENEMIES ? boss : -1
    flags := r_u8(r)
    run.over = flags & 1 != 0
    run.won = flags & 2 != 0
    run.bosses_beaten = int(r_u8(r))
    run.potatoes = int(r_u16(r))
    net.ack = r_u16(r)
    origin := Vector2{r_f32(r), r_f32(r)}

    for &p, i in run.players {
        was_active := p.active
        p.active = r_u8(r) != 0
        if !p.active {
            continue
        }
        pf := r_u8(r)
        p.down = pf & 1 != 0
        p.menu_open = pf & 2 != 0
        p.remote = pf & 4 != 0
        p.stealth = pf & 8 != 0 ? 1 : 0
        pos := Vector2{r_f32(r), r_f32(r)}
        facing := Vector2{r_f32(r), r_f32(r)}
        if i != net.slot {
            p.facing = facing
        }
        p.fog = {r_f32(r), r_f32(r)}
        p.train = r_f32(r)
        p.specials = transmute(bit_set[Special; u16])r_u16(r)
        p.early = Weapon(min(r_u8(r), u8(len(Weapon) - 1)))
        p.hp = r_f32(r)
        p.max_hp = r_f32(r)
        p.iframes = r_f32(r)
        p.hurt_flash = r_f32(r)
        p.down_timer = r_f32(r)
        p.spin = r_f32(r)
        p.nerf_timer = r_f32(r)
        p.nerfed = Weapon(min(r_u8(r), u8(len(Weapon) - 1)))
        for &level in p.weapons {
            level = min(int(r_u8(r)), MAX_LEVEL)
        }
        for &level in p.passives {
            level = min(int(r_u8(r)), MAX_LEVEL)
        }
        evolved := r_u32(r)
        for &ev, k in p.evolved {
            ev = evolved & (1 << u32(k)) != 0
        }
        p.weapon_count = min(int(r_u8(r)), MAX_WEAPON_SLOTS)
        for k in 0 ..< MAX_WEAPON_SLOTS {
            p.weapon_order[k] = Weapon(min(r_u8(r), u8(len(Weapon) - 1)))
        }
        p.passive_count = min(int(r_u8(r)), MAX_PASSIVE_SLOTS)
        for k in 0 ..< MAX_PASSIVE_SLOTS {
            p.passive_order[k] = Passive(min(r_u8(r), u8(len(Passive) - 1)))
        }

        if i == net.slot {
            net.server_pos = pos
            if !was_active || !net.got_snapshot {
                net.pred = pos
            }
        } else {
            net.player_from[i] = was_active ? p.pos : pos
            net.player_to[i] = pos
        }
    }

    // Enemies: interpolate from where they're drawn now to the new position
    seen_buffer = {}
    count := int(r_u16(r))
    for _ in 0 ..< count {
        i := int(r_u16(r))
        kind := r_u8(r)
        ef := r_u8(r)
        shred := int(r_u8(r))
        pos := r_rel(r, origin)
        if r.bad || i >= MAX_ENEMIES || kind >= len(Enemy_Kind) {
            r.bad = true
            break
        }
        e := &run.enemies[i]
        k := Enemy_Kind(kind)
        net.enemy_from[i] = e.alive && e.kind == k ? e.pos : pos
        net.enemy_to[i] = pos
        e.alive = true
        e.kind = k
        e.elite = ef & 1 != 0
        e.flash = ef & 2 != 0 ? 0.1 : 0
        e.phase = int(ef >> 2) & 3
        e.freeze = ef & 16 != 0 ? 0.1 : 0
        e.confuse = ef & 32 != 0 ? 0.1 : 0
        e.tilt = ef & 64 != 0 ? 0.1 : 0
        e.slow = ef & 128 != 0 ? 0.3 : 0
        e.shred = shred
        e.radius = ENEMY_INFO[k].radius * (e.elite ? 1.5 : 1)
        if e.pos == {} {
            e.pos = pos
        }
        seen_buffer[i] = true
    }
    if r.bad {
        return
    }
    for &e, i in run.enemies {
        if !seen_buffer[i] {
            e.alive = false
        }
    }
    if run.boss_index >= 0 {
        run.enemies[run.boss_index].hp = boss_hp
        run.enemies[run.boss_index].max_hp = max(boss_max, 1)
    }

    // Projectiles
    proj_seen: [MAX_PROJECTILES]bool
    count = int(r_u16(r))
    for _ in 0 ..< count {
        i := int(r_u16(r))
        kind := r_u8(r)
        life := f32(r_u8(r)) / 100
        radius := f32(r_u8(r))
        pos := r_rel(r, origin)
        if r.bad || i >= MAX_PROJECTILES || kind >= len(Projectile_Kind) {
            r.bad = true
            break
        }
        pr := &run.projectiles[i]
        k := Projectile_Kind(kind)
        net.proj_from[i] = pr.alive && pr.kind == k ? pr.pos : pos
        net.proj_to[i] = pos
        if !pr.alive || pr.kind != k {
            pr.pos = pos
        }
        pr.alive = true
        pr.kind = k
        pr.life = life
        pr.radius = radius
        proj_seen[i] = true
    }
    if r.bad {
        return
    }
    for &pr, i in run.projectiles {
        if !proj_seen[i] {
            pr.alive = false
        }
    }

    // Lumens (no smoothing: they barely move until they're picked up)
    for &gem in run.gems {
        gem.alive = false
    }
    count = int(r_u16(r))
    for i in 0 ..< count {
        class := r_u8(r)
        pos := r_rel(r, origin)
        if r.bad || i >= MAX_GEMS {
            break
        }
        values := [3]int{1, 3, 20}
        run.gems[i] = {alive = true, value = values[min(class, 2)], pos = pos}
    }

    for &item in run.pickups {
        item.alive = false
    }
    count = int(r_u16(r))
    for i in 0 ..< count {
        kind := r_u8(r)
        pos := r_rel(r, origin)
        if r.bad || i >= MAX_PICKUPS || kind >= len(Pickup_Kind) {
            break
        }
        run.pickups[i] = {alive = true, kind = Pickup_Kind(kind), pos = pos, t = run.time}
    }

    // One-off effects since the last snapshot
    count = int(r_u16(r))
    for _ in 0 ..< count {
        kind := r_u8(r)
        a := r_rel(r, origin)
        b := r_rel(r, origin)
        life := f32(r_u8(r)) / 50
        radius := f32(r_u16(r))
        colour := Colour{r_u8(r), r_u8(r), r_u8(r), r_u8(r)}
        if r.bad || kind >= len(Fx_Kind) {
            break
        }
        spawn_fx(Fx_Kind(kind), a, b, max(life, 0.05), radius, colour)
    }
    count = int(r_u16(r))
    for _ in 0 ..< count {
        pos := r_rel(r, origin)
        value := int(r_u16(r))
        crit := r_u8(r) != 0
        if r.bad {
            break
        }
        spawn_number(pos, value, crit)
    }
    count = int(r_u16(r))
    for _ in 0 ..< count {
        pos := r_rel(r, origin)
        life := f32(r_u8(r)) / 100
        hue := r_u8(r)
        if r.bad {
            break
        }
        add_trail_point(0, pos, max(life, 0.05), hue % 4)
    }
    sfx := r_u32(r)
    if !r.bad {
        for s in Sfx {
            if sfx & (1 << u32(s)) != 0 {
                audio_play(s, 1, rng_range(&fx_rng, 0.92, 1.1))
            }
        }
    }

    // Reconcile our own position: the server's, plus the moves it hasn't seen yet
    me := &run.players[net.slot]
    if me.active && !me.down {
        target := net.server_pos
        speed := BASE_SPEED * speed_mult(me)
        for rec in net.history {
            if rec.seq != 0 && i16(rec.seq - net.ack) > 0 {
                target += rec.move * speed * INPUT_INTERVAL
            }
        }
        if length(target - net.pred) > 240 {
            net.pred = target
        } else {
            net.pred += (target - net.pred) * 0.3
        }
    } else {
        net.pred = net.server_pos
    }

    net.snap_age = 0
    net.got_snapshot = true
}

// Every frame on a client: send input, move, and smooth everything
client_frame :: proc(dt: f32) {
    if !net.in_run {
        return
    }
    me := &run.players[net.slot]
    move := Vector2{}
    if g.screen == .Playing && !net.menu_open && me.active && !me.down {
        dummy := Player{gamepad = -1}
        move = read_move(&dummy)
    }

    net.input_timer += dt
    for net.input_timer >= INPUT_INTERVAL {
        net.input_timer -= INPUT_INTERVAL
        net.input_seq += 1
        if net.input_seq == 0 {
            net.input_seq = 1
        }
        net.history[int(net.input_seq) % len(net.history)] = {net.input_seq, move}
        buf: [8]u8
        w := message(buf[:], MSG_INPUT)
        w_u16(&w, net.input_seq)
        w_u8(&w, u8(i8(clamp(move.x * 100, -100, 100))))
        w_u8(&w, u8(i8(clamp(move.y * 100, -100, 100))))
        send_to(0, CH_FAST, &w)
    }

    if !net.got_snapshot {
        return
    }

    // Our own player is predicted locally
    if me.active && !me.down {
        net.pred += move * BASE_SPEED * speed_mult(me) * dt
        me.pos = net.pred
        if length_sq(move) > 0.01 {
            me.facing = normalise(move)
        }
    } else if me.active {
        me.pos = net.server_pos
    }

    // Everything else glides between snapshots
    net.snap_age += dt
    alpha := clamp(net.snap_age / SNAPSHOT_INTERVAL, 0, 1)
    for &e, i in run.enemies {
        if e.alive {
            e.pos = math.lerp(net.enemy_from[i], net.enemy_to[i], alpha)
        }
    }
    for &pr, i in run.projectiles {
        if pr.alive {
            pr.pos = math.lerp(net.proj_from[i], net.proj_to[i], alpha)
            pr.spin += dt * 8
        }
    }
    for &p, i in run.players {
        if p.active && i != net.slot {
            p.pos = math.lerp(net.player_from[i], net.player_to[i], alpha)
        }
        if p.active {
            p.spin += dt
        }
    }

    // Cosmetics age locally
    update_fx(dt)
    for &t in run.trail {
        if t.alive {
            t.life -= dt
            t.alive = t.life > 0
        }
    }
    run.banner.t += dt
    update_chat(dt)

    if run.over && run.end_timer > 2 && g.screen == .Playing {
        net.menu_open = false
        if !net.stats_saved {
            net.stats_saved = true
            if int(run.score) > save.high_score {
                save.high_score = int(run.score)
            }
            save.best_time = max(save.best_time, run.time)
            save.best_kills = max(save.best_kills, run.kills)
            save.best_level = max(save.best_level, run.level)
            save.total_kills += run.kills
            save_write()
        }
        set_screen(.Results)
    }
}

// The level-up menu over a live online game (it doesn't pause anything)
draw_online_level_up :: proc() {
    if run.over {
        return
    }
    if is_host() {
        p := &run.players[0]
        if !p.active || !p.menu_open {
            return
        }
        pick, reroll := draw_level_up(p, 0, 90)
        if pick >= 0 && pick < p.choice_count {
            apply_choice(p, p.choices[pick])
            p.pending_picks -= 1
            p.menu_open = false
        } else if reroll && p.rerolls > 0 {
            p.rerolls -= 1
            unlock(.Reset_To_Defaults)
            roll_choices(p, false)
            g.menu_index = 0
        }
    } else if is_client() && net.menu_open {
        p := &run.players[net.slot]
        pick, reroll := draw_level_up(p, net.slot, 90)
        if pick >= 0 && pick < p.choice_count {
            client_pick(pick)
        } else if reroll && p.rerolls > 0 {
            p.rerolls = 0 // until the host sends the new choices and the real count
            client_reroll()
        }
    }
}

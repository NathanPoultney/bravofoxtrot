package bloomsurvivors

import "core:math"

import slate "../slate/src"

// =============================================================================
// The run: fixed-size pools, stepped at a fixed 60Hz so the simulation behaves
// the same on every machine and frame rate.
// =============================================================================

SIM_DT : f32 : 1.0 / 60.0

MAX_PLAYERS :: 4
MAX_ENEMIES :: 640
MAX_PROJECTILES :: 384
MAX_GEMS :: 480
MAX_PICKUPS :: 24
MAX_FX :: 128
MAX_TRAIL :: 128
MAX_NUMBERS :: 96

PLAYER_RADIUS : f32 : 14

Player :: struct {
    active:        bool,
    down:          bool, // knocked out in co-op, back up after a while
    down_timer:    f32,
    gamepad:       i32, // P1 is keyboard + gamepad 0
    pos:           Vector2,
    move:          Vector2,
    facing:        Vector2,
    hp:            f32,
    max_hp:        f32,
    iframes:       f32,
    hurt_flash:    f32,
    weapons:       [Weapon]int, // 0 = not owned
    passives:      [Passive]int,
    evolved:       [Weapon]bool,
    weapon_order:  [MAX_WEAPON_SLOTS]Weapon,
    weapon_count:  int,
    passive_order: [MAX_PASSIVE_SLOTS]Passive,
    passive_count: int,
    cooldown:      [Weapon]f32,
    spin:          f32,
    trail_timer:   f32,
    nerfed:        Weapon,
    nerf_timer:    f32,

    // Level-up menu (each player has their own; online it doesn't pause)
    choices:       [4]Choice,
    choice_count:  int,
    rerolls:       int,
    pending_picks: int,
    menu_open:     bool,
    menu_time:     f32,
    remote:        bool, // online: steered by a friend's browser

    // Newer cards
    specials:      bit_set[Special; u16],
    early:         Weapon, // the Early Access weapon
    short_picks:   int, // Pre-Order Bonus: level-ups with only 2 cards
    season_timer:  f32,
    precompile:    f32, // Shader Precompile boost time left
    party:         f32, // Party Chat boost time left
    counter_timer: f32, // Input Lag: counter-pulse pending
    counter_cd:    f32,
    still:         f32, // Lurker Mode: time standing still
    stealth:       f32,
    stealth_cd:    f32,
    hype:          f32, // Hype Train: recent kills
    train:         f32, // Hype Train: angle
    fog:           Vector2, // Volumetric Fog: the cloud's centre
    grudge:        int, // Well, Actually: who hurt you last (-1 = nobody)
    grudge_t:      f32,
    echo:          [16]Echo, // DLSS Frame Generation: recent hits
    echo_n:        int,
    aftershocks:   int, // Earthquake Mode
    aftershock_t:  f32,
}

Echo :: struct {
    pos:    Vector2,
    amount: f32,
}

Enemy :: struct {
    alive:  bool,
    elite:  bool,
    kind:   Enemy_Kind,
    pos:    Vector2,
    knock:  Vector2,
    hp:     f32,
    max_hp: f32,
    speed:  f32,
    radius: f32,
    damage: f32,
    xp:     int,
    flash:  f32,
    timer:  f32,
    phase:  int,
    aim:    Vector2,
    hit_cd: [Weapon]f32,
    // Status effects from the newer weapons
    slow:    f32, // fraction of speed lost
    slow_t:  f32,
    freeze:  f32,
    confuse: f32,
    tilt:    f32, // Tilt-Shift: shrunk
    shred:   int, // Anti-Aliasing: armour stripped, +8% damage taken each
}

Projectile_Kind :: enum u8 {
    Flare,
    Grain,
    Letter, // hostile: a cease and desist
    Shard,  // Tessellation
    Halo,   // Ambient Occlusion
    Leak,   // The Leak
    Static, // Analog Horror
}

Projectile :: struct {
    alive:  bool,
    kind:   Projectile_Kind,
    owner:  i8,
    pos:    Vector2,
    vel:    Vector2,
    radius: f32,
    damage: f32,
    life:   f32,
    pierce: int,
    spin:   f32,
    hits:   [8]i32,
    hit_n:  int,
    source: Weapon,
    gen:    int, // Tessellation: how many times it has split
}

Gem :: struct {
    alive:    bool,
    pulled:   bool,
    value:    int,
    pos:      Vector2,
    vel:      Vector2,
}

Pickup_Kind :: enum u8 {
    Energy_Drink,
    Magnet,
    Sunglasses,
    GPU_Drop,
}

Pickup :: struct {
    alive: bool,
    kind:  Pickup_Kind,
    pos:   Vector2,
    t:     f32,
}

Fx_Kind :: enum u8 {
    Ring,
    Beam,
    Burst,
    Spark,
    Warning, // boss charge telegraph
}

Fx :: struct {
    alive:  bool,
    kind:   Fx_Kind,
    a, b:   Vector2,
    t:      f32,
    life:   f32,
    radius: f32,
    colour: Colour,
}

Trail :: struct {
    alive:  bool,
    owner:  i8,
    pos:    Vector2,
    life:   f32,
    max:    f32,
    tick:   f32,
    damage: f32,
    hue:    u8, // 0 motion blur, 1-3 red/green/blue (RGB Gaming)
    freeze: bool, // Cinematic 24fps
}

Number :: struct {
    alive: bool,
    crit:  bool,
    pos:   Vector2,
    value: int,
    t:     f32,
}

Choice_Kind :: enum u8 {
    Weapon,
    Passive,
    Heal,
    Bloom,
    Special,
}

Choice :: struct {
    kind:    Choice_Kind,
    weapon:  Weapon,
    passive: Passive,
    special: Special,
}

Banner :: struct {
    title: string,
    text:  string,
    t:     f32,
    colour: Colour,
}

Run :: struct {
    rng:            Rng,
    time:           f32,
    accumulator:    f32,
    over:           bool,
    won:            bool,
    end_timer:      f32,

    players:        [MAX_PLAYERS]Player,
    enemies:        [MAX_ENEMIES]Enemy,
    enemy_count:    int,
    projectiles:    [MAX_PROJECTILES]Projectile,
    gems:           [MAX_GEMS]Gem,
    gem_count:      int,
    pickups:        [MAX_PICKUPS]Pickup,
    fx:             [MAX_FX]Fx,
    trail:          [MAX_TRAIL]Trail,
    numbers:        [MAX_NUMBERS]Number,

    cam:            Vector2,
    shake:          f32,

    level:          int,
    xp:             int,
    xp_next:        int,
    pending_levels: int,
    choosing:       int, // which player is picking (offline)

    kills:          int,
    score:          f64,
    bloom:          f32, // earned by levelling
    bloom_shown:    f32, // what's on screen right now, eased
    bloom_peak:     f32,
    sunglasses:     f32,
    patch:          f32,
    whiteout:       f32,
    whiteout_timer: f32,

    spawn_timer:    f32,
    elite_timer:    f32,
    boss_spawned:   [3]bool,
    boss_index:     int, // enemy slot of the live boss, -1 if none
    eclipse:        f32, // darkness while The Eclipse is up

    banner:         Banner,
    banter_timer:   f32,
    hits_taken:     int,
    lurkers:        int,
    potatoes:       int,
    perf_kills:     int,
    bosses_beaten:  int,
    coop:           bool,
    bloom_bonus:    f32, // Uncap Bloom
    perf_mode:      bool, // Performance Mode: bloom held at Low
}

run: Run

// =============================================================================
// Spatial grid for enemies (rebuilt every tick, no allocation)
// =============================================================================

GRID_CELL : f32 : 64
GRID_BUCKETS :: 4096

grid_head: [GRID_BUCKETS]i32
grid_next: [MAX_ENEMIES]i32
grid_cell: [MAX_ENEMIES][2]i32
query_buffer: [MAX_ENEMIES]i32

grid_bucket :: proc(cx, cy: i32) -> int {
    h := u32(cx) * 73856093 ~ u32(cy) * 19349663
    return int(h % GRID_BUCKETS)
}

grid_build :: proc() {
    for i in 0 ..< GRID_BUCKETS {
        grid_head[i] = -1
    }
    for &e, i in run.enemies {
        if !e.alive {
            continue
        }
        cx := i32(math.floor(e.pos.x / GRID_CELL))
        cy := i32(math.floor(e.pos.y / GRID_CELL))
        grid_cell[i] = {cx, cy}
        b := grid_bucket(cx, cy)
        grid_next[i] = grid_head[b]
        grid_head[b] = i32(i)
    }
}

// Enemies whose bodies touch a circle. The result lives in a shared buffer, so
// use it before calling query_circle again.
query_circle :: proc(centre: Vector2, radius: f32) -> []i32 {
    reach := radius + 64 // the biggest enemy radius
    x0 := i32(math.floor((centre.x - reach) / GRID_CELL))
    x1 := i32(math.floor((centre.x + reach) / GRID_CELL))
    y0 := i32(math.floor((centre.y - reach) / GRID_CELL))
    y1 := i32(math.floor((centre.y + reach) / GRID_CELL))
    n := 0
    for cy in y0 ..= y1 {
        for cx in x0 ..= x1 {
            i := grid_head[grid_bucket(cx, cy)]
            for i >= 0 {
                if grid_cell[i] == {cx, cy} {
                    e := &run.enemies[i]
                    r := radius + e.radius
                    if e.alive && length_sq(e.pos - centre) <= r * r {
                        query_buffer[n] = i
                        n += 1
                    }
                }
                i = grid_next[i]
            }
        }
    }
    return query_buffer[:n]
}

nearest_enemy :: proc(from: Vector2, max_range: f32, skip: []i32 = nil) -> int {
    best := -1
    best_d := max_range * max_range
    outer: for i in query_circle(from, max_range) {
        for s in skip {
            if s == i {
                continue outer
            }
        }
        d := length_sq(run.enemies[i].pos - from)
        if d < best_d {
            best_d = d
            best = int(i)
        }
    }
    return best
}

// =============================================================================
// Starting and stepping a run
// =============================================================================

run_start :: proc() {
    seed := u32(slate.get_time() * 1000) ~ 0x5bd1e995
    run = {}
    grid_build() // empty the grid so nothing queries stale links
    rng_seed(&run.rng, seed)
    run.level = 1
    run.xp_next = xp_for_level(1)
    run.boss_index = -1
    run.banter_timer = 12
    run.spawn_timer = 1
    run.elite_timer = 75
    player_join(0, -1)
    run.players[0].pos = {}
    give_weapon(&run.players[0], .Bloom_Aura)
    give_weapon(&run.players[0], .Lens_Flare)
    showcase_loadout(&run.players[0])
    run.cam = {}
    if is_host() {
        net_start_run()
    }

    save.runs += 1
    save_write()

    chat_clear()
    chat_post(BLOOM_BRO, "ok I turned the bloom on. we're live :sunny:")
    chat_post_later(MORGAN, "reminder: survive until Showcase Friday (15:00). be nice to the shadows", 2.5)
    unlock(.Lights_On)
    set_screen(.Playing)
}

xp_for_level :: proc(level: int) -> int {
    n := f32(level - 1)
    return 5 + int(n * 12 + n * n * 0.7)
}

player_join :: proc(index: int, gamepad: i32) {
    p := &run.players[index]
    p^ = {}
    p.active = true
    p.gamepad = gamepad
    p.max_hp = 100
    p.hp = 100
    p.facing = {1, 0}
    p.rerolls = 2
    p.grudge = -1
    // Spawn next to whoever is still up
    for &other in run.players {
        if other.active && !other.down && &other != p {
            p.pos = other.pos + {40, 0}
            break
        }
    }
}

active_players :: proc() -> int {
    n := 0
    for p in run.players {
        if p.active {
            n += 1
        }
    }
    return n
}

players_up :: proc() -> int {
    n := 0
    for p in run.players {
        if p.active && !p.down {
            n += 1
        }
    }
    return n
}

nearest_player :: proc(from: Vector2) -> ^Player {
    best: ^Player
    best_d: f32 = 1e12
    for &p in run.players {
        if !p.active || p.down {
            continue
        }
        d := length_sq(p.pos - from)
        if d < best_d {
            best_d = d
            best = &p
        }
    }
    return best
}

// The score multiplier comes from the bloom you've earned, whatever your
// comfort settings show on screen
bloom_effective :: proc() -> f32 {
    b := run.bloom
    if run.sunglasses > 0 {
        b -= 3
    }
    if run.patch > 0 {
        b *= 0.6
    }
    if run.perf_mode {
        b = min(b, 1)
    }
    return clamp(b, 0, BLOOM_MAX)
}

score_multiplier :: proc() -> f32 {
    return bloom_level_at(bloom_effective()).multiplier
}

// One fixed 60Hz tick of the simulation
run_tick :: proc() {
    dt := SIM_DT
    run.time += dt
    in_sim_tick = true
    defer in_sim_tick = false

    if run.over {
        run.end_timer += dt
        update_fx(dt)
        return
    }

    run.sunglasses = max(run.sunglasses - dt, 0)
    run.patch = max(run.patch - dt, 0)
    run.shake = max(run.shake - dt * 2.5, 0)

    // Brightness always eases towards its target: no sudden jumps
    target := bloom_effective()
    rate: f32 = target > run.bloom_shown ? 0.8 : 2.5
    if run.bloom_shown < target {
        run.bloom_shown = min(run.bloom_shown + rate * dt, target)
    } else {
        run.bloom_shown = max(run.bloom_shown - rate * dt, target)
    }
    run.bloom_peak = max(run.bloom_peak, run.bloom)

    update_players(dt)
    grid_build()
    update_spawner(dt)
    update_enemies(dt)
    grid_build()
    update_weapons(dt)
    update_projectiles(dt)
    update_trail(dt)
    update_gems(dt)
    update_pickups(dt)
    update_fx(dt)
    update_whiteout(dt)
    update_banter(dt)
    check_time_achievements()

    // Camera follows the middle of everyone still up
    centre := Vector2{}
    n := 0
    for p in run.players {
        if p.active && !p.down {
            centre += p.pos
            n += 1
        }
    }
    if n > 0 {
        centre /= f32(n)
        run.cam += (centre - run.cam) * min(dt * 8, 1)
    }

    if run.time >= RUN_LENGTH && !run.over {
        end_run(true)
    } else if players_up() == 0 && !run.over {
        end_run(false)
    }
}

end_run :: proc(won: bool) {
    run.over = true
    run.won = won
    run.end_timer = 0
    run.score += f64(run.time) * 5
    if won {
        run.score += 50000
        save.wins += 1
        unlock(.Showcase_Friday)
        audio_play(.Win)
        chat_post(HAYDEN, "SHOWCASE FRIDAY SURVIVED :trophy: :train: :train:")
        // Every enemy left fades away as the real sun comes out
        for &e in run.enemies {
            if e.alive {
                spawn_fx(.Burst, e.pos, {}, 0.5, e.radius * 2, {255, 240, 200, 200})
                e.alive = false
            }
        }
        run.enemy_count = 0
    } else {
        audio_play(.Game_Over)
        chat_post(LOU, "...")
        chat_post_later(BLOOM_BRO, "gg. next time, more bloom", 1)
    }
    score := int(run.score)
    if score > save.high_score {
        save.high_score = score
    }
    save.best_time = max(save.best_time, run.time)
    save.best_kills = max(save.best_kills, run.kills)
    save.best_level = max(save.best_level, run.level)
    save.total_kills += run.kills
    save_write()
}

// =============================================================================
// Spawning waves of people who hate bloom
// =============================================================================

update_spawner :: proc(dt: f32) {
    minutes := run.time / 60

    // Bosses
    for i in 0 ..< 3 {
        if !run.boss_spawned[i] && run.time >= BOSS_TIMES[i] {
            run.boss_spawned[i] = true
            spawn_boss(BOSS_KINDS[i])
        }
    }

    // Elites drop a GPU
    run.elite_timer -= dt
    if run.elite_timer <= 0 {
        run.elite_timer = 70
        kinds := [?]Enemy_Kind{.Potato, .Legal, .Fran30, .Lurker}
        kind := kinds[rng_int(&run.rng, min(1 + int(minutes / 3), len(kinds)))]
        if i := spawn_enemy(kind, spawn_position()); i >= 0 {
            make_elite(&run.enemies[i])
        }
    }

    // A crowd that grows over the run
    target := int(min(24 + minutes * 30, 420))
    if run.eclipse > 0 {
        target = min(target, 300)
    }
    run.spawn_timer -= dt
    if run.spawn_timer > 0 || run.enemy_count >= target {
        return
    }
    run.spawn_timer = max(0.5 - minutes * 0.025, 0.15)
    batch := 2 + int(minutes * 0.8)

    // A ring of Shadows now and then
    if minutes > 2 && rng_chance(&run.rng, 0.04) {
        centre := spawn_centre()
        count := 16 + int(minutes * 2)
        for k in 0 ..< count {
            angle := f32(k) / f32(count) * math.TAU
            spawn_enemy(.Shadow, centre + from_angle(angle) * 720 / world_zoom_for(widest_fov()))
        }
        return
    }

    for _ in 0 ..< batch {
        spawn_enemy(pick_enemy_kind(minutes), spawn_position())
    }
}

pick_enemy_kind :: proc(minutes: f32) -> Enemy_Kind {
    roll := rng_float(&run.rng)
    switch {
    case minutes > 7 && roll < 0.05:
        return .Legal
    case minutes > 4 && roll < 0.09:
        return .Patch_Scroll
    case minutes > 6 && roll < 0.2:
        return .Lurker
    case minutes > 3.5 && roll < 0.32:
        return .Fran30
    case minutes > 2.5 && roll < 0.45:
        return .Perf_Mode
    case minutes > 1 && roll < 0.6:
        return .Potato
    }
    return .Shadow
}

// Just outside the edge of the screen
spawn_position :: proc() -> Vector2 {
    angle := rng_range(&run.rng, 0, math.TAU)
    dir := from_angle(angle)
    // Ellipse that hugs the 16:9 view
    view := 1 / world_zoom_for(widest_fov())
    return spawn_centre() + {dir.x * 720 * view, dir.y * 440 * view}
}

// Offline everyone shares one screen. Online each player has their own view,
// so enemies arrive around a random player.
spawn_centre :: proc() -> Vector2 {
    if !is_online() {
        return run.cam
    }
    up: [MAX_PLAYERS]int
    n := 0
    for p, i in run.players {
        if p.active && !p.down {
            up[n] = i
            n += 1
        }
    }
    if n == 0 {
        return run.cam
    }
    return run.players[up[rng_int(&run.rng, n)]].pos
}

spawn_enemy :: proc(kind: Enemy_Kind, pos: Vector2) -> int {
    for &e, i in run.enemies {
        if e.alive {
            continue
        }
        info := ENEMY_INFO[kind]
        minutes := run.time / 60
        scale := 1 + minutes * 0.15 + minutes * minutes * 0.008
        if is_boss(kind) {
            scale = f32(max(active_players(), 1))
        }
        e = {}
        e.alive = true
        e.kind = kind
        e.pos = pos
        e.max_hp = info.hp * scale
        e.hp = e.max_hp
        e.speed = info.speed * rng_range(&run.rng, 0.9, 1.1)
        e.radius = info.radius
        e.damage = info.damage * (1 + minutes * 0.05)
        e.xp = info.xp
        e.timer = rng_range(&run.rng, 0, 1)
        run.enemy_count += 1
        return i
    }
    return -1
}

make_elite :: proc(e: ^Enemy) {
    e.elite = true
    e.max_hp *= 8
    e.hp = e.max_hp
    e.radius *= 1.5
    e.damage *= 1.5
    e.xp *= 5
}

spawn_boss :: proc(kind: Enemy_Kind) {
    i := spawn_enemy(kind, spawn_position())
    if i < 0 {
        // Make room: the boss is more important than a Shadow
        for &e in run.enemies {
            if e.alive && e.kind == .Shadow {
                e.alive = false
                run.enemy_count -= 1
                break
            }
        }
        i = spawn_enemy(kind, spawn_position())
    }
    run.boss_index = i
    audio_play(.Boss)
    switch kind {
    case .Boss_Fran:
        show_banner("FrameRate Fran has entered the chat", "Performance Mode: ON. She drains your bloom on contact.", CAST[FRAN].colour)
        chat_post(FRAN, "it's running at 12fps and they're calling it cinematic. i'm coming over there")
    case .Boss_Pam:
        show_banner("Patch Notes Pam has entered the chat", "Day-one patch incoming. She nerfs your weapons.", CAST[PAM].colour)
        chat_post(PAM, "patch 1.0.1: bloom reduced by 40%. working as intended :scroll:")
    case .Boss_Eclipse:
        run.eclipse = 0.01
        show_banner("THE ECLIPSE", "Who turned the sun off? Out-bloom it: it takes more damage the brighter you are.", {170, 140, 255, 255})
        chat_post(BLOOM_BRO, "who turned the sun off")
        chat_post_later(LOU, ":ghost:", 1.5)
    case .Shadow, .Potato, .Perf_Mode, .Fran30, .Lurker, .Patch_Scroll, .Legal:
    }
}

show_banner :: proc(title, text: string, colour: Colour) {
    run.banner = {title = title, text = text, t = 0, colour = colour}
    if is_host() && net.run_active {
        net_broadcast_banner(title, text, colour)
    }
}

// Staring Into The Sun's evolution: every so often the sun fills the screen
// and burns everything in view. It fades in and out over almost two seconds
// (never a strobe), and with reduced effects it isn't shown at all.
update_whiteout :: proc(dt: f32) {
    if run.whiteout_timer > 0 {
        run.whiteout_timer = max(run.whiteout_timer - dt, 0)
        k := 1 - run.whiteout_timer / WHITEOUT_TIME
        run.whiteout = math.sin(k * math.PI)
    } else {
        run.whiteout = 0
    }
}

WHITEOUT_TIME : f32 : 1.8

trigger_whiteout :: proc(owner: ^Player) {
    run.whiteout_timer = WHITEOUT_TIME
    damage := 60 * damage_mult(owner)
    centre := is_online() ? owner.pos : run.cam
    for &e, i in run.enemies {
        if !e.alive {
            continue
        }
        d := e.pos - centre
        if abs(d.x) < 680 && abs(d.y) < 400 {
            damage_enemy(i, damage, owner, normalise(d), 10, .Bloom_Aura)
        }
    }
}

package bloomsurvivors

import slate "../slate/src"

// =============================================================================
// Players. P1 is Bloom Bro on the keyboard (and gamepad 1); extra gamepads can
// drop in at any time by pressing Start or A.
// =============================================================================

PLAYER_NAMES := [MAX_PLAYERS]string{"Bloom Bro", "Bloom Bro 2", "Bloom Bro 3", "Bloom Bro 4"}
PLAYER_COLOURS := [MAX_PLAYERS]Colour{{247, 220, 111, 255}, {110, 200, 255, 255}, {255, 140, 190, 255}, {150, 240, 150, 255}}

BASE_SPEED : f32 : 190
DOWN_TIME : f32 : 15

// Stat helpers --------------------------------------------------------------

damage_mult :: proc(p: ^Player) -> f32 {
    m := 1 + 0.1 * f32(p.passives[.Exposure])
    if p.party > 0 {
        // Party Chat: +20%, and +10% for each teammate
        m += 0.2 + 0.1 * f32(max(active_players() - 1, 0))
    }
    return m
}

area_mult :: proc(p: ^Player) -> f32 {
    return 1 + 0.1 * f32(p.passives[.Resolution_Scale])
}

cooldown_mult :: proc(p: ^Player) -> f32 {
    m := 1 - 0.08 * f32(p.passives[.V_Sync])
    if p.precompile > 0 {
        m /= 1 + 0.08 * f32(p.passives[.Shader_Precompile])
    }
    if .Performance_Mode in p.specials {
        m /= 1.3
    }
    return m
}

speed_mult :: proc(p: ^Player) -> f32 {
    m := 1 + 0.08 * f32(p.passives[.Frame_Rate])
    if .Performance_Mode in p.specials {
        m *= 1.3
    }
    return m
}

// Draw Calls: +1 projectile at levels 1, 3 and 5
extra_projectiles :: proc(p: ^Player) -> int {
    return (p.passives[.Draw_Calls] + 1) / 2
}

extra_bounces :: proc(p: ^Player) -> int {
    return p.passives[.Ray_Bounces]
}

is_hidden :: proc(p: ^Player) -> bool {
    return p.stealth > 0
}

// Early Access crashes for the last 3 seconds of every 30
early_crashed :: proc(p: ^Player, w: Weapon) -> bool {
    if .Early_Access not_in p.specials || p.early != w {
        return false
    }
    t := run.time - f32(int(run.time / 30)) * 30
    return t >= 27
}

pickup_radius :: proc(p: ^Player) -> f32 {
    return 70 * (1 + 0.3 * f32(p.passives[.Render_Distance]))
}

crit_chance :: proc(p: ^Player) -> f32 {
    return 0.03 + 0.05 * f32(p.passives[.HDR])
}

// A weapon's level after any patch-notes nerf
weapon_level :: proc(p: ^Player, w: Weapon) -> int {
    level := p.weapons[w]
    if level > 0 && p.nerf_timer > 0 && p.nerfed == w {
        level = max(level - 2, 1)
    }
    if level > 0 && early_crashed(p, w) {
        return 0
    }
    return level
}

player_index :: proc(p: ^Player) -> int {
    for &other, i in run.players {
        if &other == p {
            return i
        }
    }
    return 0
}

// Input ----------------------------------------------------------------------

read_move :: proc(p: ^Player) -> Vector2 {
    move := Vector2{}
    pad := p.gamepad
    if pad < 0 {
        // Keyboard (WASD or arrows) plus the first gamepad
        if slate.is_key_down(.A) || slate.is_key_down(.LEFT) {move.x -= 1}
        if slate.is_key_down(.D) || slate.is_key_down(.RIGHT) {move.x += 1}
        if slate.is_key_down(.W) || slate.is_key_down(.UP) {move.y -= 1}
        if slate.is_key_down(.S) || slate.is_key_down(.DOWN) {move.y += 1}
        move += touch.stick
        pad = 0
    }
    if slate.is_gamepad_connected(pad) {
        stick := Vector2{slate.get_gamepad_axis(.LEFT_X, 0.2, pad), slate.get_gamepad_axis(.LEFT_Y, 0.2, pad)}
        if slate.is_gamepad_button_down(.LEFT_FACE_LEFT, pad) {stick.x -= 1}
        if slate.is_gamepad_button_down(.LEFT_FACE_RIGHT, pad) {stick.x += 1}
        if slate.is_gamepad_button_down(.LEFT_FACE_UP, pad) {stick.y -= 1}
        if slate.is_gamepad_button_down(.LEFT_FACE_DOWN, pad) {stick.y += 1}
        move += stick
    }
    if length(move) > 1 {
        move = normalise(move)
    }
    return move
}

// Drop-in co-op: an unused gamepad pressing Start or A joins the run
check_drop_in :: proc() {
    for pad in i32(1) ..< MAX_PLAYERS {
        if !slate.is_gamepad_connected(pad) {
            continue
        }
        if !slate.is_gamepad_button_pressed(.MIDDLE_RIGHT, pad) && !slate.is_gamepad_button_pressed(.RIGHT_FACE_DOWN, pad) {
            continue
        }
        taken := false
        for p in run.players {
            if p.active && p.gamepad == pad {
                taken = true
            }
        }
        if taken {
            continue
        }
        for &p, i in run.players {
            if p.active {
                continue
            }
            player_join(i, pad)
            give_weapon(&p, .Bloom_Aura)
            give_weapon(&p, .Lens_Flare)
            run.coop = true
            unlock(.Co_Op)
            chat_post(AUTHOR_SYSTEM, PLAYER_JOIN_LINES[i])
            chat_post_later(HAYDEN, "CO-OP HYPE :train: :train:", 1)
            break
        }
    }
}

PLAYER_JOIN_LINES := [MAX_PLAYERS]string{"", "Bloom Bro 2 joined #bloom-survivors :wave:", "Bloom Bro 3 joined #bloom-survivors :wave:", "Bloom Bro 4 joined #bloom-survivors :wave:"}

// Update ---------------------------------------------------------------------

update_players :: proc(dt: f32) {
    for &p, i in run.players {
        if !p.active {
            continue
        }
        if p.menu_open {
            p.menu_time += dt
        }
        if p.down {
            p.down_timer -= dt
            // Revive Token: a teammate standing close gets you up 3x faster
            for &other in run.players {
                if other.active && !other.down && .Revive_Token in other.specials && length_sq(other.pos - p.pos) < 90 * 90 {
                    p.down_timer -= dt * 2
                    break
                }
            }
            if p.down_timer <= 0 && players_up() > 0 {
                p.down = false
                p.hp = p.max_hp * 0.5
                p.iframes = 2
                chat_post(MORGAN, "welcome back. try not to stand in the shadows")
            }
            continue
        }

        if p.remote {
            p.move = net.remote_move[i]
        } else if is_host() && i == 0 && g.screen != .Playing {
            p.move = {} // the host is in the pause menu
        } else {
            p.move = autotest_enabled() ? autotest_move(&p) : read_move(&p)
        }
        if p.menu_open {
            p.move = {} // picking a setting
        }
        if length(p.move) > 0.1 {
            p.facing = normalise(p.move)
        }
        p.pos += p.move * BASE_SPEED * speed_mult(&p) * dt

        p.iframes = max(p.iframes - dt, 0)
        p.hurt_flash = max(p.hurt_flash - dt, 0)
        p.nerf_timer = max(p.nerf_timer - dt, 0)
        update_player_cards(&p, dt)
        p.max_hp = 100 + 20 * f32(p.passives[.Texture_Quality])
        regen := 0.4 * f32(p.passives[.Texture_Quality])
        p.hp = min(p.hp + regen * dt, p.max_hp)
    }
}

hurt_player :: proc(p: ^Player, damage: f32) {
    if p.iframes > 0 || p.down {
        return
    }
    // Lurker Mode: hidden players can't be touched either
    if is_hidden(p) {
        return
    }
    // A few seconds' grace while picking a level-up online
    if p.menu_open && p.menu_time < MENU_SAFE_TIME {
        return
    }
    p.hp -= damage
    p.iframes = 0.5
    // Input Lag: a counter-pulse, a moment later
    if p.passives[.Input_Lag] > 0 && p.counter_cd <= 0 {
        p.counter_timer = 0.4
        p.counter_cd = 1
    }
    p.hurt_flash = 0.35
    run.hits_taken += 1
    if !save.no_shake && !save.reduced_effects {
        run.shake = min(run.shake + 0.25, 0.6)
    }
    audio_play(.Hurt)
    if p.hp <= 0 {
        p.hp = 0
        p.down = true
        p.down_timer = DOWN_TIME
        if players_up() > 0 {
            chat_post(LOU, "...")
            chat_post_later(MORGAN, "they'll be back in 15 seconds. probably", 1)
        }
    } else if p.hp < p.max_hp * 0.3 && fx_rng_chance(0.3) {
        line := LOW_HP_LINES[rng_int(&fx_rng, len(LOW_HP_LINES))]
        chat_post(line.author, line.text)
    }
}

fx_rng_chance :: proc(p: f32) -> bool {
    return rng_chance(&fx_rng, p)
}

Line :: struct {
    author: int,
    text:   string,
}

LOW_HP_LINES := [?]Line {
    {FRAN, "your health bar is running at 12fps"},
    {ANDY, "well, actually, you're about to lose"},
    {LOU, ":eyes:"},
    {BLOOM_BRO, "i can't see your health bar. perfect"},
}

give_weapon :: proc(p: ^Player, w: Weapon) {
    if p.weapons[w] == 0 {
        if p.weapon_count >= MAX_WEAPON_SLOTS {
            return
        }
        p.weapon_order[p.weapon_count] = w
        p.weapon_count += 1
        if p.weapon_count >= MAX_WEAPON_SLOTS {
            unlock(.Full_Loadout)
        }
        #partial switch w {
        case .Ray_Tracing:
            unlock(.Raytraced)
            chat_post(BLOOM_BRO, "ray tracing on. (raytraced) :sparkles:")
        case .Hype_Train:
            chat_post(HAYDEN, "ALL ABOARD THE HYPE TRAIN :train: :train: :train:")
        case .The_Leak:
            chat_post(LENNY, "ok so i definitely didn't leak this :camera_flash:")
        case .Well_Actually:
            chat_post(ANDY, "well, actually, i'll handle this")
        case .Frame_Gen:
            chat_post(FRAN, "fake frames. FAKE FRAMES. ...they do look smooth though")
        case .Volumetric_Fog:
            p.fog = p.pos
        }
    }
    p.weapons[w] = min(p.weapons[w] + 1, MAX_LEVEL)
    if p.weapons[w] == MAX_LEVEL {
        unlock(.Psycho_Settings)
    }
}

give_passive :: proc(p: ^Player, s: Passive) {
    if p.passives[s] == 0 {
        if p.passive_count >= MAX_PASSIVE_SLOTS {
            return
        }
        p.passive_order[p.passive_count] = s
        p.passive_count += 1
    }
    p.passives[s] = min(p.passives[s] + 1, MAX_LEVEL)
    if s == .Frame_Rate && p.passives[s] == MAX_LEVEL {
        unlock(.Uncapped)
        chat_post(FRAN, "UNCAPPED. finally someone in this channel gets it")
    }
    if s == .Texture_Quality {
        p.hp += 20
    }
}

// An evolution is ready when a weapon and its partner passive are both maxed
evolution_ready :: proc(p: ^Player) -> (Weapon, bool) {
    for w in Weapon {
        info := WEAPON_INFO[w]
        if info.evolves && !p.evolved[w] && p.weapons[w] == MAX_LEVEL && p.passives[info.partner] == MAX_LEVEL {
            return w, true
        }
    }
    return .Bloom_Aura, false
}

// Timers and effects from the newer cards, once per tick
update_player_cards :: proc(p: ^Player, dt: f32) {
    p.precompile = max(p.precompile - dt, 0)
    p.party = max(p.party - dt, 0)
    p.grudge_t = max(p.grudge_t - dt, 0)
    p.counter_cd = max(p.counter_cd - dt, 0)
    p.stealth_cd = max(p.stealth_cd - dt, 0)
    // Hype fades over about 20 seconds
    p.hype = max(p.hype - p.hype * dt / 20, 0)

    // Input Lag's counter-pulse
    if p.counter_timer > 0 {
        p.counter_timer -= dt
        if p.counter_timer <= 0 {
            l := f32(p.passives[.Input_Lag])
            radius := (90 + 10 * l) * area_mult(p)
            for i in query_circle(p.pos, radius) {
                e := &run.enemies[i]
                damage_enemy(int(i), (15 + 10 * l) * damage_mult(p), p, normalise(e.pos - p.pos), 300, .Screen_Shake)
            }
            spawn_fx(.Ring, p.pos, {}, 0.35, radius, {255, 200, 140, 200})
        }
    }

    // Lurker Mode: stand still and the shadows forget you're there
    if lurk := p.passives[.Lurker_Mode]; lurk > 0 {
        if length_sq(p.move) < 0.01 {
            p.still += dt
        } else {
            p.still = 0
            p.stealth = 0
        }
        if p.stealth > 0 {
            p.stealth = max(p.stealth - dt, 0)
        } else if p.still > 0.5 && p.stealth_cd <= 0 {
            p.stealth = 1 + 0.6 * f32(lurk)
            p.stealth_cd = p.stealth + 4
        }
    }

    // Season Pass: a free upgrade every minute, paid for in lumens
    if .Season_Pass in p.specials {
        p.season_timer += dt
        if p.season_timer >= 60 {
            p.season_timer = 0
            run.xp -= run.xp / 4
            if free_upgrade(p) {
                chat_post(HAYDEN, "SEASON PASS TIER UP :train: (that'll be 25% of your lumens)")
            }
        }
    }
}

// A random upgrade to something already owned
free_upgrade :: proc(p: ^Player) -> bool {
    options: [MAX_WEAPON_SLOTS + MAX_PASSIVE_SLOTS]Choice
    n := 0
    for k in 0 ..< p.weapon_count {
        w := p.weapon_order[k]
        if p.weapons[w] < MAX_LEVEL {
            options[n] = {kind = .Weapon, weapon = w}
            n += 1
        }
    }
    for k in 0 ..< p.passive_count {
        s := p.passive_order[k]
        if p.passives[s] < MAX_LEVEL {
            options[n] = {kind = .Passive, passive = s}
            n += 1
        }
    }
    if n == 0 {
        return false
    }
    apply_choice(p, options[rng_int(&run.rng, n)])
    return true
}

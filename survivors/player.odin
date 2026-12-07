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
    return 1 + 0.1 * f32(p.passives[.Exposure])
}

area_mult :: proc(p: ^Player) -> f32 {
    return 1 + 0.1 * f32(p.passives[.Resolution_Scale])
}

cooldown_mult :: proc(p: ^Player) -> f32 {
    return 1 - 0.08 * f32(p.passives[.V_Sync])
}

speed_mult :: proc(p: ^Player) -> f32 {
    return 1 + 0.08 * f32(p.passives[.Frame_Rate])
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
        p.max_hp = 100 + 20 * f32(p.passives[.Texture_Quality])
        regen := 0.4 * f32(p.passives[.Texture_Quality])
        p.hp = min(p.hp + regen * dt, p.max_hp)
    }
}

hurt_player :: proc(p: ^Player, damage: f32) {
    if p.iframes > 0 || p.down {
        return
    }
    // A few seconds' grace while picking a level-up online
    if p.menu_open && p.menu_time < MENU_SAFE_TIME {
        return
    }
    p.hp -= damage
    p.iframes = 0.5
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
        if w == .Ray_Tracing {
            unlock(.Raytraced)
            chat_post(BLOOM_BRO, "ray tracing on. (raytraced) :sparkles:")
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

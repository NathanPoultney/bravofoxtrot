package bloomsurvivors

import "core:math"

// =============================================================================
// Lumens (XP), pickups, effects and damage numbers
// =============================================================================

spawn_gem :: proc(pos: Vector2, value: int) {
    if run.gem_count < MAX_GEMS - 8 {
        for &gem in run.gems {
            if gem.alive {
                continue
            }
            gem = {alive = true, value = value, pos = pos + {rng_range(&fx_rng, -6, 6), rng_range(&fx_rng, -6, 6)}}
            run.gem_count += 1
            return
        }
    }
    // Too many lumens on the floor: merge into the nearest one (it glows brighter)
    best := -1
    best_d: f32 = 1e12
    for gem, i in run.gems {
        if !gem.alive {
            continue
        }
        d := length_sq(gem.pos - pos)
        if d < best_d {
            best_d = d
            best = i
        }
    }
    if best >= 0 {
        run.gems[best].value += value
    }
}

update_gems :: proc(dt: f32) {
    for &gem in run.gems {
        if !gem.alive {
            continue
        }
        target := nearest_player(gem.pos)
        if target == nil {
            continue
        }
        to := target.pos - gem.pos
        d := length(to)
        if !gem.pulled && d < pickup_radius(target) {
            gem.pulled = true
            gem.vel = -normalise(to) * 120 // a little hop away first
        }
        if gem.pulled {
            gem.vel += normalise(to) * 2400 * dt
            speed := length(gem.vel)
            if speed > 900 {
                gem.vel *= 900 / speed
            }
            gem.pos += gem.vel * dt
            if d < PLAYER_RADIUS + 6 {
                gem.alive = false
                run.gem_count -= 1
                add_xp(gem.value)
                audio_play(.Pickup, 0.8, 1 + min(f32(gem.value) * 0.02, 0.5))
            }
        }
    }
}

add_xp :: proc(amount: int) {
    run.xp += amount
    for run.xp >= run.xp_next {
        run.xp -= run.xp_next
        run.level += 1
        run.xp_next = xp_for_level(run.level)
        if is_online() {
            // Everyone gets a pick, and nobody waits for anyone
            for &pl in run.players {
                if pl.active {
                    pl.pending_picks += 1
                }
            }
        } else {
            run.pending_levels += 1
        }
        level_up_bloom()
        for &pl in run.players {
            if pl.active && .Party_Chat in pl.specials {
                pl.party = 5
            }
        }
    }
}

// Every level-up turns the bloom up a quarter of a tier
level_up_bloom :: proc() {
    before := bloom_tier(run.bloom)
    run.bloom = min(f32(run.level - 1) * 0.25 + run.bloom_bonus, BLOOM_MAX)
    after := bloom_tier(run.bloom)
    if after != before {
        chat_post(BLOOM_LEVEL_LINES[after].author, BLOOM_LEVEL_LINES[after].text)
        if after >= 6 {
            unlock(.Bloom_Bro_Mode)
        }
        if after >= BLOOM_LEVEL_COUNT - 1 {
            unlock(.Staring_Into_The_Sun)
        }
    }
    if run.level >= 30 {
        unlock(.Level_30)
    }
}

BLOOM_LEVEL_LINES := [BLOOM_LEVEL_COUNT]Line {
    {BLOOM_BRO, "bloom: off. this is a hate crime"},
    {BLOOM_BRO, "bloom: low. a tasteful glow. coward"},
    {BLOOM_BRO, "bloom: medium. basically off :sunglasses:"},
    {HAYDEN, "BLOOM: HIGH. NOW WE'RE COOKING :fire:"},
    {BLOOM_BRO, "bloom: ultra. recommended by 9/10 bloom bros"},
    {ANDY, "well, actually, this is just the 2006 filter"},
    {BLOOM_BRO, "BLOOM BRO MODE. text is a suggestion now"},
    {FRAN, "i can't see anything and the frame rate is fine. who did this"},
}

// -----------------------------------------------------------------------------
// Pickups
// -----------------------------------------------------------------------------

spawn_pickup :: proc(kind: Pickup_Kind, pos: Vector2) {
    for &p in run.pickups {
        if p.alive {
            continue
        }
        p = {alive = true, kind = kind, pos = pos}
        return
    }
}

update_pickups :: proc(dt: f32) {
    for &item in run.pickups {
        if !item.alive {
            continue
        }
        item.t += dt
        for &p in run.players {
            if !p.active || p.down {
                continue
            }
            if length_sq(p.pos - item.pos) > 30 * 30 {
                continue
            }
            item.alive = false
            switch item.kind {
            case .Energy_Drink:
                for &other in run.players {
                    if other.active && !other.down {
                        other.hp = min(other.hp + 35, other.max_hp)
                    }
                }
                audio_play(.Pickup, 1, 0.7)
                chat_post(ANDY, "well, actually, energy drinks don't heal you")
            case .Magnet:
                for &gem in run.gems {
                    if gem.alive {
                        gem.pulled = true
                    }
                }
                audio_play(.Chest, 0.6)
                chat_post(BLOOM_BRO, "ray-traced reflections pulled in every lumen :sparkles:")
            case .Sunglasses:
                run.sunglasses = 20
                unlock(.Who_Turned_The_Sun_Off)
                audio_play(.Pickup, 1, 0.6)
                chat_post(BLOOM_BRO, "who turned the sun off")
                chat_post_later(LOU, ":sunglasses:", 1.2)
            case .GPU_Drop:
                audio_play(.Chest)
                open_chest(&p)
            }
            break
        }
    }
}

// A GPU drop evolves a weapon if one is ready, otherwise upgrades one
open_chest :: proc(p: ^Player) {
    if w, ok := evolution_ready(p); ok {
        p.evolved[w] = true
        info := WEAPON_INFO[w]
        show_banner("GPU DROP: RTX ON", info.evolution, info.colour)
        switch w {
        case .Bloom_Aura:
            unlock(.Evolve_Sun)
            chat_post(BLOOM_BRO, "STARING INTO THE SUN UNLOCKED. this is my final form")
        case .Lens_Flare:
            unlock(.Evolve_JJ)
            chat_post(HAYDEN, "J.J. MODE. THE FLARES. THE FLARES :movie_camera:")
        case .Ray_Tracing:
            unlock(.Evolve_Path)
            chat_post(ANDY, "well, actually, path tracing is just ray tracing with commitment issues")
        case .God_Rays:
            chat_post(BLOOM_BRO, "VOLUMETRIC GODRAYS. the light goes all the way to the edge now")
        case .Chromatic:
            chat_post(HAYDEN, "RGB GAMING. +30 FPS. SCIENTIFICALLY PROVEN :fire:")
        case .Motion_Blur:
            chat_post(FRAN, "24fps. cinematic. i hate it here")
        case .Film_Grain:
            chat_post(LOU, ":ghost:")
        case .Screen_Shake:
            chat_post(ANDY, "well, actually, earthquakes come with aftershocks. look it up")
        case .Depth_Of_Field:
            chat_post(BLOOM_BRO, "tilt-shift mode. they're all so tiny :sparkles:")
        case .Ambient_Occlusion, .Anti_Aliasing, .Tessellation, .Frame_Gen, .Reflections, .Volumetric_Fog, .Hype_Train, .The_Leak, .Well_Actually:
        }
        return
    }
    // Otherwise up to three random upgrades to owned weapons
    upgraded := 0
    for _ in 0 ..< 3 {
        candidates: [MAX_WEAPON_SLOTS]Weapon
        n := 0
        for k in 0 ..< p.weapon_count {
            w := p.weapon_order[k]
            if p.weapons[w] < MAX_LEVEL {
                candidates[n] = w
                n += 1
            }
        }
        if n == 0 {
            break
        }
        give_weapon(p, candidates[rng_int(&run.rng, n)])
        upgraded += 1
    }
    if upgraded > 0 {
        show_banner("GPU DROP", upgraded == 1 ? "Driver update: one weapon upgraded" : "Driver update: weapons upgraded", COL_GOOD)
    } else {
        p.hp = p.max_hp
        run.score += 2000 * f64(score_multiplier())
        show_banner("GPU DROP", "Everything's maxed. Have some score and a full heal.", COL_GOOD)
    }
}

// -----------------------------------------------------------------------------
// Effects and numbers (cosmetic)
// -----------------------------------------------------------------------------

spawn_fx :: proc(kind: Fx_Kind, a, b: Vector2, life, radius: f32, colour: Colour) {
    slot := -1
    for fx, i in run.fx {
        if !fx.alive {
            slot = i
            break
        }
    }
    if slot < 0 {
        // Recycle a burst (they're the least important)
        for fx, i in run.fx {
            if fx.kind == .Burst || fx.kind == .Spark {
                slot = i
                break
            }
        }
        if slot < 0 {
            return
        }
    }
    run.fx[slot] = {alive = true, kind = kind, a = a, b = b, life = life, radius = radius, colour = colour}
    if is_host() {
        net_record_fx(kind, a, b, life, radius, colour)
    }
}

update_fx :: proc(dt: f32) {
    for &fx in run.fx {
        if !fx.alive {
            continue
        }
        fx.t += dt
        if fx.t >= fx.life {
            fx.alive = false
        }
    }
    for &n in run.numbers {
        if !n.alive {
            continue
        }
        n.t += dt
        n.pos.y -= dt * 30
        if n.t > 0.7 {
            n.alive = false
        }
    }
}

spawn_number :: proc(pos: Vector2, value: int, crit: bool) {
    oldest := 0
    for &n, i in run.numbers {
        if !n.alive {
            oldest = i
            break
        }
        if n.t > run.numbers[oldest].t {
            oldest = i
        }
    }
    run.numbers[oldest] = {alive = true, crit = crit, pos = pos, value = value}
    if is_host() {
        net_record_number(pos, value, crit)
    }
}

// Used by the draw code
pulse :: proc(speed: f32, offset: f32 = 0) -> f32 {
    return 0.5 + 0.5 * math.sin(run.time * speed + offset)
}

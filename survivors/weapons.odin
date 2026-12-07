package bloomsurvivors

import "core:math"

// =============================================================================
// Weapons are graphics settings. Every one fires automatically.
// =============================================================================

aura_radius :: proc(p: ^Player) -> f32 {
    level := weapon_level(p, .Bloom_Aura)
    r := (62 + 10 * f32(level)) * area_mult(p)
    if p.evolved[.Bloom_Aura] {
        r *= 1.7
    }
    return r
}

god_ray_count :: proc(level: int) -> int {
    return 1 + level / 2
}

god_ray_length :: proc(p: ^Player) -> f32 {
    return (150 + 18 * f32(weapon_level(p, .God_Rays))) * area_mult(p)
}

orbital_count :: proc(level: int) -> int {
    return level >= 5 ? 3 : (level >= 3 ? 2 : 1)
}

orbital_radius :: proc(p: ^Player) -> f32 {
    return 92 * area_mult(p)
}

orbital_position :: proc(p: ^Player, k, count: int) -> Vector2 {
    angle := p.spin * 1.6 + f32(k) / f32(count) * math.TAU
    return p.pos + from_angle(angle) * orbital_radius(p)
}

CHROMATIC_COLOURS := [3]Colour{{255, 80, 80, 255}, {80, 255, 120, 255}, {90, 140, 255, 255}}

update_weapons :: proc(dt: f32) {
    for &p in run.players {
        if !p.active || p.down {
            continue
        }
        p.spin += dt
        dmg := damage_mult(&p)
        cdm := cooldown_mult(&p)

        for w in Weapon {
            level := weapon_level(&p, w)
            if level == 0 {
                continue
            }
            p.cooldown[w] -= dt
            l := f32(level)

            switch w {
            case .Bloom_Aura:
                // Continuous damage to everything in the glow
                radius := aura_radius(&p)
                damage := (4 + 3 * l) * dmg * (p.evolved[w] ? 2 : 1)
                for i in query_circle(p.pos, radius) {
                    e := &run.enemies[i]
                    if e.hit_cd[w] <= 0 {
                        e.hit_cd[w] = 0.5
                        damage_enemy(int(i), damage, &p, normalise(e.pos - p.pos), 40, w)
                    }
                }
                if p.evolved[w] && p.cooldown[w] <= 0 {
                    p.cooldown[w] = 12 * cdm
                    trigger_whiteout(&p)
                    if fx_rng_chance(0.4) {
                        chat_post(BLOOM_BRO, "STARING. INTO. THE. SUN. :sunny:")
                    }
                }

            case .Lens_Flare:
                if p.cooldown[w] > 0 {
                    continue
                }
                jj := p.evolved[w]
                p.cooldown[w] = (1.25 - 0.08 * l) * cdm * (jj ? 0.45 : 1)
                count := (level + 1) / 2
                damage := (10 + 4 * l) * dmg
                speed := 430 * speed_mult(&p)
                targets: [4]i32
                for k in 0 ..< count {
                    t := nearest_enemy(p.pos, 650, targets[:k])
                    dir := p.facing
                    if t >= 0 {
                        targets[k] = i32(t)
                        dir = normalise(run.enemies[t].pos - p.pos)
                    } else {
                        targets[k] = -1
                        dir = from_angle(rng_range(&run.rng, 0, math.TAU))
                    }
                    spawn_flare(&p, dir, speed, damage, 2 + level)
                }
                if jj {
                    // J.J. Mode: a starburst of flares in every direction
                    for k in 0 ..< 8 {
                        spawn_flare(&p, from_angle(f32(k) / 8 * math.TAU + p.spin), speed, damage, 4 + level)
                    }
                }
                audio_play(.Flare)

            case .God_Rays:
                count := god_ray_count(level)
                length := god_ray_length(&p)
                damage := (7 + 4 * l) * dmg
                for i in query_circle(p.pos, length) {
                    e := &run.enemies[i]
                    if e.hit_cd[w] > 0 {
                        continue
                    }
                    for k in 0 ..< count {
                        angle := p.spin * 1.4 + f32(k) / f32(count) * math.TAU
                        tip := p.pos + from_angle(angle) * length
                        if segment_distance(e.pos, p.pos, tip) < 14 + e.radius {
                            e.hit_cd[w] = 0.4
                            damage_enemy(int(i), damage, &p, from_angle(angle + math.PI / 2), 80, w)
                            break
                        }
                    }
                }

            case .Ray_Tracing:
                if p.cooldown[w] > 0 {
                    continue
                }
                path := p.evolved[w]
                p.cooldown[w] = (path ? 0.7 : 2.2 - 0.2 * l) * cdm
                bounces := path ? 24 : 2 + level
                damage := (14 + 6 * l) * dmg
                fire_ray(&p, bounces, damage)

            case .Chromatic:
                count := orbital_count(level)
                damage := (8 + 4 * l) * dmg
                for k in 0 ..< count {
                    at := orbital_position(&p, k, count)
                    for i in query_circle(at, 18 * area_mult(&p)) {
                        e := &run.enemies[i]
                        if e.hit_cd[w] <= 0 {
                            e.hit_cd[w] = 0.35
                            damage_enemy(int(i), damage, &p, normalise(e.pos - p.pos), 120, w)
                        }
                    }
                }

            case .Motion_Blur:
                p.trail_timer -= dt
                if p.trail_timer <= 0 && length_sq(p.move) > 0.04 {
                    p.trail_timer = 0.06
                    spawn_trail(&p, 0.7 + 0.2 * l)
                }

            case .Film_Grain:
                if p.cooldown[w] > 0 {
                    continue
                }
                p.cooldown[w] = (1.6 - 0.1 * l) * cdm
                count := 2 + level
                for _ in 0 ..< count {
                    at := p.pos + Vector2{rng_range(&run.rng, -420, 420), rng_range(&run.rng, -260, 260)}
                    // Prefer landing on someone
                    if t := nearest_enemy(at, 160); t >= 0 {
                        at = run.enemies[t].pos
                    }
                    spawn_grain(&p, at, (12 + 5 * l) * dmg, 44 * area_mult(&p))
                }

            case .Screen_Shake:
                if p.cooldown[w] > 0 {
                    continue
                }
                p.cooldown[w] = (4.2 - 0.3 * l) * cdm
                radius := (150 + 22 * l) * area_mult(&p)
                damage := (10 + 5 * l) * dmg
                for i in query_circle(p.pos, radius) {
                    e := &run.enemies[i]
                    damage_enemy(int(i), damage, &p, normalise(e.pos - p.pos), 420, w)
                }
                spawn_fx(.Ring, p.pos, {}, 0.45, radius, {255, 170, 130, 200})
                if !save.no_shake && !save.reduced_effects {
                    run.shake = min(run.shake + 0.3, 0.6)
                }
                audio_play(.Pulse)
            }
        }
    }
}

// Ray Tracing: hop from enemy to enemy, never hitting the same one twice
fire_ray :: proc(p: ^Player, bounces: int, damage: f32) {
    hit: [32]i32
    n := 0
    from := p.pos
    reach: f32 = 380
    for n < min(bounces, len(hit)) {
        t := nearest_enemy(from, reach, hit[:n])
        if t < 0 {
            break
        }
        to := run.enemies[t].pos
        spawn_fx(.Beam, from, to, 0.18, 3, {120, 255, 200, 255})
        damage_enemy(t, damage, p, normalise(to - from), 60, .Ray_Tracing)
        hit[n] = i32(t)
        n += 1
        from = to
        reach = 240
    }
    if n > 0 {
        audio_play(.Zap)
    }
}

spawn_flare :: proc(p: ^Player, dir: Vector2, speed, damage: f32, pierce: int) {
    for &pr in run.projectiles {
        if pr.alive {
            continue
        }
        pr = {}
        pr.alive = true
        pr.kind = .Flare
        pr.owner = i8(player_index(p))
        pr.pos = p.pos
        pr.vel = dir * speed
        pr.radius = 10 * area_mult(p)
        pr.damage = damage
        pr.life = 1.6
        pr.pierce = pierce
        return
    }
}

spawn_grain :: proc(p: ^Player, at: Vector2, damage, radius: f32) {
    for &pr in run.projectiles {
        if pr.alive {
            continue
        }
        pr = {}
        pr.alive = true
        pr.kind = .Grain
        pr.owner = i8(player_index(p))
        pr.pos = at
        pr.radius = radius
        pr.damage = damage
        pr.life = 0.45 // fuse
        return
    }
}

spawn_trail :: proc(p: ^Player, life: f32) {
    add_trail_point(i8(player_index(p)), p.pos, life)
    if is_host() {
        net_record_trail(p.pos, life)
    }
}

add_trail_point :: proc(owner: i8, pos: Vector2, life: f32) {
    oldest := 0
    for &t, i in run.trail {
        if !t.alive {
            oldest = i
            break
        }
        if t.life < run.trail[oldest].life {
            oldest = i
        }
    }
    run.trail[oldest] = {alive = true, owner = owner, pos = pos, life = life, max = life}
}

update_projectiles :: proc(dt: f32) {
    for &pr in run.projectiles {
        if !pr.alive {
            continue
        }
        pr.life -= dt
        pr.spin += dt * 8
        switch pr.kind {
        case .Flare:
            pr.pos += pr.vel * dt
            owner := &run.players[pr.owner]
            outer: for i in query_circle(pr.pos, pr.radius) {
                for k in 0 ..< min(pr.hit_n, len(pr.hits)) {
                    if pr.hits[k] == i {
                        continue outer
                    }
                }
                pr.hits[pr.hit_n % len(pr.hits)] = i
                pr.hit_n += 1
                damage_enemy(int(i), pr.damage, owner, normalise(pr.vel), 90, .Lens_Flare)
                pr.pierce -= 1
                if pr.pierce <= 0 {
                    pr.alive = false
                    break
                }
            }
        case .Grain:
            if pr.life <= 0 {
                owner := &run.players[pr.owner]
                for i in query_circle(pr.pos, pr.radius) {
                    damage_enemy(int(i), pr.damage, owner, normalise(run.enemies[i].pos - pr.pos), 100, .Film_Grain)
                }
                spawn_fx(.Burst, pr.pos, {}, 0.3, pr.radius, {255, 235, 200, 200})
            }
        case .Letter:
            pr.pos += pr.vel * dt
            for &p in run.players {
                if !p.active || p.down {
                    continue
                }
                r := pr.radius + PLAYER_RADIUS
                if length_sq(p.pos - pr.pos) < r * r {
                    if p.iframes <= 0 {
                        unlock(.Cease_And_Desist)
                        if fx_rng_chance(0.4) {
                            chat_post(AUTHOR_LEGAL, "this bloom is in violation of our client's brand guidelines :scales:")
                        }
                    }
                    hurt_player(&p, pr.damage)
                    pr.alive = false
                    break
                }
            }
        }
        if pr.life <= 0 {
            pr.alive = false
        }
    }
}

update_trail :: proc(dt: f32) {
    for &t in run.trail {
        if !t.alive {
            continue
        }
        t.life -= dt
        if t.life <= 0 {
            t.alive = false
            continue
        }
        owner := &run.players[t.owner]
        level := f32(weapon_level(owner, .Motion_Blur))
        damage := (5 + 3 * level) * damage_mult(owner)
        for i in query_circle(t.pos, 16 * area_mult(owner)) {
            e := &run.enemies[i]
            if e.hit_cd[.Motion_Blur] <= 0 {
                e.hit_cd[.Motion_Blur] = 0.4
                damage_enemy(int(i), damage, owner, {}, 0, .Motion_Blur)
            }
        }
    }
}

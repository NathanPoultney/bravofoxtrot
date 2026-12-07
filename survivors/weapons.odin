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
    length := (150 + 18 * f32(weapon_level(p, .God_Rays))) * area_mult(p)
    if p.evolved[.God_Rays] {
        length *= 2.2 // Volumetric Godrays: to the edge of the screen
    }
    return length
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

// Depth of Field: inside the focus is sharp, outside is blurry and slow
focus_radius :: proc(p: ^Player) -> f32 {
    return (150 + 10 * f32(weapon_level(p, .Depth_Of_Field))) * area_mult(p)
}

blur_radius :: proc(p: ^Player) -> f32 {
    return 560 * area_mult(p)
}

fog_radius :: proc(p: ^Player) -> f32 {
    return (110 + 15 * f32(weapon_level(p, .Volumetric_Fog))) * area_mult(p)
}

// Screen Space Reflections: the mirror copy trails behind you
mirror_position :: proc(p: ^Player) -> Vector2 {
    facing := length_sq(p.facing) > 0.01 ? p.facing : Vector2{1, 0}
    return p.pos - facing * 190
}

train_radius :: proc(p: ^Player) -> f32 {
    return 240 * area_mult(p)
}

train_cars :: proc(level: int) -> int {
    return 3 + level / 2
}

train_car_position :: proc(p: ^Player, k: int) -> Vector2 {
    return p.pos + from_angle(p.train - f32(k) * 0.22) * train_radius(p)
}

// Screen Share: whoever is closest to you also gets a (smaller) aura
share_target :: proc(p: ^Player) -> ^Player {
    if .Screen_Share not_in p.specials {
        return nil
    }
    best: ^Player
    best_d: f32 = 1e12
    for &other in run.players {
        if !other.active || other.down || &other == p {
            continue
        }
        d := length_sq(other.pos - p.pos)
        if d < best_d {
            best_d = d
            best = &other
        }
    }
    return best
}

update_weapons :: proc(dt: f32) {
    for &p in run.players {
        if !p.active || p.down {
            continue
        }
        p.spin += dt
        dmg := damage_mult(&p)
        cdm := cooldown_mult(&p)
        extra := extra_projectiles(&p)
        bounces := extra_bounces(&p)

        // Earthquake Mode's aftershocks arrive on their own schedule
        if p.aftershocks > 0 {
            p.aftershock_t -= dt
            if p.aftershock_t <= 0 {
                p.aftershocks -= 1
                p.aftershock_t = 0.45
                l := f32(weapon_level(&p, .Screen_Shake))
                shockwave(&p, (150 + 22 * l) * area_mult(&p) * 1.15, (10 + 5 * l) * dmg * 0.6)
            }
        }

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
                if mate := share_target(&p); mate != nil {
                    for i in query_circle(mate.pos, radius * 0.6) {
                        e := &run.enemies[i]
                        if e.hit_cd[w] <= 0 {
                            e.hit_cd[w] = 0.5
                            damage_enemy(int(i), damage * 0.7, &p, normalise(e.pos - mate.pos), 40, w)
                        }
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
                count := min((level + 1) / 2 + extra, 8)
                damage := (10 + 4 * l) * dmg
                speed := 430 * speed_mult(&p)
                targets: [8]i32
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
                    spawn_flare(&p, p.pos, dir, speed, damage, 2 + level + bounces, .Lens_Flare)
                }
                if jj {
                    // J.J. Mode: a starburst of flares in every direction
                    for k in 0 ..< 8 {
                        spawn_flare(&p, p.pos, from_angle(f32(k) / 8 * math.TAU + p.spin), speed, damage, 4 + level + bounces, .Lens_Flare)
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
                hops := (path ? 24 : 2 + level) + bounces
                damage := (14 + 6 * l) * dmg
                fire_ray(&p, hops, damage)

            case .Chromatic:
                count := orbital_count(level)
                damage := (8 + 4 * l) * dmg
                rgb := p.evolved[w]
                // RGB Gaming: the copies leave rainbow trails (the cooldown is the trail timer)
                lay_trail := rgb && p.cooldown[w] <= 0
                if lay_trail {
                    p.cooldown[w] = 0.08
                }
                for k in 0 ..< count {
                    at := orbital_position(&p, k, count)
                    for i in query_circle(at, 18 * area_mult(&p)) {
                        e := &run.enemies[i]
                        if e.hit_cd[w] <= 0 {
                            e.hit_cd[w] = 0.35
                            damage_enemy(int(i), damage, &p, normalise(e.pos - p.pos), 120, w)
                        }
                    }
                    if lay_trail {
                        spawn_trail(&p, at, 0.9, (6 + 3 * l) * dmg, u8(k % 3 + 1), false)
                    }
                }

            case .Motion_Blur:
                p.trail_timer -= dt
                if p.trail_timer <= 0 && length_sq(p.move) > 0.04 {
                    p.trail_timer = 0.06
                    spawn_trail(&p, p.pos, 0.7 + 0.2 * l, (5 + 3 * l) * dmg, 0, p.evolved[w])
                }

            case .Film_Grain:
                if p.cooldown[w] > 0 {
                    continue
                }
                horror := p.evolved[w]
                p.cooldown[w] = (1.6 - 0.1 * l) * cdm
                count := 2 + level + extra
                for _ in 0 ..< count {
                    at := p.pos + Vector2{rng_range(&run.rng, -420, 420), rng_range(&run.rng, -260, 260)}
                    // Prefer landing on someone
                    if t := nearest_enemy(at, 160); t >= 0 {
                        at = run.enemies[t].pos
                    }
                    if horror {
                        // Analog Horror: static that lingers and keeps hurting
                        spawn_area(&p, .Static, at, 70 * area_mult(&p), (6 + 2 * l) * dmg, 2.2, 0)
                    } else {
                        spawn_grain(&p, at, (12 + 5 * l) * dmg, 44 * area_mult(&p))
                    }
                }

            case .Screen_Shake:
                if p.cooldown[w] > 0 {
                    continue
                }
                p.cooldown[w] = (4.2 - 0.3 * l) * cdm
                shockwave(&p, (150 + 22 * l) * area_mult(&p), (10 + 5 * l) * dmg)
                if p.evolved[w] {
                    p.aftershocks = 2
                    p.aftershock_t = 0.45
                }

            case .Ambient_Occlusion:
                if p.cooldown[w] > 0 {
                    continue
                }
                p.cooldown[w] = (3.2 - 0.25 * l) * cdm
                halos := 1 + level / 2
                for _ in 0 ..< halos {
                    // Sample a few enemies near you and settle on the densest crowd
                    nearby := query_circle(p.pos, 520)
                    if len(nearby) == 0 {
                        break
                    }
                    samples: [6]Vector2
                    n := 0
                    for n < len(samples) {
                        samples[n] = run.enemies[nearby[rng_int(&run.rng, len(nearby))]].pos
                        n += 1
                    }
                    best := samples[0]
                    best_count := -1
                    for s in samples {
                        c := len(query_circle(s, 70))
                        if c > best_count {
                            best_count = c
                            best = s
                        }
                    }
                    spawn_area(&p, .Halo, best, (60 + 8 * l) * area_mult(&p), (5 + 2 * l) * dmg, 3, 0)
                }

            case .Anti_Aliasing:
                if p.cooldown[w] > 0 {
                    continue
                }
                p.cooldown[w] = (1.6 - 0.12 * l) * cdm
                hit: [12]i32
                n := 0
                for n < min(1 + bounces, len(hit)) {
                    // The toughest enemy in range gets smoothed first
                    best := -1
                    best_hp: f32 = 0
                    outer: for i in query_circle(p.pos, 520) {
                        for h in hit[:n] {
                            if h == i {
                                continue outer
                            }
                        }
                        e := &run.enemies[i]
                        if e.max_hp > best_hp {
                            best_hp = e.max_hp
                            best = int(i)
                        }
                    }
                    if best < 0 {
                        break
                    }
                    hit[n] = i32(best)
                    n += 1
                    e := &run.enemies[best]
                    e.shred = min(e.shred + 1, 10)
                    damage := (18 + 8 * l) * dmg * (e.elite || is_boss(e.kind) ? 2 : 1)
                    spawn_fx(.Beam, p.pos, e.pos, 0.2, 2, {200, 230, 255, 255})
                    spawn_fx(.Ring, e.pos, {}, 0.3, e.radius * 1.8, {200, 230, 255, 200})
                    damage_enemy(best, damage, &p, normalise(e.pos - p.pos), 30, w)
                }
                if n > 0 {
                    audio_play(.Zap, 0.6, 1.4)
                }

            case .Depth_Of_Field:
                focus := focus_radius(&p)
                slow := 0.25 + 0.05 * l
                tilt := p.evolved[w]
                for i in query_circle(p.pos, blur_radius(&p)) {
                    e := &run.enemies[i]
                    d := e.pos - p.pos
                    if length_sq(d) < focus * focus {
                        continue
                    }
                    e.slow = max(e.slow, is_boss(e.kind) ? slow * 0.5 : slow)
                    e.slow_t = 0.25
                    if tilt && !is_boss(e.kind) {
                        // Tilt-Shift: miniatures get pushed back out of focus
                        e.tilt = 0.3
                        e.knock += normalise(d) * 320 * dt
                    }
                }

            case .Tessellation:
                if p.cooldown[w] > 0 {
                    continue
                }
                p.cooldown[w] = (1.7 - 0.12 * l) * cdm
                targets: [8]i32
                for k in 0 ..< min(1 + extra, len(targets)) {
                    t := nearest_enemy(p.pos, 600, targets[:k])
                    targets[k] = i32(t)
                    dir := t >= 0 ? normalise(run.enemies[t].pos - p.pos) : from_angle(rng_range(&run.rng, 0, math.TAU))
                    spawn_shard(&p, p.pos, dir, (14 + 5 * l) * dmg, 0, -1)
                }

            case .Frame_Gen:
                if p.cooldown[w] > 0 {
                    continue
                }
                p.cooldown[w] = (6.5 - 0.5 * l) * cdm
                n := min(p.echo_n, len(p.echo), 6 + 2 * level)
                share := 0.6 + 0.04 * l
                for k in 0 ..< n {
                    echo := p.echo[(p.echo_n - 1 - k) % len(p.echo)]
                    if t := nearest_enemy(echo.pos, 80); t >= 0 {
                        spawn_fx(.Spark, run.enemies[t].pos, {}, 0.4, 3, {118, 185, 0, 255})
                        damage_enemy(t, echo.amount * share, &p, {}, 20, w)
                    }
                }
                p.echo_n = 0
                if n > 0 {
                    spawn_fx(.Ring, p.pos, {}, 0.4, 70, {118, 185, 0, 160})
                    audio_play(.Zap, 0.5, 0.8)
                }

            case .Reflections:
                if p.cooldown[w] > 0 {
                    continue
                }
                p.cooldown[w] = (1.4 - 0.1 * l) * cdm
                from := mirror_position(&p)
                count := min(1 + level / 2 + extra, 8)
                targets: [8]i32
                for k in 0 ..< count {
                    t := nearest_enemy(from, 600, targets[:k])
                    targets[k] = i32(t)
                    dir := t >= 0 ? normalise(run.enemies[t].pos - from) : from_angle(rng_range(&run.rng, 0, math.TAU))
                    spawn_flare(&p, from, dir, 430 * speed_mult(&p), (9 + 4 * l) * dmg, 2 + level / 2 + bounces, .Reflections)
                }

            case .Volumetric_Fog:
                if p.fog == {} {
                    p.fog = p.pos
                }
                p.fog += (p.pos - p.fog) * min(dt * 1.2, 1)
                damage := (4 + 2 * l) * dmg
                for i in query_circle(p.fog, fog_radius(&p)) {
                    e := &run.enemies[i]
                    if !is_boss(e.kind) {
                        e.confuse = max(e.confuse, 0.4)
                    }
                    if e.hit_cd[w] <= 0 {
                        e.hit_cd[w] = 0.5
                        damage_enemy(int(i), damage, &p, {}, 0, w)
                    }
                }

            case .Hype_Train:
                hype := min(p.hype, 150)
                p.train += (1 + hype * 0.02) * dt
                damage := (8 + 4 * l) * dmg * (1 + hype / 100)
                for k in 0 ..< train_cars(level) {
                    at := train_car_position(&p, k)
                    for i in query_circle(at, 22 * area_mult(&p)) {
                        e := &run.enemies[i]
                        if e.hit_cd[w] <= 0 {
                            e.hit_cd[w] = 0.4
                            damage_enemy(int(i), damage, &p, normalise(e.pos - p.pos), 160, w)
                        }
                    }
                }

            case .The_Leak:
                if p.cooldown[w] > 0 {
                    continue
                }
                p.cooldown[w] = (3.6 - 0.25 * l) * cdm
                count := 1 + level / 3 + extra
                for _ in 0 ..< count {
                    at := p.pos + from_angle(rng_range(&run.rng, 0, math.TAU)) * rng_range(&run.rng, 60, 220)
                    spawn_area(&p, .Leak, at, 22 * area_mult(&p), (20 + 10 * l) * dmg, 8, 3 + level + bounces)
                }
                if fx_rng_chance(0.04) {
                    chat_post(LENNY, LEAK_LINES[rng_int(&fx_rng, len(LEAK_LINES))])
                }

            case .Well_Actually:
                if p.cooldown[w] > 0 {
                    continue
                }
                damage := (14 + 6 * l) * dmg
                target := -1
                if p.grudge >= 0 && p.grudge_t > 0 && run.enemies[p.grudge].alive && length_sq(run.enemies[p.grudge].pos - p.pos) < 500 * 500 {
                    target = p.grudge
                    damage *= 2
                } else {
                    target = nearest_enemy(p.pos, 300)
                }
                if target < 0 {
                    continue
                }
                p.cooldown[w] = (1.3 - 0.09 * l) * cdm
                e := &run.enemies[target]
                spawn_fx(.Beam, p.pos, e.pos, 0.22, 3, {245, 176, 65, 255})
                damage_enemy(target, damage, &p, normalise(e.pos - p.pos), 140, w)
                if target == p.grudge && fx_rng_chance(0.06) {
                    chat_post(ANDY, ANDY_LINES[rng_int(&fx_rng, len(ANDY_LINES))])
                }
            }
        }
    }
}

LEAK_LINES := [?]string {
    "ok don't quote me on this but... :camera_flash:",
    "my cousin works there. it's real :eyes:",
    "leaked build footage. 100% legit :newspaper:",
}

ANDY_LINES := [?]string {
    "well, actually, you hit them first",
    "well, actually, that's not how hitboxes work",
    "well, actually :thinking:",
}

shockwave :: proc(p: ^Player, radius, damage: f32) {
    for i in query_circle(p.pos, radius) {
        e := &run.enemies[i]
        damage_enemy(int(i), damage, p, normalise(e.pos - p.pos), 420, .Screen_Shake)
    }
    spawn_fx(.Ring, p.pos, {}, 0.45, radius, {255, 170, 130, 200})
    if !save.no_shake && !save.reduced_effects {
        run.shake = min(run.shake + 0.3, 0.6)
    }
    audio_play(.Pulse)
}

// Ray Tracing: hop from enemy to enemy, never hitting the same one twice
fire_ray :: proc(p: ^Player, bounces: int, damage: f32) {
    hit: [40]i32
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

free_projectile :: proc() -> ^Projectile {
    for &pr in run.projectiles {
        if !pr.alive {
            pr = {}
            return &pr
        }
    }
    return nil
}

spawn_flare :: proc(p: ^Player, from, dir: Vector2, speed, damage: f32, pierce: int, source: Weapon) {
    pr := free_projectile()
    if pr == nil {
        return
    }
    pr.alive = true
    pr.kind = .Flare
    pr.owner = i8(player_index(p))
    pr.pos = from
    pr.vel = dir * speed
    pr.radius = 10 * area_mult(p)
    pr.damage = damage
    pr.life = 1.6
    pr.pierce = pierce
    pr.source = source
}

spawn_grain :: proc(p: ^Player, at: Vector2, damage, radius: f32) {
    pr := free_projectile()
    if pr == nil {
        return
    }
    pr.alive = true
    pr.kind = .Grain
    pr.owner = i8(player_index(p))
    pr.pos = at
    pr.radius = radius
    pr.damage = damage
    pr.life = 0.45 // fuse
    pr.source = .Film_Grain
}

// Halos, leaks and static: areas that sit still and hurt what's in them
spawn_area :: proc(p: ^Player, kind: Projectile_Kind, at: Vector2, radius, damage, life: f32, pierce: int) {
    pr := free_projectile()
    if pr == nil {
        return
    }
    pr.alive = true
    pr.kind = kind
    pr.owner = i8(player_index(p))
    pr.pos = at
    pr.radius = radius
    pr.damage = damage
    pr.life = life
    pr.pierce = pierce
    switch kind {
    case .Halo:
        pr.source = .Ambient_Occlusion
    case .Leak:
        pr.source = .The_Leak
    case .Static:
        pr.source = .Film_Grain
    case .Flare, .Grain, .Letter, .Shard:
    }
}

spawn_shard :: proc(p: ^Player, from, dir: Vector2, damage: f32, gen: int, skip: i32) {
    pr := free_projectile()
    if pr == nil {
        return
    }
    pr.alive = true
    pr.kind = .Shard
    pr.owner = i8(player_index(p))
    pr.pos = from
    pr.vel = dir * 480 * speed_mult(p) * (gen > 0 ? 0.8 : 1)
    pr.radius = (gen > 0 ? 7 : 10) * area_mult(p)
    pr.damage = damage
    pr.life = gen > 0 ? 0.7 : 1.4
    pr.pierce = 1 + extra_bounces(p)
    pr.gen = gen
    pr.source = .Tessellation
    if skip >= 0 {
        pr.hits[0] = skip
        pr.hit_n = 1
    }
}

spawn_trail :: proc(p: ^Player, at: Vector2, life, damage: f32, hue: u8, freeze: bool) {
    add_trail_point(i8(player_index(p)), at, life, hue)
    t := &run.trail[last_trail]
    t.damage = damage
    t.freeze = freeze
    if is_host() {
        net_record_trail(at, life, hue)
    }
}

last_trail: int

add_trail_point :: proc(owner: i8, pos: Vector2, life: f32, hue: u8) {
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
    run.trail[oldest] = {alive = true, owner = owner, pos = pos, life = life, max = life, hue = hue}
    last_trail = oldest
}

// True if the projectile hasn't hit this enemy yet (and remembers it)
first_hit :: proc(pr: ^Projectile, i: i32) -> bool {
    for k in 0 ..< min(pr.hit_n, len(pr.hits)) {
        if pr.hits[k] == i {
            return false
        }
    }
    pr.hits[pr.hit_n % len(pr.hits)] = i
    pr.hit_n += 1
    return true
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
            for i in query_circle(pr.pos, pr.radius) {
                if !first_hit(&pr, i) {
                    continue
                }
                damage_enemy(int(i), pr.damage, owner, normalise(pr.vel), 90, pr.source)
                pr.pierce -= 1
                if pr.pierce <= 0 {
                    pr.alive = false
                    break
                }
            }
        case .Shard:
            pr.pos += pr.vel * dt
            owner := &run.players[pr.owner]
            for i in query_circle(pr.pos, pr.radius) {
                if !first_hit(&pr, i) {
                    continue
                }
                at := pr.pos
                damage_enemy(int(i), pr.damage, owner, normalise(pr.vel), 60, .Tessellation)
                // Split into two smaller shards, which can split again
                if pr.gen < 1 + weapon_level(owner, .Tessellation) / 2 {
                    base := rng_range(&run.rng, 0, math.TAU)
                    for k in 0 ..< 2 {
                        spawn_shard(owner, at, from_angle(base + f32(k) * math.PI + rng_range(&run.rng, -0.5, 0.5)), pr.damage * 0.6, pr.gen + 1, i)
                    }
                }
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
        case .Halo:
            // Ambient Occlusion: the more enemies packed inside, the harder it hits
            owner := &run.players[pr.owner]
            inside := query_circle(pr.pos, pr.radius)
            crowd := f32(min(len(inside), 20))
            for i in inside {
                e := &run.enemies[i]
                if e.hit_cd[.Ambient_Occlusion] <= 0 {
                    e.hit_cd[.Ambient_Occlusion] = 0.5
                    damage_enemy(int(i), pr.damage * (1 + crowd * 0.06), owner, {}, 0, .Ambient_Occlusion)
                }
            }
        case .Static:
            owner := &run.players[pr.owner]
            for i in query_circle(pr.pos, pr.radius) {
                e := &run.enemies[i]
                if e.hit_cd[.Film_Grain] <= 0 {
                    e.hit_cd[.Film_Grain] = 0.3
                    damage_enemy(int(i), pr.damage, owner, {}, 0, .Film_Grain)
                }
            }
        case .Leak:
            // Enemies stop to read the leak, and it hurts
            owner := &run.players[pr.owner]
            level := f32(weapon_level(owner, .The_Leak))
            for i in query_circle(pr.pos, pr.radius) {
                e := &run.enemies[i]
                if e.hit_cd[.The_Leak] > 0 {
                    continue
                }
                e.hit_cd[.The_Leak] = 2.5
                if !is_boss(e.kind) {
                    e.freeze = max(e.freeze, 1.2 + 0.2 * level)
                }
                damage_enemy(int(i), pr.damage, owner, {}, 0, .The_Leak)
                pr.pierce -= 1
                if pr.pierce <= 0 {
                    pr.alive = false
                    spawn_fx(.Burst, pr.pos, {}, 0.3, 30, {236, 112, 99, 180})
                    break
                }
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
        source: Weapon = t.hue > 0 ? .Chromatic : .Motion_Blur
        for i in query_circle(t.pos, 16 * area_mult(owner)) {
            e := &run.enemies[i]
            if t.freeze && !is_boss(e.kind) {
                e.freeze = max(e.freeze, 1) // Cinematic 24fps: stuck mid-frame
            }
            // All trails share one hit timer, so overlapping smears don't stack
            if e.hit_cd[.Motion_Blur] <= 0 {
                e.hit_cd[.Motion_Blur] = 0.4
                damage_enemy(int(i), t.damage, owner, {}, 0, source)
            }
        }
    }
}

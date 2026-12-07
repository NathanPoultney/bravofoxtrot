package bloomsurvivors

import "core:math"

// =============================================================================
// Enemies: everyone who hates bloom
// =============================================================================

update_enemies :: proc(dt: f32) {
    run.eclipse = run.boss_index >= 0 && run.enemies[run.boss_index].alive && run.enemies[run.boss_index].kind == .Boss_Eclipse ? min(run.eclipse + dt * 0.5, 1) : max(run.eclipse - dt * 0.5, 0)

    for &e, i in run.enemies {
        if !e.alive {
            continue
        }
        for &cd in e.hit_cd {
            cd -= dt
        }
        e.flash = max(e.flash - dt, 0)
        e.freeze = max(e.freeze - dt, 0)
        e.confuse = max(e.confuse - dt, 0)
        e.tilt = max(e.tilt - dt, 0)
        e.slow_t -= dt
        if e.slow_t <= 0 {
            e.slow = 0
        }
        boss := is_boss(e.kind)
        // Frozen enemies (reading a leak, stuck mid-frame) don't even tick
        if e.freeze > 0 && !boss {
            e.pos += e.knock * dt
            e.knock *= max(1 - dt * 8, 0)
            continue
        }
        e.timer += dt

        // Hidden players (Lurker Mode) can't be chased: enemies wander instead
        target := nearest_visible_player(e.pos)
        lost := target == nil
        if lost {
            target = nearest_player(e.pos)
        }
        if target == nil {
            continue
        }
        to := target.pos - e.pos
        dist := length(to)
        dir := dist > 0.01 ? to / dist : Vector2{}

        // Too far behind: wrap around ahead of the players (Survivors-style)
        if dist > 1300 && !is_boss(e.kind) {
            ahead := length_sq(target.move) > 0.01 ? normalise(target.move) : dir
            jitter := Vector2{rng_range(&run.rng, -120, 120), rng_range(&run.rng, -120, 120)}
            e.pos = target.pos + ahead * 700 + jitter
            continue
        }

        velocity := dir * e.speed
        if (lost || e.confuse > 0) && !boss {
            // Lost in the fog: drift about
            velocity = from_angle(e.timer * 1.3 + f32(i)) * e.speed * 0.6
        } else {
            switch e.kind {
            case .Fran30:
                // Moves in chunky 30fps... well, 4fps jumps
                velocity = {}
                if e.timer >= 0.25 {
                    e.timer -= 0.25
                    e.pos += dir * e.speed * 0.25 * (1 - e.slow)
                }
            case .Perf_Mode:
                wobble := math.sin(e.timer * 9) * 0.5
                velocity = (dir + Vector2{-dir.y, dir.x} * wobble) * e.speed
            case .Legal:
                // Keeps its distance and serves you papers
                if dist < 240 {
                    velocity = -dir * e.speed * 0.6
                } else if dist < 320 {
                    velocity = {}
                }
                if e.timer > 2.6 {
                    e.timer = 0
                    spawn_letter(e.pos, dir, e.damage)
                }
            case .Boss_Fran:
                velocity = update_boss_fran(&e, dir, dt)
            case .Boss_Pam:
                if e.timer > 5 {
                    e.timer = 0
                    for k in 0 ..< 5 {
                        angle := f32(k) / 5 * math.TAU
                        spawn_enemy(.Patch_Scroll, e.pos + from_angle(angle) * 70)
                    }
                    chat_post(PAM, PAM_SUMMON_LINES[rng_int(&fx_rng, len(PAM_SUMMON_LINES))])
                }
            case .Boss_Eclipse:
                if e.timer > 6 {
                    e.timer = 0
                    count := 14
                    for k in 0 ..< count {
                        angle := f32(k) / f32(count) * math.TAU
                        spawn_enemy(.Shadow, target.pos + from_angle(angle) * 520)
                    }
                }
            case .Shadow, .Potato, .Lurker, .Patch_Scroll:
            }
        }

        velocity *= 1 - e.slow
        e.pos += (velocity + e.knock) * dt
        e.knock *= max(1 - dt * 8, 0)

        // Gently push apart from neighbours so crowds spread out
        if !is_boss(e.kind) {
            pushed := 0
            for j in query_circle(e.pos, e.radius) {
                if int(j) == i || pushed >= 4 {
                    continue
                }
                other := &run.enemies[j]
                d := e.pos - other.pos
                l := length(d)
                overlap := e.radius + other.radius - l
                if overlap > 0 && l > 0.01 {
                    e.pos += d / l * overlap * 0.25
                    pushed += 1
                }
            }
        }

        // Contact damage
        for &p in run.players {
            if !p.active || p.down {
                continue
            }
            r := e.radius + PLAYER_RADIUS
            if length_sq(p.pos - e.pos) < r * r {
                touch_player(&e, i, &p)
            }
        }
    }
}

touch_player :: proc(e: ^Enemy, index: int, p: ^Player) {
    if p.iframes <= 0 {
        // Well, Actually remembers who did it
        p.grudge = index
        p.grudge_t = 3
    }
    #partial switch e.kind {
    case .Patch_Scroll:
        // Day-one patch: the scroll is used up, and your bloom is nerfed for a bit
        if p.iframes <= 0 {
            run.patch = 5
            unlock(.Day_One_Patch)
            if fx_rng_chance(0.5) {
                chat_post(PAM, "day-one patch: bloom reduced by 40% :scroll:")
            }
            e.alive = false
            run.enemy_count -= 1
            spawn_fx(.Burst, e.pos, {}, 0.4, 30, {93, 173, 226, 200})
            return
        }
    case .Boss_Fran:
        if p.iframes <= 0 {
            run.patch = max(run.patch, 4)
            chat_post(FRAN, "performance mode enabled. bloom disabled. you're welcome")
        }
    case .Boss_Pam:
        if p.iframes <= 0 && p.weapon_count > 0 {
            w := p.weapon_order[rng_int(&run.rng, p.weapon_count)]
            p.nerfed = w
            p.nerf_timer = 8
            chat_post(PAM, "hotfix: nerfed your weapon. it was 'too fun'")
        }
    }
    hurt_player(p, e.damage)
}

PAM_SUMMON_LINES := [?]string {
    "patch 1.0.2: added more patch notes",
    "patch 1.0.3: fixed the fix",
    "patch 1.0.4: 'various improvements' :scroll:",
}

// FrameRate Fran stalks you, then telegraphs and charges in Performance Mode
update_boss_fran :: proc(e: ^Enemy, dir: Vector2, dt: f32) -> Vector2 {
    switch e.phase {
    case 0: // stalking
        if e.timer > 4 {
            e.timer = 0
            e.phase = 1
            e.aim = dir
            spawn_fx(.Warning, e.pos, e.pos + dir * 520, 0.9, 12, {88, 214, 141, 120})
        }
        return dir * e.speed
    case 1: // winding up
        if e.timer > 0.9 {
            e.timer = 0
            e.phase = 2
        }
        return {}
    case 2: // charge!
        if e.timer > 0.75 {
            e.timer = 0
            e.phase = 0
        }
        return e.aim * 620
    }
    return dir * e.speed
}

spawn_letter :: proc(from, dir: Vector2, damage: f32) {
    for &p in run.projectiles {
        if p.alive {
            continue
        }
        p = {}
        p.alive = true
        p.kind = .Letter
        p.owner = -1
        p.pos = from
        p.vel = dir * 210
        p.radius = 9
        p.damage = damage
        p.life = 5
        return
    }
}

// =============================================================================
// Damage and death
// =============================================================================

damage_enemy :: proc(index: int, amount: f32, owner: ^Player, dir: Vector2, knock: f32, source: Weapon) {
    e := &run.enemies[index]
    if !e.alive {
        return
    }
    damage := amount
    crit := owner != nil && rng_chance(&run.rng, crit_chance(owner))
    if crit {
        damage *= 2
    }
    // Out-bloom the Eclipse: it takes more damage the brighter you are
    if e.kind == .Boss_Eclipse {
        damage *= 1 + bloom_effective() * 0.15
    }
    if owner != nil && (e.kind == .Shadow || e.kind == .Boss_Eclipse) {
        damage *= 1 + 0.12 * f32(owner.passives[.Shadow_Quality])
    }
    damage *= 1 + 0.08 * f32(e.shred)
    if e.tilt > 0 {
        damage *= 1.3
    }
    // Mod Powers: now and then an ordinary enemy just gets banned
    banned := false
    if owner != nil && owner.passives[.Mod_Powers] > 0 && !e.elite && !is_boss(e.kind) && rng_chance(&run.rng, 0.005 * f32(owner.passives[.Mod_Powers])) {
        banned = true
        damage = max(damage, e.hp)
        spawn_fx(.Ring, e.pos, {}, 0.4, 40, {72, 201, 176, 220})
        if fx_rng_chance(0.05) {
            chat_post(MORGAN, "banned. no appeals :zap:")
        }
    }
    // DLSS Frame Generation keeps a record of your recent hits
    if owner != nil && source != .Frame_Gen {
        owner.echo[owner.echo_n % len(owner.echo)] = {e.pos, damage}
        owner.echo_n += 1
    }
    e.hp -= damage
    e.flash = 0.1
    if !is_boss(e.kind) {
        resist: f32 = e.elite ? 0.3 : 1
        e.knock += dir * knock * resist
    }
    spawn_number(e.pos + {rng_range(&fx_rng, -8, 8), -e.radius}, int(math.ceil(damage)), crit)
    audio_play(.Hit, 1, rng_range(&fx_rng, 0.9, 1.15))
    if e.hp <= 0 || banned {
        if owner != nil {
            owner.hype += 1
        }
        kill_enemy(index)
    }
}

kill_enemy :: proc(index: int) {
    e := &run.enemies[index]
    e.alive = false
    run.enemy_count -= 1
    run.kills += 1
    run.score += f64(e.xp) * 10 * f64(score_multiplier())
    audio_play(.Kill, 1, rng_range(&fx_rng, 0.9, 1.2))
    spawn_fx(.Burst, e.pos, {}, 0.35, e.radius * 1.6, fade(ENEMY_INFO[e.kind].colour, 0.8))

    spawn_gem(e.pos, e.xp)

    switch e.kind {
    case .Lurker:
        run.lurkers += 1
        save.lurker_kills += 1
        if save.lurker_kills >= 50 {
            unlock(.Lurker_Hunter)
        }
    case .Potato:
        run.potatoes += 1
        save.potato_kills += 1
        if save.potato_kills >= 100 {
            unlock(.Potato_Masher)
        }
    case .Perf_Mode:
        run.perf_kills += 1
    case .Boss_Fran:
        defeat_boss(e, .Beat_Fran)
        chat_post(FRAN, "fine. FINE. 30fps is... acceptable. for cutscenes")
    case .Boss_Pam:
        defeat_boss(e, .Beat_Pam)
        chat_post(PAM, "patch notes: Pam has been removed from the game")
    case .Boss_Eclipse:
        defeat_boss(e, .Beat_Eclipse)
        chat_post(BLOOM_BRO, "THE SUN IS BACK :sunny: :sunny: :sunny:")
    case .Shadow, .Fran30, .Patch_Scroll, .Legal:
    }

    if run.kills == 1 {
        unlock(.First_Light)
    } else if run.kills == 500 {
        unlock(.Five_Hundred)
        chat_post(HAYDEN, "500 KILLS. GOTY. CALLED IT :trophy:")
    } else if run.kills == 2000 {
        unlock(.Two_Thousand)
    }

    if e.elite {
        spawn_pickup(.GPU_Drop, e.pos)
        return
    }

    // Rare drops
    roll := rng_float(&run.rng)
    switch {
    case roll < 0.004:
        spawn_pickup(.Energy_Drink, e.pos)
    case roll < 0.0065:
        spawn_pickup(.Magnet, e.pos)
    case roll < 0.009 && run.bloom >= 3:
        spawn_pickup(.Sunglasses, e.pos)
    }
}

defeat_boss :: proc(e: ^Enemy, achievement: Achievement) {
    run.bosses_beaten += 1
    run.boss_index = -1
    unlock(achievement)
    spawn_pickup(.GPU_Drop, e.pos)
    spawn_pickup(.Energy_Drink, e.pos + {40, 0})
    spawn_fx(.Ring, e.pos, {}, 1.2, 400, {255, 240, 200, 220})
    run.score += 5000 * f64(score_multiplier())
}

nearest_visible_player :: proc(from: Vector2) -> ^Player {
    best: ^Player
    best_d: f32 = 1e12
    for &p in run.players {
        if !p.active || p.down || is_hidden(&p) {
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

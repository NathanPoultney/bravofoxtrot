package bravofoxtrot

// Bravo Canyon: a hidden first-person mini-game. Click the "drop in" pill on any
// message that mentions Halo and you are dropped into a small box canyon between
// two bases: the Receipts Department (yours) and the Legal Department (theirs).
// Steal the receipt from Legal and bring it home while Clanker drones try to serve
// you papers. Original layout and art, built from Slate's 3D primitives.

import "core:fmt"
import "core:math"
import "core:math/rand"
import "core:strings"

import slate "../slate/src"

Vector3 :: slate.Vector3

CANYON_ROUND_TIME  : f32 : 120
CANYON_EYE         : f32 : 1.7
CANYON_RADIUS      : f32 : 0.4
CANYON_STEP        : f32 : 0.6
CANYON_WALK        : f32 : 7.5
CANYON_SPRINT      : f32 : 11.5
CANYON_GRAVITY     : f32 : 24
CANYON_JUMP        : f32 : 8.5
CANYON_LOOK        : f32 : 0.0025
CANYON_FIRE_DELAY  : f32 : 0.16
CANYON_HALF_WIDTH  : f32 : 26
CANYON_HALF_LENGTH : f32 : 70
DRONE_RADIUS       : f32 : 0.85
DRONE_CHASE_RANGE  : f32 : 16
DRONE_SPEED        : f32 : 4.4
DRONE_RESPAWN      : f32 : 8
DRONE_COUNT        :: 8

HOME_Z  : f32 : 52   // Receipts Department (you)
LEGAL_Z : f32 : -52  // Legal Department (them)

SKY_TOP     :: Colour{96, 150, 214, 255}
SKY_HORIZON :: Colour{214, 196, 170, 255}
TEAM_HOME   := Colour{255, 138, 61, 255}
TEAM_LEGAL  := Colour{90, 150, 255, 255}

Canyon_Box :: struct {
    min, max: Vector3,
    colour:   Colour,
    solid:    bool,
}

Drone :: struct {
    home:    Vector3,
    pos:     Vector3,
    phase:   f32,
    orbit:   f32,
    alive:   bool,
    respawn: f32,
    hit_t:   f32,
}

Tracer :: struct {
    from, to: Vector3,
    t:        f32,
    hit:      bool,
}

Canyon :: struct {
    ready:          bool,
    camera:         slate.Camera_Handle,
    cube:           slate.Model_Handle,
    sphere:         slate.Model_Handle,
    cylinder:       slate.Model_Handle,
    plane:          slate.Model_Handle,
    boxes:          [dynamic]Canyon_Box,

    pos:            Vector3, // eye position
    yaw, pitch:     f32,
    vel_y:          f32,
    on_ground:      bool,
    fire_cooldown:  f32,
    recoil:         f32,

    drones:         [DRONE_COUNT]Drone,
    tracers:        [dynamic]Tracer,

    carrying:       bool,
    receipt_pos:    Vector3,
    time_left:      f32,
    ended:          bool,
    captures:       int,
    scrapped:       int,
    served:         int,
    banner:         string,
    banner_t:       f32,
    hurt_t:         f32,
    points:         int,
}

canyon: Canyon

// -----------------------------------------------------------------------------
// Entering / leaving
// -----------------------------------------------------------------------------

canyon_enter :: proc() {
    if !canyon.ready {
        canyon_build()
    }

    canyon.captures = 0
    canyon.scrapped = 0
    canyon.served = 0
    canyon.points = 0
    canyon.time_left = CANYON_ROUND_TIME
    canyon.ended = false
    canyon.carrying = false
    canyon.receipt_pos = {0, 1.9, LEGAL_Z - 2}
    clear(&canyon.tracers)
    canyon_spawn_player()
    for &drone, index in canyon.drones {
        canyon_reset_drone(&drone, index)
    }
    canyon_banner("BRAVO CANYON: steal the receipt from Legal")

    slate.set_active_camera(canyon.camera)
    slate.set_sun_light({-0.45, -1.0, -0.35}, {214, 204, 186, 255})
    slate.set_ambient_light({78, 84, 104, 255})
    slate.set_fog_linear(SKY_HORIZON, 45, 150)

    g.snip.active = false
    slate.set_mouse_cursor(.DEFAULT)
    g.screen = .Canyon
    platform_set_mouse_locked(true)
    unlock(.Canyon_Found)
    audio_play(.Whoosh)
}

canyon_leave :: proc() {
    platform_set_mouse_locked(false)
    if canyon.points > 0 {
        g.score += canyon.points
        g.stats.score += canyon.points
    }
    canyon.points = 0
    g.screen = .Playing
}

canyon_build :: proc() {
    canyon.cube = slate.model_create_cube("bravofoxtrot:canyon_cube")
    canyon.sphere = slate.model_create_sphere("bravofoxtrot:canyon_sphere", 0.5, 12, 16)
    canyon.cylinder = slate.model_create_cylinder("bravofoxtrot:canyon_cylinder", 0.5, 1, 12)
    canyon.plane = slate.model_create_plane("bravofoxtrot:canyon_plane", 1, 1)
    canyon.camera = slate.camera_create("bravofoxtrot:canyon_camera", {0, CANYON_EYE, HOME_Z}, {0, CANYON_EYE, 0}, 75, .Custom)

    // Fixed seed: the canyon is always the same place
    state := rand.create(0xB2A70)
    r := rand.default_random_generator(&state)
    random :: proc(gen: rand.Generator, lo, hi: f32) -> f32 {
        return lo + rand.float32(gen) * (hi - lo)
    }

    rock := proc(gen: rand.Generator) -> Colour {
        shade := rand.float32(gen) * 26
        return Colour{u8(150 + shade), u8(118 + shade * 0.8), u8(92 + shade * 0.6), 255}
    }

    add :: proc(min, max: Vector3, colour: Colour, solid := true) {
        append(&canyon.boxes, Canyon_Box{min = min, max = max, colour = colour, solid = solid})
    }

    // Cliff walls down both long sides, in uneven chunks, with a lower ledge in front
    for z := -CANYON_HALF_LENGTH; z < CANYON_HALF_LENGTH; z += 6 {
        for side in ([2]f32{-1, 1}) {
            height := random(r, 11, 20)
            inner := CANYON_HALF_WIDTH + random(r, -1.5, 0.5)
            x0 := side < 0 ? -inner - 8 : inner
            add({x0, 0, z}, {x0 + 8, height, z + 6}, rock(r))
            if rand.float32(r) < 0.45 {
                ledge := random(r, 1.2, 3.4)
                lx := side < 0 ? -inner : inner - 2.5
                add({lx, 0, z + 0.5}, {lx + 2.5, ledge, z + 5}, rock(r))
            }
        }
    }
    // End walls
    for x := -CANYON_HALF_WIDTH - 8; x < CANYON_HALF_WIDTH + 8; x += 6 {
        for end in ([2]f32{-1, 1}) {
            height := random(r, 13, 22)
            z0 := end < 0 ? -CANYON_HALF_LENGTH - 6 : CANYON_HALF_LENGTH
            add({x, 0, z0}, {x + 6, height, z0 + 6}, rock(r))
        }
    }

    // The dry creek bed winding down the middle (decoration only)
    for i in 0 ..< 28 {
        z := -CANYON_HALF_LENGTH + f32(i) * 5
        x := math.sin(z * 0.08) * 7
        add({x - 2.2, 0, z}, {x + 2.2, 0.03, z + 5.2}, {104, 128, 120, 255}, false)
    }

    // Boulders, kept clear of the bases and the middle of the creek
    placed := 0
    for placed < 18 {
        x := random(r, -CANYON_HALF_WIDTH + 3, CANYON_HALF_WIDTH - 3)
        z := random(r, -40, 40)
        if abs(x - math.sin(z * 0.08) * 7) < 3.5 {
            continue
        }
        size := random(r, 1.2, 3.2)
        tall := size * random(r, 0.6, 1.3)
        add({x - size * 0.5, 0, z - size * 0.5}, {x + size * 0.5, tall, z + size * 0.5}, Colour{128, 120, 112, 255})
        placed += 1
    }

    // A couple of crates in the middle for cover
    add({-1.2, 0, -1.2}, {1.2, 1.4, 1.2}, {120, 96, 64, 255})
    add({5, 0, 12}, {6.6, 1.2, 13.6}, {120, 96, 64, 255})
    add({-7, 0, -14}, {-5.4, 1.2, -12.4}, {120, 96, 64, 255})

    build_base(HOME_Z, 1, TEAM_HOME)
    build_base(LEGAL_Z, -1, TEAM_LEGAL)

    canyon.ready = true
}

// A small two-room bunker facing the middle of the canyon. facing = -1 when the open
// side points toward +z.
build_base :: proc(z_centre: f32, facing: f32, team: Colour) {
    add :: proc(min, max: Vector3, colour: Colour, solid := true) {
        append(&canyon.boxes, Canyon_Box{min = min, max = max, colour = colour, solid = solid})
    }
    concrete := Colour{136, 138, 134, 255}
    trim := Colour{u8(f32(team.r) * 0.6), u8(f32(team.g) * 0.6), u8(f32(team.b) * 0.6), 255}

    back := z_centre + facing * 6    // the closed side, toward the canyon end
    front := z_centre - facing * 5   // the open side, toward the middle
    zmin := min(back, front)
    zmax := max(back, front)

    // Floor slab (low enough to step onto)
    add({-7, 0, zmin}, {7, 0.45, zmax}, concrete)
    // Back wall
    bz := back - facing * 0.6
    add({-7, 0, min(back, bz)}, {7, 4.6, max(back, bz)}, concrete)
    // Side walls
    add({-7, 0, zmin}, {-6.4, 4.6, zmax}, concrete)
    add({6.4, 0, zmin}, {7, 4.6, zmax}, concrete)
    // Front pillars with a wide doorway between them
    fz := front + facing * 0.6
    add({-7, 0, min(front, fz)}, {-2.6, 4.6, max(front, fz)}, concrete)
    add({2.6, 0, min(front, fz)}, {7, 4.6, max(front, fz)}, concrete)
    // Roof
    add({-7.4, 4.6, zmin - 0.4}, {7.4, 5.2, zmax + 0.4}, trim)
    // Team-coloured stripe along the roof edge
    add({-7.4, 5.2, min(front, front - facing * 0.4) - 0.01}, {7.4, 5.5, max(front, front - facing * 0.4) + 0.01}, team, false)
    // Pedestal in the back room
    pz := z_centre + facing * 3
    add({-0.8, 0.45, pz - 0.8}, {0.8, 1.2, pz + 0.8}, trim)
    // Sandbags out front
    sz := front - facing * 3.5
    add({-5.5, 0, sz - 0.5}, {-2.5, 0.9, sz + 0.5}, {160, 146, 112, 255})
    add({2.5, 0, sz - 0.5}, {5.5, 0.9, sz + 0.5}, {160, 146, 112, 255})
}

canyon_spawn_player :: proc() {
    canyon.pos = {0, 0.45 + CANYON_EYE, HOME_Z}
    canyon.yaw = 0 // facing -z, toward Legal
    canyon.pitch = -0.04
    canyon.vel_y = 0
}

canyon_reset_drone :: proc(drone: ^Drone, index: int) {
    // Spread along the canyon, thicker near Legal's base
    t := f32(index) / f32(DRONE_COUNT - 1)
    z := LEGAL_Z + 6 + t * 70
    x := math.sin(f32(index) * 2.3) * 12
    drone.home = {x, 2.4, z}
    drone.pos = drone.home
    drone.phase = f32(index) * 1.7
    drone.orbit = 3 + f32(index % 3) * 2
    drone.alive = true
    drone.respawn = 0
    drone.hit_t = 0
}

canyon_banner :: proc(text: string) {
    canyon.banner = text
    canyon.banner_t = 2.6
}

// -----------------------------------------------------------------------------
// Update
// -----------------------------------------------------------------------------

canyon_forward :: proc() -> Vector3 {
    cp := math.cos(canyon.pitch)
    return {math.sin(canyon.yaw) * cp, math.sin(canyon.pitch), -math.cos(canyon.yaw) * cp}
}

update_canyon :: proc(dt: f32) {
    canyon.banner_t = max(canyon.banner_t - dt, 0)
    canyon.hurt_t = max(canyon.hurt_t - dt, 0)
    canyon.recoil = max(canyon.recoil - dt * 6, 0)
    for i := len(canyon.tracers) - 1; i >= 0; i -= 1 {
        canyon.tracers[i].t -= dt
        if canyon.tracers[i].t <= 0 {
            unordered_remove(&canyon.tracers, i)
        }
    }

    if slate.is_key_pressed(.ESCAPE) {
        canyon_leave()
        return
    }

    if canyon.ended {
        if !platform_is_mouse_locked() {
            return
        }
        platform_set_mouse_locked(false)
        return
    }

    locked := platform_is_mouse_locked()
    if !locked && slate.is_mouse_button_pressed(.LEFT) {
        // Web: the page grabs the pointer on this click. Desktop: grab it now.
        platform_set_mouse_locked(true)
    }

    // Look
    look := platform_look_delta()
    canyon.yaw += look.x * CANYON_LOOK
    canyon.pitch -= look.y * CANYON_LOOK
    turn: f32 = 0
    if slate.is_key_down(.LEFT) do turn -= 1
    if slate.is_key_down(.RIGHT) do turn += 1
    canyon.yaw += turn * 2.4 * dt
    tilt: f32 = 0
    if slate.is_key_down(.UP) do tilt += 1
    if slate.is_key_down(.DOWN) do tilt -= 1
    canyon.pitch = clamp(canyon.pitch + tilt * 1.6 * dt, -1.45, 1.45)

    // Move
    forward_flat := Vector3{math.sin(canyon.yaw), 0, -math.cos(canyon.yaw)}
    right := Vector3{math.cos(canyon.yaw), 0, math.sin(canyon.yaw)}
    wish := Vector3{}
    if slate.is_key_down(.W) do wish += forward_flat
    if slate.is_key_down(.S) do wish -= forward_flat
    if slate.is_key_down(.D) do wish += right
    if slate.is_key_down(.A) do wish -= right
    length := math.sqrt(wish.x * wish.x + wish.z * wish.z)
    if length > 0 {
        speed := slate.is_key_down(.LEFT_SHIFT) ? CANYON_SPRINT : CANYON_WALK
        if canyon.carrying {
            speed *= 0.85 // paperwork is heavy
        }
        wish = wish / length * speed * dt
        canyon.pos.x += wish.x
        canyon.pos.z += wish.z
    }

    if canyon.on_ground && slate.is_key_pressed(.SPACE) {
        canyon.vel_y = CANYON_JUMP
        canyon.on_ground = false
    }
    canyon.vel_y -= CANYON_GRAVITY * dt
    canyon.pos.y += canyon.vel_y * dt
    canyon_collide()

    // Shoot
    canyon.fire_cooldown = max(canyon.fire_cooldown - dt, 0)
    if locked && slate.is_mouse_button_down(.LEFT) && canyon.fire_cooldown <= 0 {
        canyon_fire()
    }

    autotest_canyon_step(dt)
    update_drones(dt)
    update_objective()

    canyon.time_left -= dt
    if canyon.time_left <= 0 {
        canyon.time_left = 0
        canyon.ended = true
        canyon.points += canyon.captures * 500 + canyon.scrapped * 50
        if canyon.scrapped >= 10 {
            unlock(.Canyon_Scrapyard)
        }
        platform_set_mouse_locked(false)
    }
}

canyon_collide :: proc() {
    feet := canyon.pos.y - CANYON_EYE
    ground: f32 = 0

    for box in canyon.boxes {
        if !box.solid {
            continue
        }
        cx := clamp(canyon.pos.x, box.min.x, box.max.x)
        cz := clamp(canyon.pos.z, box.min.z, box.max.z)
        dx := canyon.pos.x - cx
        dz := canyon.pos.z - cz
        d2 := dx * dx + dz * dz
        if d2 >= CANYON_RADIUS * CANYON_RADIUS {
            continue
        }
        if feet >= box.max.y - CANYON_STEP {
            ground = max(ground, box.max.y) // standing on it (or stepping up)
            continue
        }
        if feet + 1.85 <= box.min.y {
            continue // it's above our head (roofs)
        }
        if d2 > 0.000001 {
            d := math.sqrt(d2)
            push := CANYON_RADIUS - d
            canyon.pos.x += dx / d * push
            canyon.pos.z += dz / d * push
        } else {
            // Centre is inside the box: leave by the nearest face
            left := canyon.pos.x - box.min.x
            right := box.max.x - canyon.pos.x
            near := canyon.pos.z - box.min.z
            far := box.max.z - canyon.pos.z
            smallest := min(left, right, near, far)
            switch smallest {
            case left:  canyon.pos.x = box.min.x - CANYON_RADIUS
            case right: canyon.pos.x = box.max.x + CANYON_RADIUS
            case near:  canyon.pos.z = box.min.z - CANYON_RADIUS
            case:       canyon.pos.z = box.max.z + CANYON_RADIUS
            }
        }
    }

    canyon.pos.x = clamp(canyon.pos.x, -CANYON_HALF_WIDTH - 2, CANYON_HALF_WIDTH + 2)
    canyon.pos.z = clamp(canyon.pos.z, -CANYON_HALF_LENGTH + 1, CANYON_HALF_LENGTH - 1)

    canyon.on_ground = false
    if feet <= ground && canyon.vel_y <= 0 {
        canyon.pos.y = ground + CANYON_EYE
        canyon.vel_y = 0
        canyon.on_ground = true
    }
}

// Ray vs axis-aligned box (slab method). Returns the entry distance.
ray_box :: proc(origin, direction: Vector3, box_min, box_max: Vector3) -> (distance: f32, hit: bool) {
    t_near: f32 = -1e30
    t_far: f32 = 1e30
    for axis in 0 ..< 3 {
        if abs(direction[axis]) < 1e-6 {
            if origin[axis] < box_min[axis] || origin[axis] > box_max[axis] {
                return 0, false
            }
            continue
        }
        t1 := (box_min[axis] - origin[axis]) / direction[axis]
        t2 := (box_max[axis] - origin[axis]) / direction[axis]
        if t1 > t2 {
            t1, t2 = t2, t1
        }
        t_near = max(t_near, t1)
        t_far = min(t_far, t2)
        if t_near > t_far || t_far < 0 {
            return 0, false
        }
    }
    return max(t_near, 0), true
}

ray_sphere :: proc(origin, direction, centre: Vector3, radius: f32) -> (distance: f32, hit: bool) {
    oc := origin - centre
    b := oc.x * direction.x + oc.y * direction.y + oc.z * direction.z
    c := oc.x * oc.x + oc.y * oc.y + oc.z * oc.z - radius * radius
    disc := b * b - c
    if disc < 0 {
        return 0, false
    }
    t := -b - math.sqrt(disc)
    if t < 0 {
        return 0, false
    }
    return t, true
}

canyon_fire :: proc() {
    canyon.fire_cooldown = CANYON_FIRE_DELAY
    canyon.recoil = 1
    audio_play(.Blip)

    origin := canyon.pos
    direction := canyon_forward()
    nearest: f32 = 120

    // Floor
    if direction.y < -1e-4 {
        nearest = min(nearest, -origin.y / direction.y)
    }
    for box in canyon.boxes {
        if !box.solid {
            continue
        }
        if t, ok := ray_box(origin, direction, box.min, box.max); ok && t < nearest {
            nearest = t
        }
    }

    target := -1
    for &drone, index in canyon.drones {
        if !drone.alive {
            continue
        }
        if t, ok := ray_sphere(origin, direction, drone.pos, DRONE_RADIUS); ok && t < nearest {
            nearest = t
            target = index
        }
    }

    // Start the tracer a little below and to the right of the eye, like a held tool
    right := Vector3{math.cos(canyon.yaw), 0, math.sin(canyon.yaw)}
    muzzle := origin + right * 0.25 + Vector3{0, -0.22, 0} + direction * 0.5
    append(&canyon.tracers, Tracer{from = muzzle, to = origin + direction * nearest, t = 0.07, hit = target >= 0})

    if target >= 0 {
        drone := &canyon.drones[target]
        drone.alive = false
        drone.respawn = DRONE_RESPAWN
        canyon.scrapped += 1
        audio_play(.Pop)
    }
}

update_drones :: proc(dt: f32) {
    for &drone, index in canyon.drones {
        if !drone.alive {
            drone.respawn -= dt
            if drone.respawn <= 0 {
                canyon_reset_drone(&drone, index)
            }
            continue
        }

        drone.phase += dt
        to_player := canyon.pos - drone.pos
        distance := math.sqrt(to_player.x * to_player.x + to_player.y * to_player.y + to_player.z * to_player.z)

        // Drones only leave their beat for someone holding a receipt (or standing too close)
        chase_range := canyon.carrying ? DRONE_CHASE_RANGE * 1.6 : DRONE_CHASE_RANGE
        if distance < chase_range {
            step := DRONE_SPEED * (canyon.carrying ? 1.25 : 1.0) * dt
            drone.pos += to_player / max(distance, 0.001) * min(step, distance)
            drone.pos.y = max(drone.pos.y, 1.2)
        } else {
            goal := drone.home + Vector3{math.cos(drone.phase * 0.7) * drone.orbit, math.sin(drone.phase * 2) * 0.4, math.sin(drone.phase * 0.7) * drone.orbit}
            drone.pos += (goal - drone.pos) * min(dt * 1.5, 1)
        }

        if distance < DRONE_RADIUS + 0.7 {
            canyon_served()
            return
        }
    }
}

// A drone caught you: you've been served. Back to base, receipt goes home.
canyon_served :: proc() {
    canyon.served += 1
    canyon.hurt_t = 0.6
    if canyon.carrying {
        canyon.carrying = false
        canyon_banner("SERVED. The receipt went back to Legal.")
    } else {
        canyon_banner("SERVED. Cease and desist received.")
    }
    canyon.receipt_pos = {0, 1.9, LEGAL_Z - 2}
    canyon_spawn_player()
    // Give the player a moment: knock nearby drones back to their beat
    for &drone in canyon.drones {
        drone.pos = drone.home
    }
    audio_play(.Whoosh)
}

update_objective :: proc() {
    if !canyon.carrying {
        dx := canyon.pos.x - canyon.receipt_pos.x
        dz := canyon.pos.z - canyon.receipt_pos.z
        if dx * dx + dz * dz < 1.8 * 1.8 {
            canyon.carrying = true
            canyon_banner("GOT THE RECEIPT. Run it home!")
            audio_play(.Shutter)
        }
        return
    }

    dx := canyon.pos.x
    dz := canyon.pos.z - (HOME_Z + 3)
    if dx * dx + dz * dz < 2.2 * 2.2 {
        canyon.carrying = false
        canyon.captures += 1
        canyon.receipt_pos = {0, 1.9, LEGAL_Z - 2}
        canyon.time_left += 20
        canyon_banner(fmt.tprintf("RECEIPT FILED (%d). +20 seconds", canyon.captures))
        unlock(.Canyon_Receipt)
        spawn_confetti()
        audio_play(.Achievement)
    }
}

// -----------------------------------------------------------------------------
// Drawing
// -----------------------------------------------------------------------------

box_draw :: proc(box: Canyon_Box) {
    centre := (box.min + box.max) * 0.5
    size := box.max - box.min
    slate.draw_model_ex(canyon.cube, centre, {0, 1, 0}, 0, size, box.colour)
}

draw_canyon :: proc() {
    slate.draw_rectangle_gradient_vertical(Rectangle{0, 0, f32(VIRTUAL_W), f32(VIRTUAL_H)}, SKY_TOP, SKY_HORIZON)

    eye := canyon.pos + Vector3{0, canyon.recoil * 0.02, 0}
    slate.camera_set_position(canyon.camera, eye, true)
    slate.camera_set_target(canyon.camera, eye + canyon_forward(), true)
    slate.update_lighting_shader()

    // The 2D layout scale lives on rlgl's matrix stack; 3D mode rewrites the modelview
    // matrix, so step out of the layout scale for the 3D pass and back in for the HUD.
    end_layout_scale()
    slate.begin_camera(canyon.camera)

    slate.draw_model_ex(canyon.plane, {0, 0, 0}, {0, 1, 0}, 0, {CANYON_HALF_WIDTH * 2 + 20, 1, CANYON_HALF_LENGTH * 2 + 16}, {150, 160, 104, 255})
    for box in canyon.boxes {
        box_draw(box)
    }

    // The sun, for the bloom setting to have something to work with
    slate.draw_sphere({-60, 90, -120}, 9, {255, 250, 220, 255})

    // Drop-off marker at home, glowing in team colours (unlit so it blooms)
    pulse := 0.5 + 0.5 * sin32(g.time * 4)
    home_marker := Colour{TEAM_HOME.r, TEAM_HOME.g, TEAM_HOME.b, u8(120 + 100 * pulse)}
    slate.draw_cylinder({0, 1.21, HOME_Z + 3}, 1.1, 1.1, 0.05, 20, home_marker)

    // The receipt: a glowing slip of paper, bobbing and spinning
    if !canyon.carrying {
        bob := sin32(g.time * 2.5) * 0.15
        spin := g.time * 90
        slate.draw_model_ex(canyon.cube, canyon.receipt_pos + {0, bob, 0}, {0, 1, 0}, spin, {0.7, 0.9, 0.06}, {255, 255, 255, 255})
        slate.draw_cube(canyon.receipt_pos + {0, bob, 0}, 0.75, 0.95, 0.02, {255, 252, 235, 255})
    }

    // Clanker drones: a grey ball with a red eye that tracks you
    for drone in canyon.drones {
        if !drone.alive {
            continue
        }
        slate.draw_model_ex(canyon.sphere, drone.pos, {0, 1, 0}, 0, {DRONE_RADIUS * 2, DRONE_RADIUS * 1.7, DRONE_RADIUS * 2}, {120, 126, 138, 255})
        to_player := canyon.pos - drone.pos
        distance := max(math.sqrt(to_player.x * to_player.x + to_player.y * to_player.y + to_player.z * to_player.z), 0.001)
        eye_pos := drone.pos + to_player / distance * (DRONE_RADIUS * 0.92)
        slate.draw_sphere(eye_pos, 0.22, {255, 40, 40, 255})
        // Little legal briefcase hanging underneath
        slate.draw_cube(drone.pos - {0, DRONE_RADIUS + 0.25, 0}, 0.55, 0.35, 0.18, {70, 50, 36, 255})
    }

    for tracer in canyon.tracers {
        colour := tracer.hit ? Colour{255, 120, 80, 255} : Colour{255, 230, 160, 255}
        slate.draw_line_3d(tracer.from, tracer.to, colour)
        slate.draw_sphere(tracer.to, 0.08, colour)
    }

    slate.end_camera()
    begin_layout_scale()

    draw_canyon_hud()
}

draw_canyon_hud :: proc() {
    w := f32(VIRTUAL_W)
    h := f32(VIRTUAL_H)

    if canyon.hurt_t > 0 {
        slate.draw_rectangle(Rectangle{0, 0, w, h}, {220, 40, 40, u8(canyon.hurt_t / 0.6 * 120)})
    }

    // Crosshair
    centre := Vector2{w * 0.5, h * 0.5}
    gap := 5 + canyon.recoil * 6
    slate.draw_rectangle(Rectangle{centre.x - gap - 9, centre.y - 1, 9, 2}, {255, 255, 255, 220})
    slate.draw_rectangle(Rectangle{centre.x + gap, centre.y - 1, 9, 2}, {255, 255, 255, 220})
    slate.draw_rectangle(Rectangle{centre.x - 1, centre.y - gap - 9, 2, 9}, {255, 255, 255, 220})
    slate.draw_rectangle(Rectangle{centre.x - 1, centre.y + gap, 2, 9}, {255, 255, 255, 220})

    // Top bar
    slate.draw_rectangle_rounded(Rectangle{20, 18, 360, 74}, 0.2, 8, {10, 12, 16, 170})
    draw_label(font_black, "BRAVO CANYON", {36, 28}, 20, COL_ACCENT)
    seconds := int(math.ceil(canyon.time_left))
    draw_label(font_bold, fmt.tprintf("%d:%02d", seconds / 60, seconds % 60), {300, 28}, 20, canyon.time_left < 15 ? COL_BAD : COL_TEXT)
    draw_label(font_regular, fmt.tprintf("receipts filed %d   |   clankers scrapped %d", canyon.captures, canyon.scrapped), {36, 60}, 15, COL_DIM)

    objective := canyon.carrying ? "Bring the receipt home to the orange base" : "Steal the receipt from Legal's blue base"
    text_centred(font_bold, objective, {w * 0.5, 24}, 18, canyon.carrying ? COL_GOOD : COL_TEXT)
    if canyon.carrying {
        slate.draw_rectangle_rounded(Rectangle{w * 0.5 - 70, 52, 140, 26}, 0.4, 8, {255, 252, 235, 230})
        text_centred(font_black, "RECEIPT IN HAND", {w * 0.5, 55}, 14, {40, 30, 20, 255})
    }

    if canyon.banner_t > 0 {
        alpha := u8(clamp(canyon.banner_t / 0.4, 0, 1) * 255)
        text_centred(font_black, canyon.banner, {w * 0.5 + 2, h * 0.3 + 2}, 30, {0, 0, 0, alpha / 2})
        text_centred(font_black, canyon.banner, {w * 0.5, h * 0.3}, 30, {255, 255, 255, alpha})
    }

    draw_label(font_regular, "WASD move  |  Shift sprint  |  Space jump  |  mouse or arrows look  |  click fire  |  Esc back to #bravofoxtrot", {20, h - 30}, 14, {255, 255, 255, 200})

    if canyon.ended {
        dim_screen(150)
        panel(Rectangle{w * 0.5 - 260, h * 0.5 - 150, 520, 300})
        text_centred(font_black, "Round over", {w * 0.5, h * 0.5 - 126}, 30, COL_TEXT)
        text_centred(font_regular, fmt.tprintf("Receipts filed: %d (x500)", canyon.captures), {w * 0.5, h * 0.5 - 74}, 18, COL_TEXT)
        text_centred(font_regular, fmt.tprintf("Clankers scrapped: %d (x50)", canyon.scrapped), {w * 0.5, h * 0.5 - 46}, 18, COL_TEXT)
        text_centred(font_regular, fmt.tprintf("Times served: %d", canyon.served), {w * 0.5, h * 0.5 - 18}, 18, COL_DIM)
        text_centred(font_bold, fmt.tprintf("+%d pts to today's score", canyon.points), {w * 0.5, h * 0.5 + 16}, 20, COL_GOOD)
        if button(Rectangle{w * 0.5 - 230, h * 0.5 + 70, 220, 46}, "Again") {
            canyon_enter()
        }
        if button(Rectangle{w * 0.5 + 10, h * 0.5 + 70, 220, 46}, "Back to #bravofoxtrot", true) {
            canyon_leave()
        }
    } else if !platform_is_mouse_locked() {
        slate.draw_rectangle_rounded(Rectangle{w * 0.5 - 170, h * 0.5 + 40, 340, 40}, 0.4, 8, {10, 12, 16, 200})
        text_centred(font_bold, "Click to look around", {w * 0.5, h * 0.5 + 49}, 18, COL_TEXT)
    }
}

// -----------------------------------------------------------------------------
// The way in: any message that mentions Halo grows a "drop in" button
// -----------------------------------------------------------------------------

mentions_halo :: proc(message: ^Message) -> bool {
    if message.state == .Deleted || message.takedown || message.author == AUTHOR_ACHIEVEBOT {
        return false
    }
    lower := strings.to_lower(message.text, context.temp_allocator)
    return contains_word(lower, "halo")
}

// Sits in the message's header row, right after the timestamp (and ARCHIVED stamp)
portal_rect :: proc(message: ^Message) -> Rectangle {
    name_w, _ := slate.measure_text(font_bold, author_name(message.author), NAME_SIZE)
    x := TEXT_X + name_w + 8
    if is_bot(message.author) {
        x += 40
    }
    clock_w, _ := slate.measure_text(font_regular, format_clock(message.minute), 13)
    x += clock_w + 10
    if message.state == .Quoted {
        x += 84
    }
    return Rectangle{x, message.y + 6, 116, 24}
}

// The whole message (not just the button) is clickable
message_rect :: proc(message: ^Message) -> Rectangle {
    return Rectangle{FEED_X, message.y, FEED_W, message.height}
}

halo_message_at :: proc(point: Vector2) -> bool {
    if !point_in_rect(point, feed_rect()) {
        return false
    }
    for &message in current_view_messages() {
        if mentions_halo(&message) && point_in_rect(point, message_rect(&message)) {
            return true
        }
    }
    return false
}

draw_portal_button :: proc(message: ^Message, y_offset: f32) {
    rect := portal_rect(message)
    rect.y += y_offset
    hovered := point_in_rect(g.mouse, portal_rect(message)) && !g.snip.active
    pulse := 0.5 + 0.5 * sin32(g.time * 5)
    fill := hovered ? Colour{110, 180, 255, 255} : Colour{40, 70, 110, u8(180 + 60 * pulse)}
    slate.draw_rectangle_rounded(rect, 0.45, 8, fill)
    slate.draw_rectangle_rounded_outline(rect, 0.45, 8, 1, COL_LINK)
    text_centred(font_bold, "drop in >", {rect.x + rect.width * 0.5, rect.y + 3}, 15, hovered ? Colour{10, 20, 30, 255} : COL_TEXT)
    if point_in_rect(g.mouse, message_rect(message)) && !g.snip.active {
        draw_label(font_regular, "click the message to drop in", {rect.x + rect.width + 10, rect.y + 5}, 13, COL_LINK)
    }
}

// Returns true (and launches the canyon) when this click landed on a "drop in" button
canyon_portal_click :: proc() -> bool {
    if !point_in_rect(g.mouse, feed_rect()) {
        return false
    }
    for &message in current_view_messages() {
        if mentions_halo(&message) && point_in_rect(g.mouse, portal_rect(&message)) {
            canyon_enter()
            return true
        }
    }
    return false
}

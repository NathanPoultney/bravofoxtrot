package bloomsurvivors

import "core:fmt"
import "core:math"

import slate "../slate/src"

Colour :: slate.Colour
Vector2 :: slate.Vector2
Rectangle :: slate.Rectangle

// =============================================================================
// Layout (virtual 1280x720 canvas)
// =============================================================================

VIRTUAL_W :: 1280
VIRTUAL_H :: 720
SCREEN_CENTRE :: Vector2{f32(VIRTUAL_W) * 0.5, f32(VIRTUAL_H) * 0.5}

// =============================================================================
// Palette (the same original dark chat theme as Don't Quote Me On That)
// =============================================================================

COL_BG :: Colour{26, 29, 33, 255}
COL_FLOOR :: Colour{20, 23, 28, 255}
COL_FLOOR_LINE :: Colour{30, 34, 40, 255}
COL_PANEL :: Colour{34, 38, 44, 255}
COL_LINE :: Colour{74, 80, 90, 255}
COL_TEXT :: Colour{220, 223, 228, 255}
COL_DIM :: Colour{140, 146, 156, 255}
COL_ACCENT :: Colour{255, 138, 61, 255}
COL_GOOD :: Colour{88, 214, 141, 255}
COL_BAD :: Colour{236, 92, 92, 255}
COL_WARN :: Colour{247, 200, 80, 255}
COL_LINK :: Colour{110, 180, 255, 255}
COL_SUN :: Colour{255, 226, 120, 255}

// =============================================================================
// The #bravofoxtrot cast (fictional, shared with the first game)
// =============================================================================

Member :: struct {
    name:     string,
    initials: string,
    colour:   Colour,
}

CAST := [?]Member {
    {"Leaky Lenny", "LL", {236, 112, 99, 255}},
    {"Patch Notes Pam", "PP", {93, 173, 226, 255}},
    {"FrameRate Fran", "FF", {88, 214, 141, 255}},
    {"Bloom Bro", "BB", {247, 220, 111, 255}},
    {"Hype Train Hayden", "HH", {187, 143, 206, 255}},
    {"Actually Andy", "AA", {245, 176, 65, 255}},
    {"Lurker Lou", "LO", {149, 165, 166, 255}},
    {"Mod Morgan", "MM", {72, 201, 176, 255}},
}

LENNY :: 0
PAM :: 1
FRAN :: 2
BLOOM_BRO :: 3
HAYDEN :: 4
ANDY :: 5
LOU :: 6
MORGAN :: 7
AUTHOR_ACHIEVEBOT :: -1
AUTHOR_LEGAL :: -2
AUTHOR_SYSTEM :: -3

// =============================================================================
// Screens and global state
// =============================================================================

Screen :: enum {
    Title,
    Effects_Prompt,
    Playing,
    Level_Up,
    Paused,
    Results,
    Settings,
    Achievements,
    Online,
    Join_Code,
    Lobby,
}

// Menu navigation pressed this frame, from the keyboard or any gamepad
Nav :: struct {
    up, down, left, right: bool,
    confirm, back, pause:  bool,
}

Game :: struct {
    screen:          Screen,
    settings_return: Screen,
    time:            f32, // UI clock, always running
    real_time:       f32,
    mouse:           Vector2,
    mouse_moved:     bool,
    last_mouse:      Vector2,
    nav:             Nav,
    menu_index:      int,
    menu_count:      int,
    scroll:          f32,
}

g: Game

font_regular: slate.Font_Handle
font_bold: slate.Font_Handle
font_black: slate.Font_Handle

game_init :: proc() {
    font_regular = slate.get_font_handle("bloomsurvivors:lato_regular") or_else slate.get_default_font_handle()
    font_bold = slate.get_font_handle("bloomsurvivors:lato_bold") or_else font_regular
    font_black = slate.get_font_handle("bloomsurvivors:lato_black") or_else font_bold

    save_load()
    bloom_init()
    emoji_init()
    audio_init()

    g.screen = save.asked_effects ? .Title : .Effects_Prompt
}

set_screen :: proc(screen: Screen) {
    g.screen = screen
    g.menu_index = 0
    g.scroll = 0
}

// =============================================================================
// Random numbers. The run has its own seeded generator so a run could one day
// be replayed (or simulated in lockstep on several machines).
// =============================================================================

Rng :: struct {
    state: u32,
}

rng_seed :: proc(rng: ^Rng, seed: u32) {
    rng.state = seed == 0 ? 0x9e3779b9 : seed
}

rng_next :: proc(rng: ^Rng) -> u32 {
    x := rng.state
    x ~= x << 13
    x ~= x >> 17
    x ~= x << 5
    rng.state = x
    return x
}

// [0, 1)
rng_float :: proc(rng: ^Rng) -> f32 {
    return f32(rng_next(rng) >> 8) / f32(1 << 24)
}

rng_range :: proc(rng: ^Rng, lo, hi: f32) -> f32 {
    return lo + (hi - lo) * rng_float(rng)
}

rng_int :: proc(rng: ^Rng, n: int) -> int {
    if n <= 0 {
        return 0
    }
    return int(rng_next(rng) % u32(n))
}

rng_chance :: proc(rng: ^Rng, p: f32) -> bool {
    return rng_float(rng) < p
}

// Cosmetic randomness (particles, chat timing) that doesn't affect the simulation
fx_rng: Rng = {0x2545f491}

// =============================================================================
// Small maths helpers
// =============================================================================

length :: proc(v: Vector2) -> f32 {
    return math.sqrt(v.x * v.x + v.y * v.y)
}

length_sq :: proc(v: Vector2) -> f32 {
    return v.x * v.x + v.y * v.y
}

normalise :: proc(v: Vector2) -> Vector2 {
    l := length(v)
    if l < 0.0001 {
        return {}
    }
    return v / l
}

from_angle :: proc(angle: f32) -> Vector2 {
    return {math.cos(angle), math.sin(angle)}
}

// Distance from p to the segment a-b
segment_distance :: proc(p, a, b: Vector2) -> f32 {
    ab := b - a
    t := clamp(((p.x - a.x) * ab.x + (p.y - a.y) * ab.y) / max(length_sq(ab), 0.0001), 0, 1)
    return length(p - (a + ab * t))
}

ease_out :: proc(t: f32) -> f32 {
    x := clamp(t, 0, 1)
    return 1 - (1 - x) * (1 - x) * (1 - x)
}

point_in_rect :: proc(p: Vector2, r: Rectangle) -> bool {
    return p.x >= r.x && p.y >= r.y && p.x <= r.x + r.width && p.y <= r.y + r.height
}

fade :: proc(colour: Colour, alpha: f32) -> Colour {
    c := colour
    c.a = u8(clamp(f32(colour.a) * alpha, 0, 255))
    return c
}

lerp_colour :: proc(a, b: Colour, t: f32) -> Colour {
    k := clamp(t, 0, 1)
    return {
        u8(math.lerp(f32(a.r), f32(b.r), k)),
        u8(math.lerp(f32(a.g), f32(b.g), k)),
        u8(math.lerp(f32(a.b), f32(b.b), k)),
        u8(math.lerp(f32(a.a), f32(b.a), k)),
    }
}

format_clock :: proc(seconds: f32, buf: []u8) -> string {
    s := int(seconds)
    return fmt.bprintf(buf, "%02d:%02d", s / 60, s % 60)
}

sin32 :: proc(x: f32) -> f32 {
    return math.sin(x)
}

package bloomsurvivors

// =============================================================================
// Content tables: weapons and passives (graphics settings), enemies (people who
// hate bloom). All names here are original jokes from the #bravofoxtrot channel.
// =============================================================================

MAX_LEVEL :: 5
MAX_WEAPON_SLOTS :: 6
MAX_PASSIVE_SLOTS :: 6

// What a graphics setting is called at each upgrade level
QUALITY_NAMES := [MAX_LEVEL + 1]string{"Off", "Low", "Medium", "High", "Ultra", "Psycho"}

Weapon :: enum u8 {
    Bloom_Aura,
    Lens_Flare,
    God_Rays,
    Ray_Tracing,
    Chromatic,
    Motion_Blur,
    Film_Grain,
    Screen_Shake,
}

Passive :: enum u8 {
    Exposure,
    Render_Distance,
    Frame_Rate,
    Resolution_Scale,
    V_Sync,
    HDR,
    Texture_Quality,
}

Weapon_Info :: struct {
    name:        string,
    description: string,
    colour:      Colour,
    // Evolution: max this weapon and its partner passive, then open a GPU drop
    evolves:     bool,
    partner:     Passive,
    evolution:   string,
    evo_blurb:   string,
}

WEAPON_INFO := [Weapon]Weapon_Info {
    .Bloom_Aura = {
        "Bloom Aura", "A damaging glow around you. Touch grass? Touch glow.", {255, 226, 120, 255},
        true, .Exposure, "Staring Into The Sun", "A huge aura, and the sun itself occasionally fills the screen.",
    },
    .Lens_Flare = {
        "Lens Flare", "Throws flare discs at the nearest enemy. They pierce.", {140, 210, 255, 255},
        true, .Frame_Rate, "J.J. Mode", "Flares everywhere. Every direction. All the time.",
    },
    .God_Rays = {"God Rays", "Beams of light sweep around you.", {255, 244, 200, 255}, false, .Exposure, "", ""},
    .Ray_Tracing = {
        "Ray Tracing", "A beam that bounces between enemies. (raytraced)", {120, 255, 200, 255},
        true, .HDR, "Path Tracing", "The beam never really stops bouncing.",
    },
    .Chromatic = {"Chromatic Aberration", "Red, green and blue copies of you orbit and hit things.", {255, 120, 200, 255}, false, .Exposure, "", ""},
    .Motion_Blur = {"Motion Blur", "Leaves a damaging smear wherever you move.", {180, 160, 255, 255}, false, .Exposure, "", ""},
    .Film_Grain = {"Film Grain", "Specks of cinematic noise explode on nearby enemies.", {230, 200, 160, 255}, false, .Exposure, "", ""},
    .Screen_Shake = {"Screen Shake", "A periodic shockwave that knocks everything back.", {255, 150, 110, 255}, false, .Exposure, "", ""},
}

Passive_Info :: struct {
    name:        string,
    description: string,
    max_name:    string, // what level 5 is called, if not "Psycho"
}

PASSIVE_INFO := [Passive]Passive_Info {
    .Exposure         = {"Exposure", "+10% damage per level.", ""},
    .Render_Distance  = {"Render Distance", "+30% lumen pickup range per level.", "Infinite (lies)"},
    .Frame_Rate       = {"Frame Rate", "+8% move and projectile speed per level.", "Uncapped (Fran approves)"},
    .Resolution_Scale = {"Resolution Scale", "+10% area per level.", "8K (upscaled)"},
    .V_Sync           = {"V-Sync", "-8% weapon cooldowns per level.", ""},
    .HDR              = {"HDR", "+5% critical hit chance per level. Crits deal double.", "HDR10000"},
    .Texture_Quality  = {"Texture Quality", "+20 max HP and a little regeneration per level.", ""},
}

// -----------------------------------------------------------------------------
// Enemies
// -----------------------------------------------------------------------------

Enemy_Kind :: enum u8 {
    Shadow,
    Potato,
    Perf_Mode,
    Fran30,
    Lurker,
    Patch_Scroll,
    Legal,
    Boss_Fran,
    Boss_Pam,
    Boss_Eclipse,
}

Enemy_Info :: struct {
    name:   string,
    emoji:  string, // "" = drawn with shapes
    hp:     f32,
    speed:  f32,
    radius: f32,
    damage: f32,
    xp:     int,
    colour: Colour,
}

ENEMY_INFO := [Enemy_Kind]Enemy_Info {
    .Shadow       = {"Shadow", "", 9, 72, 13, 7, 1, {38, 28, 58, 255}},
    .Potato       = {"Potato PC", "potato", 40, 46, 17, 11, 3, {200, 160, 100, 255}},
    .Perf_Mode    = {"Performance Mode", "", 7, 150, 11, 6, 1, {88, 214, 141, 255}},
    .Fran30       = {"30fps Fran", "snail", 26, 120, 14, 9, 2, {88, 214, 141, 255}},
    .Lurker       = {"Lurker Lou", "ghost", 22, 88, 14, 9, 2, {200, 210, 220, 255}},
    .Patch_Scroll = {"Patch Notes", "scroll", 24, 64, 15, 4, 3, {93, 173, 226, 255}},
    .Legal        = {"Legal Letter", "scales", 60, 52, 18, 10, 6, {200, 200, 210, 255}},
    .Boss_Fran    = {"FrameRate Fran", "", 2200, 92, 40, 22, 80, {88, 214, 141, 255}},
    .Boss_Pam     = {"Patch Notes Pam", "", 5200, 74, 44, 26, 120, {93, 173, 226, 255}},
    .Boss_Eclipse = {"The Eclipse", "new_moon", 14000, 64, 58, 34, 250, {60, 40, 90, 255}},
}

is_boss :: proc(kind: Enemy_Kind) -> bool {
    return kind >= .Boss_Fran
}

// -----------------------------------------------------------------------------
// Run timing
// -----------------------------------------------------------------------------

RUN_LENGTH : f32 : 15 * 60
BOSS_TIMES := [3]f32{5 * 60, 10 * 60, 14 * 60}
BOSS_KINDS := [3]Enemy_Kind{.Boss_Fran, .Boss_Pam, .Boss_Eclipse}

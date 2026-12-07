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
    Ambient_Occlusion,
    Anti_Aliasing,
    Depth_Of_Field,
    Tessellation,
    Frame_Gen,
    Reflections,
    Volumetric_Fog,
    Hype_Train,
    The_Leak,
    Well_Actually,
}

Passive :: enum u8 {
    Exposure,
    Render_Distance,
    Frame_Rate,
    Resolution_Scale,
    V_Sync,
    HDR,
    Texture_Quality,
    Field_Of_View,
    Shadow_Quality,
    Draw_Calls,
    Shader_Precompile,
    Input_Lag,
    Ray_Bounces,
    Lurker_Mode,
    Mod_Powers,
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
    .God_Rays = {
        "God Rays", "Beams of light sweep around you.", {255, 244, 200, 255},
        true, .Field_Of_View, "Volumetric Godrays", "The beams reach the edge of the screen.",
    },
    .Ray_Tracing = {
        "Ray Tracing", "A beam that bounces between enemies. (raytraced)", {120, 255, 200, 255},
        true, .HDR, "Path Tracing", "The beam never really stops bouncing.",
    },
    .Chromatic = {
        "Chromatic Aberration", "Red, green and blue copies of you orbit and hit things.", {255, 120, 200, 255},
        true, .Draw_Calls, "RGB Gaming", "Your copies leave damaging rainbow trails.",
    },
    .Motion_Blur = {
        "Motion Blur", "Leaves a damaging smear wherever you move.", {180, 160, 255, 255},
        true, .Frame_Rate, "Cinematic 24fps", "Your smear freezes enemies mid-stutter.",
    },
    .Film_Grain = {
        "Film Grain", "Specks of cinematic noise explode on nearby enemies.", {230, 200, 160, 255},
        true, .Resolution_Scale, "Analog Horror", "The grain becomes lingering static that covers whole areas.",
    },
    .Screen_Shake = {
        "Screen Shake", "A periodic shockwave that knocks everything back.", {255, 150, 110, 255},
        true, .Input_Lag, "Earthquake Mode", "Every shockwave comes with two aftershocks.",
    },
    .Ambient_Occlusion = {
        "Ambient Occlusion", "Dark halos settle on the biggest crowds. The bigger the crowd, the more it hurts.", {150, 130, 190, 255},
        false, .Exposure, "", "",
    },
    .Anti_Aliasing = {
        "Anti-Aliasing (MSAA x8)", "Smooths the jaggies on the toughest enemy nearby. Each hit strips armour.", {200, 230, 255, 255},
        false, .Exposure, "", "",
    },
    .Depth_Of_Field = {
        "Depth of Field", "Everything outside your focus goes blurry and slows down.", {170, 200, 240, 255},
        true, .Shadow_Quality, "Tilt-Shift", "Blurry enemies shrink into miniatures: pushed away and easier to hurt.",
    },
    .Tessellation = {
        "Tessellation", "Fires a shard that splits into smaller shards on every hit. They split too.", {120, 220, 170, 255},
        false, .Exposure, "", "",
    },
    .Frame_Gen = {
        "DLSS Frame Generation", "Every few seconds, replays your recent hits as AI-generated frames.", {118, 185, 0, 255},
        false, .Exposure, "", "",
    },
    .Reflections = {
        "Screen Space Reflections", "A mirror copy of you trails behind and throws its own flares.", {170, 230, 255, 255},
        false, .Exposure, "", "",
    },
    .Volumetric_Fog = {
        "Volumetric Fog", "A slow cloud follows you. Enemies inside take damage and lose track of you.", {190, 200, 215, 255},
        false, .Exposure, "", "",
    },
    .Hype_Train = {
        "Hype Train", "Hayden's train circles you. Every recent kill makes it faster and harder hitting.", {187, 143, 206, 255},
        false, .Exposure, "", "",
    },
    .The_Leak = {
        "The Leak", "Leaky Lenny drops leaked screenshots. Enemies stop to read them, and get hurt.", {236, 112, 99, 255},
        false, .Exposure, "", "",
    },
    .Well_Actually = {
        "Well, Actually", "Andy corrects whoever hurt you last, for double damage.", {245, 176, 65, 255},
        false, .Exposure, "", "",
    },
}

Passive_Info :: struct {
    name:        string,
    description: string,
    max_name:    string, // what level 5 is called, if not "Psycho"
}

PASSIVE_INFO := [Passive]Passive_Info {
    .Exposure          = {"Exposure", "+10% damage per level.", ""},
    .Render_Distance   = {"Render Distance", "+30% lumen pickup range per level.", "Infinite (lies)"},
    .Frame_Rate        = {"Frame Rate", "+8% move and projectile speed per level.", "Uncapped (Fran approves)"},
    .Resolution_Scale  = {"Resolution Scale", "+10% area per level.", "8K (upscaled)"},
    .V_Sync            = {"V-Sync", "-8% weapon cooldowns per level.", ""},
    .HDR               = {"HDR", "+5% critical hit chance per level. Crits deal double.", "HDR10000"},
    .Texture_Quality   = {"Texture Quality", "+20 max HP and a little regeneration per level.", ""},
    .Field_Of_View     = {"Field of View", "Zooms out 6% per level, so you see more.", "Fish-eye"},
    .Shadow_Quality    = {"Shadow Quality", "Shadows (the enemy) take +12% damage from you per level.", "Raytraced shadows"},
    .Draw_Calls        = {"Draw Calls", "+1 projectile on projectile weapons every other level.", "Batched"},
    .Shader_Precompile = {"Shader Precompile", "Up to +40% attack speed for 10 seconds after each pick.", "Stutter-free"},
    .Input_Lag         = {"Input Lag", "When something hits you, a delayed counter-pulse hits back.", "0ms (lies)"},
    .Ray_Bounces       = {"Ray Bounces", "+1 bounce or pierce on everything per level.", "Infinite (path traced)"},
    .Lurker_Mode       = {"Lurker Mode", "Stand still and enemies lose track of you for a moment.", "Invisible"},
    .Mod_Powers        = {"Mod Powers", "Each hit has a small chance to ban an ordinary enemy outright.", "Permaban"},
}

// Cursed and co-op cards: one-off picks rather than levelled settings
Special :: enum u8 {
    Uncap_Bloom,
    Day_One_Patch,
    Pre_Order_Bonus,
    Early_Access,
    Season_Pass,
    Performance_Mode,
    Screen_Share,
    Party_Chat,
    Revive_Token,
    Crossplay,
}

Special_Info :: struct {
    name:        string,
    description: string,
    cursed:      bool,
    coop:        bool,
    once:        bool, // can only be taken once per player
}

SPECIAL_INFO := [Special]Special_Info {
    .Uncap_Bloom      = {"Uncap Bloom", "+1 bloom tier now, and the bigger score multiplier. It gets brighter too (within your comfort settings).", true, false, false},
    .Day_One_Patch    = {"Day-One Patch", "Re-rolls all your weapon levels at random, with +2 levels in total. Your best weapon might get nerfed.", true, false, false},
    .Pre_Order_Bonus  = {"Pre-Order Bonus", "A GPU drop right now. Your next 2 level-ups only offer 2 cards.", true, false, false},
    .Early_Access     = {"Early Access", "A random new weapon at High. It crashes (switches off) for 3 seconds every 30.", true, false, true},
    .Season_Pass      = {"Season Pass", "A free upgrade every 60 seconds. Each one costs 25% of the lumens in the bar.", true, false, true},
    .Performance_Mode = {"Performance Mode", "+30% speed and attack rate. Bloom drops to Low for everyone, and the multiplier with it.", true, false, true},
    .Screen_Share     = {"Screen Share", "Your Bloom Aura also surrounds the nearest teammate.", false, true, true},
    .Party_Chat       = {"Party Chat", "Every level-up gives you 5 seconds of +20% damage, +10% per teammate.", false, true, true},
    .Revive_Token     = {"Revive Token", "Stand next to a downed teammate and they get up 3x faster.", false, true, true},
    .Crossplay        = {"Crossplay", "Copies one weapon level from the teammate furthest from you.", false, true, false},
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

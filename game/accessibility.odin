package bravofoxtrot

// =============================================================================
// Colour-blind modes: swap the colours that carry meaning (good/bad crops,
// warnings, links, the canyon teams) for sets that stay distinct.
// =============================================================================

Colour_Mode :: struct {
    name:   string,
    blurb:  string,
    accent: Colour,
    good:   Colour,
    bad:    Colour,
    warn:   Colour,
    link:   Colour,
    home:   Colour,
    legal:  Colour,
}

COLOUR_MODES := [?]Colour_Mode {
    {"Off", "The default palette.",
        {255, 138, 61, 255}, {88, 214, 141, 255}, {236, 92, 92, 255}, {247, 200, 80, 255}, {110, 180, 255, 255}, {255, 138, 61, 255}, {90, 150, 255, 255}},
    {"Protanopia", "Red-weak: good is blue, bad is orange.",
        {204, 121, 167, 255}, {86, 180, 233, 255}, {230, 159, 0, 255}, {240, 228, 66, 255}, {150, 170, 255, 255}, {230, 159, 0, 255}, {86, 180, 233, 255}},
    {"Deuteranopia", "Green-weak: good is blue, bad is amber.",
        {220, 130, 200, 255}, {40, 160, 255, 255}, {255, 176, 0, 255}, {255, 240, 120, 255}, {160, 175, 255, 255}, {255, 176, 0, 255}, {40, 160, 255, 255}},
    {"Tritanopia", "Blue-weak: good is teal, bad is pink-red.",
        {255, 110, 90, 255}, {64, 200, 200, 255}, {240, 70, 110, 255}, {255, 150, 190, 255}, {200, 205, 230, 255}, {240, 70, 110, 255}, {64, 200, 200, 255}},
    {"High contrast", "No hue needed: good is white, bad is dark grey.",
        {255, 255, 255, 255}, {255, 255, 255, 255}, {120, 120, 120, 255}, {225, 225, 225, 255}, {200, 200, 200, 255}, {245, 245, 245, 255}, {90, 90, 90, 255}},
}

apply_colour_mode :: proc() {
    mode := COLOUR_MODES[clamp(save.colour_mode, 0, len(COLOUR_MODES) - 1)]
    COL_ACCENT = mode.accent
    COL_GOOD = mode.good
    COL_BAD = mode.bad
    COL_WARN = mode.warn
    COL_LINK = mode.link
    TEAM_HOME = mode.home
    TEAM_LEGAL = mode.legal
}

set_colour_mode :: proc(index: int) {
    save.colour_mode = (index + len(COLOUR_MODES)) % len(COLOUR_MODES)
    apply_colour_mode()
    save_write()
}

with_alpha :: proc(colour: Colour, alpha: u8) -> Colour {
    return {colour.r, colour.g, colour.b, alpha}
}

darken :: proc(colour: Colour, amount: f32) -> Colour {
    return {u8(f32(colour.r) * amount), u8(f32(colour.g) * amount), u8(f32(colour.b) * amount), colour.a}
}

mix :: proc(a, b: Colour, t: f32) -> Colour {
    return {
        u8(f32(a.r) + (f32(b.r) - f32(a.r)) * t),
        u8(f32(a.g) + (f32(b.g) - f32(a.g)) * t),
        u8(f32(a.b) + (f32(b.b) - f32(a.b)) * t),
        a.a,
    }
}

// =============================================================================
// Message speed: how fast the channel posts, and how long quotable messages
// stay up before they're edited or deleted.
// =============================================================================

Message_Speed :: struct {
    name:  string,
    blurb: string,
    rate:  f32,
}

MESSAGE_SPEEDS := [?]Message_Speed {
    {"Slower", "fewer messages, longer to snip", 0.65},
    {"Normal", "the channel as intended", 1.0},
    {"Faster", "more messages, shorter fuses", 1.4},
}

// save.message_pace is -1/0/+1 so older saves (no field) land on Normal
message_speed_index :: proc() -> int {
    return clamp(save.message_pace + 1, 0, len(MESSAGE_SPEEDS) - 1)
}

message_rate :: proc() -> f32 {
    return MESSAGE_SPEEDS[message_speed_index()].rate
}

set_message_speed :: proc(index: int) {
    save.message_pace = clamp(index, 0, len(MESSAGE_SPEEDS) - 1) - 1
    save_write()
}

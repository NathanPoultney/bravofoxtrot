package bloomsurvivors

import "core:math"

import slate "../slate/src"
import rlgl "vendor:raylib/rlgl"

// =============================================================================
// Simulated Bloom(TM), survivors edition.
// The same bright-pass + separable blur + composite pipeline as Don't Quote Me
// On That. Here bloom is a continuous value (tier + fraction) that climbs with
// every level-up, so brightness always ramps smoothly and never pops.
// =============================================================================

Bloom_Level :: struct {
    name:       string,
    intensity:  f32,
    threshold:  f32,
    passes:     int,
    multiplier: f32,
    warmth:     f32,
    exposure:   f32,
    flares:     bool,
    god_rays:   bool,
}

BLOOM_LEVELS := [?]Bloom_Level {
    {"Off", 0.0, 1.0, 0, 1.0, 0.0, 0.0, false, false},
    {"Low", 0.35, 0.78, 1, 1.1, 0.0, 0.0, false, false},
    {"Medium", 0.6, 0.68, 2, 1.25, 0.0, 0.0, false, false},
    {"High", 0.9, 0.6, 2, 1.5, 0.0, 0.03, false, false},
    {"Ultra", 1.2, 0.52, 3, 1.75, 0.0, 0.06, false, false},
    {"2006", 1.5, 0.46, 3, 2.0, 0.45, 0.1, false, false},
    {"Bloom Bro Mode", 1.9, 0.38, 4, 2.5, 0.1, 0.16, true, false},
    {"Staring Into The Sun", 2.4, 0.3, 4, 3.0, 0.15, 0.24, true, true},
}

BLOOM_LEVEL_COUNT :: len(BLOOM_LEVELS)
BLOOM_MAX : f32 : f32(BLOOM_LEVEL_COUNT - 1)

// Reduced effects keeps a gentle glow and nothing else
REDUCED_EFFECTS_BLOOM_CAP : f32 : 2

// The game is laid out in a 1280x720 virtual space, but drawn at the window's real
// resolution: the scene canvas matches the letterboxed area pixel for pixel and the
// layout is scaled up into it, so text stays sharp on high-DPI screens.
render_scale: f32 = 1
scene_w, scene_h: int = VIRTUAL_W, VIRTUAL_H
HALF_W, HALF_H: int = VIRTUAL_W / 2, VIRTUAL_H / 2

MIN_RENDER_SCALE : f32 : 0.5
MAX_RENDER_SCALE : f32 : 3

scene_canvas: slate.Canvas_Handle
half_a: slate.Canvas_Handle
half_b: slate.Canvas_Handle

shader_bright: slate.Shader_Handle
shader_blur: slate.Shader_Handle
shader_composite: slate.Shader_Handle
bloom_ok: bool

// Pick the GLSL dialect per platform: WebGL1/GLES2 on the web, GL 3.3 on desktop.
when ODIN_OS == .JS {
    SHADER_HEADER :: "#version 100\n#shader fragment\nprecision mediump float;\nvarying vec2 fragTexCoord;\nvarying vec4 fragColor;\n#define TEX texture2D\n#define OUT gl_FragColor\n"
} else {
    SHADER_HEADER :: "#version 330\n#shader fragment\nin vec2 fragTexCoord;\nin vec4 fragColor;\nout vec4 finalColor;\n#define TEX texture\n#define OUT finalColor\n"
}

BRIGHT_SOURCE :: SHADER_HEADER + `
uniform sampler2D texture0;
uniform float threshold;
void main() {
    vec3 c = TEX(texture0, fragTexCoord).rgb;
    float l = max(c.r, max(c.g, c.b));
    float k = smoothstep(threshold, threshold + 0.2, l);
    OUT = vec4(c * k, 1.0);
}
`

BLUR_SOURCE :: SHADER_HEADER + `
uniform sampler2D texture0;
uniform vec2 direction;
void main() {
    vec3 sum = TEX(texture0, fragTexCoord).rgb * 0.2270270270;
    sum += TEX(texture0, fragTexCoord + direction * 1.3846153846).rgb * 0.3162162162;
    sum += TEX(texture0, fragTexCoord - direction * 1.3846153846).rgb * 0.3162162162;
    sum += TEX(texture0, fragTexCoord + direction * 3.2307692308).rgb * 0.0702702703;
    sum += TEX(texture0, fragTexCoord - direction * 3.2307692308).rgb * 0.0702702703;
    OUT = vec4(sum, 1.0);
}
`

// whiteout fades the whole frame towards warm white (Staring Into The Sun's
// evolution). It's driven by a slow envelope in the game, never a strobe.
COMPOSITE_SOURCE :: SHADER_HEADER + `
uniform sampler2D texture0;
uniform sampler2D bloomTex;
uniform float intensity;
uniform float warmth;
uniform float exposure;
uniform float whiteout;
void main() {
    vec3 base = TEX(texture0, fragTexCoord).rgb;
    vec3 glow = TEX(bloomTex, fragTexCoord).rgb;
    vec3 c = base + glow * intensity;
    vec3 brown = vec3(dot(c, vec3(0.393, 0.769, 0.189)), dot(c, vec3(0.349, 0.686, 0.168)), dot(c, vec3(0.272, 0.534, 0.131)));
    c = mix(c, brown, warmth);
    vec2 d = fragTexCoord - vec2(0.85, 0.15);
    float glare = exposure * max(0.0, 1.0 - length(d) * 1.4);
    c += vec3(1.0, 0.95, 0.8) * glare + exposure * 0.2;
    c = mix(c, vec3(1.0, 0.97, 0.88), whiteout);
    OUT = vec4(c, 1.0);
}
`

bloom_init :: proc() {
    scene_canvas = slate.canvas_create("bloomsurvivors:scene", VIRTUAL_W, VIRTUAL_H, .Letterbox, .Bilinear)
    half_a = slate.canvas_create("bloomsurvivors:bloom_a", HALF_W, HALF_H, .Stretch, .Bilinear)
    half_b = slate.canvas_create("bloomsurvivors:bloom_b", HALF_W, HALF_H, .Stretch, .Bilinear)
    update_render_scale()

    ok_bright, ok_blur, ok_composite: bool
    shader_bright, ok_bright = slate.register_shader_source("bloomsurvivors:bloom_bright", BRIGHT_SOURCE)
    shader_blur, ok_blur = slate.register_shader_source("bloomsurvivors:bloom_blur", BLUR_SOURCE)
    shader_composite, ok_composite = slate.register_shader_source("bloomsurvivors:bloom_composite", COMPOSITE_SOURCE)
    bloom_ok = ok_bright && ok_blur && ok_composite
}

// Resizes the canvases to the window's real (letterboxed) resolution when it changes
update_render_scale :: proc() {
    render_w, render_h := slate.get_window_render_size()
    if render_w <= 0 || render_h <= 0 {
        return
    }
    scale := clamp(min(render_w / f32(VIRTUAL_W), render_h / f32(VIRTUAL_H)), MIN_RENDER_SCALE, MAX_RENDER_SCALE)
    width := int(math.round(f32(VIRTUAL_W) * scale))
    height := int(math.round(f32(VIRTUAL_H) * scale))
    if width == scene_w && height == scene_h {
        return
    }
    scene_w, scene_h = width, height
    HALF_W, HALF_H = max(width / 2, 1), max(height / 2, 1)
    render_scale = f32(width) / f32(VIRTUAL_W)
    slate.canvas_resize(scene_canvas, scene_w, scene_h)
    slate.canvas_resize(half_a, HALF_W, HALF_H)
    slate.canvas_resize(half_b, HALF_W, HALF_H)
}

// Everything between these is drawn in 1280x720 layout units, scaled to real pixels
begin_layout_scale :: proc() {
    rlgl.DrawRenderBatchActive()
    rlgl.PushMatrix()
    rlgl.Scalef(render_scale, render_scale, 1)
}

end_layout_scale :: proc() {
    rlgl.DrawRenderBatchActive()
    rlgl.PopMatrix()
}

// The tier a continuous bloom value falls in (for names and achievements)
bloom_tier :: proc(value: f32) -> int {
    return clamp(int(math.floor(value + 0.001)), 0, BLOOM_LEVEL_COUNT - 1)
}

bloom_name :: proc(value: f32) -> string {
    return BLOOM_LEVELS[bloom_tier(value)].name
}

// Blends between the two tiers either side of a continuous bloom value
bloom_level_at :: proc(value: f32) -> Bloom_Level {
    v := clamp(value, 0, BLOOM_MAX)
    lo := int(math.floor(v))
    hi := min(lo + 1, BLOOM_LEVEL_COUNT - 1)
    t := v - f32(lo)
    a := BLOOM_LEVELS[lo]
    b := BLOOM_LEVELS[hi]
    level := a
    level.intensity = math.lerp(a.intensity, b.intensity, t)
    level.threshold = math.lerp(a.threshold, b.threshold, t)
    level.multiplier = math.lerp(a.multiplier, b.multiplier, t)
    level.warmth = math.lerp(a.warmth, b.warmth, t)
    level.exposure = math.lerp(a.exposure, b.exposure, t)
    level.passes = t > 0.5 ? b.passes : a.passes
    if v > 0 && level.passes == 0 {
        level.passes = 1
    }
    return level
}

// The bloom actually shown on screen, after the player's comfort settings.
// The score multiplier ignores this: capping it is cosmetic, never a penalty.
visual_bloom :: proc(value: f32) -> f32 {
    v := min(value, f32(save.bloom_cap))
    if save.reduced_effects {
        v = min(v, REDUCED_EFFECTS_BLOOM_CAP)
    }
    return v
}

// Extra "effects" drawn inside the scene at high bloom levels so they get
// caught by the bright pass too. The glare drifts slowly; nothing flickers.
draw_bloom_extras :: proc(level: Bloom_Level, time: f32) {
    if save.reduced_effects {
        return
    }
    if level.god_rays {
        slate.begin_blend_mode(.Additive)
        for i in 0 ..< 5 {
            angle := time * 3 + f32(i) * 18
            origin := Vector2{f32(VIRTUAL_W) * 0.88, -40}
            slate.draw_rectangle_rotated({origin.x, origin.y, 60 + f32(i) * 20, 1600}, {30, 0}, angle + 20, {255, 240, 200, 14})
        }
        slate.end_blend_mode()
    }

    if level.flares {
        slate.begin_blend_mode(.Additive)
        sun := Vector2{f32(VIRTUAL_W) * 0.86 + math.sin(time * 0.3) * 30, 70}
        slate.draw_circle_gradient(sun, 160, {255, 250, 220, 90}, {255, 200, 120, 0})
        centre := Vector2{f32(VIRTUAL_W) * 0.5, f32(VIRTUAL_H) * 0.5}
        axis := centre - sun
        flare_colours := [?]Colour{{120, 200, 255, 30}, {255, 140, 80, 26}, {160, 255, 160, 22}, {255, 255, 255, 36}, {200, 120, 255, 22}}
        positions := [?]f32{0.4, 0.75, 1.1, 1.4, 1.8}
        sizes := [?]f32{30, 55, 22, 80, 40}
        for i in 0 ..< len(positions) {
            p := sun + axis * positions[i]
            slate.draw_polygon_regular(p, 6, sizes[i], time * 5, flare_colours[i])
        }
        slate.end_blend_mode()
    }
}

// Runs the post-process chain and presents to the window.
bloom_present :: proc(level: Bloom_Level, whiteout: f32, offset: Vector2) {
    destination := slate.canvas_get_destination_rectangle(scene_canvas)
    destination.x += offset.x
    destination.y += offset.y

    if !bloom_ok || ((level.passes == 0 || level.intensity <= 0) && whiteout <= 0) {
        slate.draw_canvas_to_rectangle(scene_canvas, destination)
        return
    }

    half_rect := Rectangle{0, 0, f32(HALF_W), f32(HALF_H)}

    // Bright pass: scene -> A
    slate.begin_canvas(half_a)
    slate.clear_canvas({0, 0, 0, 255})
    slate.begin_shader(shader_bright)
    slate.shader_set_float(shader_bright, "threshold", level.threshold)
    slate.draw_canvas_to_rectangle(scene_canvas, half_rect)
    slate.end_shader()
    slate.end_canvas()

    // Separable blur, ping-ponging A <-> B with a growing radius
    for pass in 0 ..< level.passes {
        spread := f32(1 + pass)

        slate.begin_canvas(half_b)
        slate.clear_canvas({0, 0, 0, 255})
        slate.begin_shader(shader_blur)
        slate.shader_set_vector2(shader_blur, "direction", {spread / f32(HALF_W), 0})
        slate.draw_canvas_to_rectangle(half_a, half_rect)
        slate.end_shader()
        slate.end_canvas()

        slate.begin_canvas(half_a)
        slate.clear_canvas({0, 0, 0, 255})
        slate.begin_shader(shader_blur)
        slate.shader_set_vector2(shader_blur, "direction", {0, spread / f32(HALF_H)})
        slate.draw_canvas_to_rectangle(half_b, half_rect)
        slate.end_shader()
        slate.end_canvas()
    }

    // Composite scene + glow to the window
    slate.begin_shader(shader_composite)
    slate.shader_set_canvas_texture(shader_composite, "bloomTex", half_a)
    slate.shader_set_float(shader_composite, "intensity", level.intensity)
    slate.shader_set_float(shader_composite, "warmth", level.warmth)
    slate.shader_set_float(shader_composite, "exposure", level.exposure)
    slate.shader_set_float(shader_composite, "whiteout", clamp(whiteout, 0, 0.85))
    slate.draw_canvas_to_rectangle(scene_canvas, destination)
    slate.end_shader()
}

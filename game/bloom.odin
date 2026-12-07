package bravofoxtrot

import "core:math"

import slate "../slate/src"
import rlgl "vendor:raylib/rlgl"

// =============================================================================
// Simulated Bloom(TM)
// A real bright-pass + separable gaussian blur + composite, with settings that
// go well past the point of usefulness.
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
    blurb:      string,
}

BLOOM_LEVELS := [?]Bloom_Level {
    {"Off", 0.0, 1.0, 0, 1.0, 0.0, 0.0, false, false, "Bloom Bro will be in touch."},
    {"Low", 0.35, 0.78, 1, 1.0, 0.0, 0.0, false, false, "A tasteful glow. Coward."},
    {"Medium", 0.6, 0.68, 2, 1.1, 0.0, 0.0, false, false, "The default. Basically off."},
    {"High", 0.95, 0.58, 2, 1.25, 0.0, 0.05, false, false, "Now we're cooking."},
    {"Ultra", 1.35, 0.48, 3, 1.5, 0.0, 0.1, false, false, "Recommended by 9/10 Bloom Bros."},
    {"2006", 1.8, 0.4, 3, 1.75, 0.55, 0.15, false, false, "Brown. Shiny. Next-gen."},
    {"Bloom Bro Mode", 2.6, 0.3, 4, 2.25, 0.1, 0.3, true, false, "Text is a suggestion."},
    {"Staring Into The Sun", 4.2, 0.12, 5, 3.0, 0.2, 0.6, true, true, "Visibility is a skill issue."},
}

BLOOM_LEVEL_COUNT :: len(BLOOM_LEVELS)
BLOOM_ULTRA :: 4
BLOOM_BRO_MODE :: 6

// The game is laid out in a 1280x720 virtual space, but drawn at the window's real
// resolution: the scene canvas matches the letterboxed area pixel for pixel and the
// layout is scaled up into it, so text stays sharp on 1440p/4K/high-DPI screens.
render_scale: f32 = 1
scene_w, scene_h: int = VIRTUAL_W, VIRTUAL_H
HALF_W, HALF_H: int = VIRTUAL_W / 2, VIRTUAL_H / 2

MIN_RENDER_SCALE : f32 : 0.5
MAX_RENDER_SCALE : f32 : 4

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

COMPOSITE_SOURCE :: SHADER_HEADER + `
uniform sampler2D texture0;
uniform sampler2D bloomTex;
uniform float intensity;
uniform float warmth;
uniform float exposure;
uniform float time;
void main() {
    vec3 base = TEX(texture0, fragTexCoord).rgb;
    vec3 glow = TEX(bloomTex, fragTexCoord).rgb;
    vec3 c = base + glow * intensity;
    // 2006 mode: everything is brown and shiny
    vec3 brown = vec3(dot(c, vec3(0.393, 0.769, 0.189)), dot(c, vec3(0.349, 0.686, 0.168)), dot(c, vec3(0.272, 0.534, 0.131)));
    c = mix(c, brown, warmth);
    // Over-exposure and a pulsing sun-glare from the top right
    vec2 d = fragTexCoord - vec2(0.85, 0.15);
    float glare = exposure * (0.6 + 0.4 * sin(time * 0.7)) * max(0.0, 1.0 - length(d) * 1.4);
    c += vec3(1.0, 0.95, 0.8) * glare + exposure * 0.25;
    OUT = vec4(c, 1.0);
}
`

bloom_init :: proc() {
    scene_canvas = slate.canvas_create("bravofoxtrot:scene", VIRTUAL_W, VIRTUAL_H, .Letterbox, .Bilinear)
    half_a = slate.canvas_create("bravofoxtrot:bloom_a", HALF_W, HALF_H, .Stretch, .Bilinear)
    half_b = slate.canvas_create("bravofoxtrot:bloom_b", HALF_W, HALF_H, .Stretch, .Bilinear)
    update_render_scale()

    ok_bright, ok_blur, ok_composite: bool
    shader_bright, ok_bright = slate.register_shader_source("bravofoxtrot:bloom_bright", BRIGHT_SOURCE)
    shader_blur, ok_blur = slate.register_shader_source("bravofoxtrot:bloom_blur", BLUR_SOURCE)
    shader_composite, ok_composite = slate.register_shader_source("bravofoxtrot:bloom_composite", COMPOSITE_SOURCE)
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

// Scissor rectangles are in real pixels, not layout units
begin_layout_scissor :: proc(rect: Rectangle) {
    slate.begin_scissor(Rectangle{rect.x * render_scale, rect.y * render_scale, rect.width * render_scale, rect.height * render_scale})
}

bloom_multiplier :: proc() -> f32 {
    return BLOOM_LEVELS[save.bloom_level].multiplier
}

bloom_level_name :: proc(level: int) -> string {
    return BLOOM_LEVELS[level].name
}

set_bloom_level :: proc(level: int) {
    new_level := clamp(level, 0, BLOOM_LEVEL_COUNT - 1)
    if new_level == save.bloom_level {
        return
    }
    previous := save.bloom_level
    save.bloom_level = new_level
    save.bloom_changes += 1
    g.stats.bloom_min = min(g.stats.bloom_min, new_level)
    if save.bloom_changes >= 20 {
        unlock(.Is_Bloom_On)
    }
    if new_level == 0 && previous > 0 && (g.screen == .Playing || g.screen == .Paused || g.previous_screen == .Paused) {
        schedule(Pending_Event{at = 0.5, kind = .Reply, author = BLOOM_BRO, text = "who turned the sun off"})
    }
    save_write()
}

// Extra "effects" drawn inside the scene at high bloom levels so they get
// caught by the bright pass too.
draw_bloom_extras :: proc(level: Bloom_Level, time: f32) {
    if level.god_rays {
        slate.begin_blend_mode(.Additive)
        for i in 0 ..< 5 {
            angle := time * 6 + f32(i) * 18
            origin := Vector2{f32(VIRTUAL_W) * 0.88, -40}
            slate.draw_rectangle_rotated({origin.x, origin.y, 60 + f32(i) * 20, 1600}, {30, 0}, angle + 20, {255, 240, 200, 18})
        }
        slate.end_blend_mode()
    }

    if level.flares {
        slate.begin_blend_mode(.Additive)
        sun := Vector2{f32(VIRTUAL_W) * 0.86 + math.sin(time * 0.3) * 30, 70}
        slate.draw_circle_gradient(sun, 160, {255, 250, 220, 120}, {255, 200, 120, 0})
        centre := Vector2{f32(VIRTUAL_W) * 0.5, f32(VIRTUAL_H) * 0.5}
        axis := centre - sun
        flare_colours := [?]Colour{{120, 200, 255, 40}, {255, 140, 80, 35}, {160, 255, 160, 30}, {255, 255, 255, 50}, {200, 120, 255, 30}}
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
bloom_present :: proc(level: Bloom_Level, time: f32, offset: Vector2) {
    destination := slate.canvas_get_destination_rectangle(scene_canvas)
    destination.x += offset.x
    destination.y += offset.y

    if !bloom_ok || level.passes == 0 || level.intensity <= 0 {
        pushed := begin_screen_fx(destination)
        slate.draw_canvas_to_rectangle(scene_canvas, destination)
        end_screen_fx(pushed)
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
    slate.shader_set_float(shader_composite, "time", time)
    pushed := begin_screen_fx(destination)
    slate.draw_canvas_to_rectangle(scene_canvas, destination)
    end_screen_fx(pushed)
    slate.end_shader()
}

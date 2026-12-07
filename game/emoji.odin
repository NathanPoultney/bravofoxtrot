package bravofoxtrot

import "core:strings"

import slate "../slate/src"

// Emoji are Twemoji (CC-BY 4.0, https://github.com/jdecked/twemoji) PNG sprites.
// Any ":name:" code in a message is swapped for an inline [sprite=...] tag and
// drawn with Slate's rich text.

EMOJI_NAMES := [?]string {
    "skull", "joy", "receipt", "eyes", "billed_cap", "fire", "100", "salute", "clown", "milk_glass",
    "zipper_mouth", "sunny", "sunglasses", "trophy", "camera_flash", "scales", "rotating_light", "video_game", "pray", "sob",
    "thinking", "rofl", "moai", "chart_down", "newspaper", "sparkles", "ghost", "mushroom", "red_car", "seat",
    "robot", "hot_pepper", "face_palm", "popcorn", "train", "snail", "goose", "scroll", "lawyer", "wave",
    "sandwich", "coffee", "calendar", "palm_tree", "house", "thermometer_face", "headphones", "zzz", "bus", "speech_balloon",
}

emoji_sprites: map[string]slate.Sprite_Handle

emoji_init :: proc() {
    emoji_sprites = make(map[string]slate.Sprite_Handle)
    for name in EMOJI_NAMES {
        id := strings.concatenate({"bravofoxtrot:emoji_", name}, context.temp_allocator)
        if handle, found := slate.get_sprite_handle(id); found {
            emoji_sprites[name] = handle
        }
    }
}

// Returns the sprite for a ":name:" (or "name") code.
emoji_sprite :: proc(code: string) -> (slate.Sprite_Handle, bool) {
    name := strings.trim(code, ":")
    handle, found := emoji_sprites[name]
    return handle, found
}

// Converts ":name:" codes to rich-text sprite tags. Square brackets typed by
// players are neutralised so they can't inject markup.
emojify :: proc(text: string) -> string {
    if !strings.contains_any(text, ":[]") {
        return text
    }
    builder := strings.builder_make(context.temp_allocator)
    i := 0
    for i < len(text) {
        c := text[i]
        switch c {
        case '[':
            strings.write_byte(&builder, '(')
            i += 1
            continue
        case ']':
            strings.write_byte(&builder, ')')
            i += 1
            continue
        case ':':
            end := strings.index_byte(text[i + 1:], ':')
            if end > 0 && end <= 16 {
                name := text[i + 1:i + 1 + end]
                if name in emoji_sprites {
                    strings.write_string(&builder, "[sprite=bravofoxtrot:emoji_")
                    strings.write_string(&builder, name)
                    strings.write_string(&builder, "]")
                    i += end + 2
                    continue
                }
            }
        }
        strings.write_byte(&builder, c)
        i += 1
    }
    return strings.to_string(builder)
}

draw_rich :: proc(font: slate.Font_Handle, text: string, pos: Vector2, size: f32, colour: Colour, max_width: f32 = 0) {
    slate.draw_rich_text(font, emojify(text), pos, size, colour, -1, max_width)
}

measure_rich :: proc(font: slate.Font_Handle, text: string, size: f32, max_width: f32 = 0) -> (w, h: f32) {
    return slate.measure_rich_text(font, emojify(text), size, -1, max_width)
}

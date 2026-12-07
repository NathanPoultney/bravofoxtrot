package bravofoxtrot

import slate "../slate/src"

CONTENT_DIRECTORY :: "content"

game_window_config :: proc() -> slate.Window_Config {
    window_config := slate.DEFAULT_WINDOW_CONFIG
    window_config.title = "#bravofoxtrot - Don't Quote Me On That"
    window_config.width = VIRTUAL_W
    window_config.height = VIRTUAL_H
    window_config.flags |= {.Resizable, .VSync}
    window_config.target_fps = 60
    return window_config
}

game_callbacks :: proc() -> slate.Callbacks {
    return slate.Callbacks{register = register, init = init}
}

register :: proc() {
    when ODIN_OS == .JS {
        // The web build preloads content as a single archive (see build_web.ps1)
        slate.vfs_mount_archive("content.zip")
    } else {
        slate.vfs_mount_directory(CONTENT_DIRECTORY)
    }
}

init :: proc() {
    game_init()

    // Slate's dev terminal (the ` key) is see-through by default, which is
    // unreadable over a busy chat feed
    theme := slate.terminal_get_theme()
    theme.panel_background = {0x12, 0x14, 0x18, 240}
    slate.terminal_set_theme(theme)

    slate.register_scene("bravofoxtrot:main", slate.Scene {
        is_opaque   = true,
        is_blocking = true,
        on_step     = on_step,
        on_draw     = on_draw,
    })
    slate.scene_push("bravofoxtrot:main")
}

on_step :: proc(dt: f32) {
    if dev_terminal_pauses_game() {
        return
    }
    g.time += dt
    update_render_scale()
    mouse, _ := slate.get_mouse_virtual_position(scene_canvas)
    g.mouse = unproject_screen_fx(mouse / render_scale)

    #partial switch g.screen {
    case .Playing:
        chat_was_focused := chat.focused
        update_sidebar_input()
        update_chat_input(dt)
        if !chat_was_focused && slate.is_key_pressed(.ESCAPE) {
            g.screen = .Paused
            g.snip.active = false
            side.status_open = false
            slate.set_mouse_cursor(.DEFAULT)
        } else {
            if !chat.focused && viewing_main() {
                wheel := slate.get_mouse_wheel()
                g.scroll = max(g.scroll + wheel * 40, 0)
            }
            update_playing(dt)
            update_quoted_you()
        }
    case .Paused:
        if slate.is_key_pressed(.ESCAPE) {
            g.screen = .Playing
        }
    case .Canyon:
        update_canyon(dt)
    case .Intro:
        if slate.is_key_pressed(.ENTER) || slate.is_key_pressed(.SPACE) {
            g.screen = .Playing
        }
    }

    update_juice(dt)
    update_toasts(dt)
    update_command_fx(dt)
}

on_draw :: proc(dt, alpha: f32) {
    slate.clear_window({0, 0, 0, 255})

    update_render_scale()
    slate.begin_canvas(scene_canvas)
    slate.clear_canvas(COL_BG)
    begin_layout_scale()

    switch g.screen {
    case .Title:
        draw_title()
    case .Intro:
        draw_intro()
    case .Playing:
        draw_game_world()
        if viewing_main() {
            draw_snip_overlay()
        }
        draw_status_menu()
    case .Paused:
        draw_paused()
    case .Results:
        draw_results()
    case .Week_Over:
        draw_week_over()
    case .Settings:
        draw_settings()
    case .Achievements:
        draw_achievements()
    case .Canyon:
        draw_canyon()
    }

    draw_juice()
    draw_command_fx()
    draw_toasts()

    level := BLOOM_LEVELS[effective_bloom_level()]
    if g.screen == .Title {
        // The title screen logo always has maximum bloom. Non-negotiable.
        // (Tuned down so the logo glows instead of burning a hole in your retinas.)
        level = BLOOM_LEVELS[BLOOM_LEVEL_COUNT - 1]
        level.intensity = 1.4
        level.threshold = 0.85
        level.passes = 4
        level.exposure = 0
        level.warmth = 0
        level.god_rays = true
    }
    draw_bloom_extras(level, g.time)
    end_layout_scale()
    slate.end_canvas()

    offset := Vector2{}
    if g.shake > 0 && g.screen == .Playing && !save.no_shake {
        offset = {sin32(g.time * 90) * g.shake * 14, sin32(g.time * 70 + 1) * g.shake * 10}
    }
    bloom_present(level, g.time, offset)
}

// The whole game freezes while Slate's dev terminal (the ` key) is open. It
// swallows all input, so otherwise the channel would carry on deleting quotes
// you can't snip.
@(private = "file")
terminal_was_open: bool

dev_terminal_pauses_game :: proc() -> bool {
    open := slate.terminal_is_open()
    if open && !terminal_was_open && g.screen == .Canyon {
        platform_set_mouse_locked(false) // click to grab it again afterwards
    }
    terminal_was_open = open
    return open
}

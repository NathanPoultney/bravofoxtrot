package bravofoxtrot

import "core:math"

import slate "../slate/src"

sin32 :: proc(x: f32) -> f32 {
    return math.sin(x)
}

when ODIN_OS != .JS {
    platform_sync_storage :: proc() {}

    platform_set_mouse_locked :: proc(locked: bool) {
        slate.set_mouse_locked(locked)
    }

    platform_is_mouse_locked :: proc() -> bool {
        return slate.is_mouse_locked()
    }

    platform_look_delta :: proc() -> Vector2 {
        if !slate.is_mouse_locked() {
            return {}
        }
        return slate.get_mouse_delta()
    }
}

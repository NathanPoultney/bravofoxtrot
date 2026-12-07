#+build js
package bravofoxtrot

import "base:runtime"
import "core:c"
import "core:mem"

import slate "../slate/src"

// Web entry points, called from web/index.html. The browser owns the frame
// loop, so instead of slate.run() we call engine_start once and engine_frame
// from requestAnimationFrame.

// Odin needs an entry point; the real start-up happens in web_init.
main :: proc() {}

@(private = "file")
web_context: runtime.Context

@(private = "file")
web_temp_allocator: runtime.Default_Temp_Allocator

@(export)
web_init :: proc "c" () {
    context = runtime.default_context()
    context.allocator = emscripten_allocator()
    runtime.default_temp_allocator_init(&web_temp_allocator, 4 * mem.Megabyte, context.allocator)
    context.temp_allocator = runtime.default_temp_allocator(&web_temp_allocator)
    web_context = context

    // Object builds have no _start, so run Odin's global initialisers ourselves
    runtime._startup_runtime()

    slate.atlas_set_filter(.Bilinear)
    slate.engine_start(game_callbacks(), game_window_config())
}

@(export)
web_frame :: proc "c" () -> bool {
    context = web_context
    return slate.engine_frame()
}

@(export)
web_resize :: proc "c" (width, height: c.int) {
    context = web_context
    slate.set_window_size(int(width), int(height))
}

// Saves live in IndexedDB via Emscripten's IDBFS (mounted in index.html).
foreign import "env"

@(default_calling_convention = "c")
foreign env {
    bravofoxtrot_sync_storage :: proc() ---
    bravofoxtrot_set_pointer_lock :: proc(locked: c.int) ---
    bravofoxtrot_is_pointer_locked :: proc() -> c.int ---
    bravofoxtrot_take_look_x :: proc() -> f32 ---
    bravofoxtrot_take_look_y :: proc() -> f32 ---
}

platform_sync_storage :: proc() {
    bravofoxtrot_sync_storage()
}

// Pointer lock has to be requested from a real user gesture, so the page asks for
// it on the next mouse press once the game says it wants it (see index.html).
platform_set_mouse_locked :: proc(locked: bool) {
    bravofoxtrot_set_pointer_lock(locked ? 1 : 0)
}

platform_is_mouse_locked :: proc() -> bool {
    return bravofoxtrot_is_pointer_locked() != 0
}

// Raw mouse movement since the last call, accumulated by the page while locked
platform_look_delta :: proc() -> Vector2 {
    return {bravofoxtrot_take_look_x(), bravofoxtrot_take_look_y()}
}

// -----------------------------------------------------------------------------
// Allocator backed by Emscripten's libc malloc (the Odin wasm allocator would
// fight Emscripten over linear memory)
// -----------------------------------------------------------------------------

@(default_calling_convention = "c")
foreign {
    free :: proc(ptr: rawptr) ---
    realloc :: proc(ptr: rawptr, size: c.size_t) -> rawptr ---
    aligned_alloc :: proc(alignment, size: c.size_t) -> rawptr ---
}

emscripten_allocator :: proc "contextless" () -> mem.Allocator {
    return mem.Allocator{emscripten_allocator_proc, nil}
}

emscripten_allocator_proc :: proc(
    allocator_data: rawptr,
    mode: mem.Allocator_Mode,
    size, alignment: int,
    old_memory: rawptr,
    old_size: int,
    location := #caller_location,
) -> (data: []byte, err: mem.Allocator_Error) {
    aligned := max(alignment, 16)

    switch mode {
    case .Alloc, .Alloc_Non_Zeroed:
        if size == 0 {
            return nil, nil
        }
        rounded := mem.align_forward_int(size, aligned)
        ptr := aligned_alloc(c.size_t(aligned), c.size_t(rounded))
        if ptr == nil {
            return nil, .Out_Of_Memory
        }
        if mode == .Alloc {
            mem.zero(ptr, size)
        }
        return mem.byte_slice(ptr, size), nil

    case .Free:
        free(old_memory)
        return nil, nil

    case .Free_All:
        return nil, .Mode_Not_Implemented

    case .Resize, .Resize_Non_Zeroed:
        if old_memory == nil {
            return emscripten_allocator_proc(allocator_data, mode == .Resize ? .Alloc : .Alloc_Non_Zeroed, size, alignment, nil, 0, location)
        }
        if size == 0 {
            free(old_memory)
            return nil, nil
        }
        if alignment <= 16 {
            ptr := realloc(old_memory, c.size_t(size))
            if ptr == nil {
                return nil, .Out_Of_Memory
            }
            if mode == .Resize && size > old_size {
                mem.zero(rawptr(uintptr(ptr) + uintptr(old_size)), size - old_size)
            }
            return mem.byte_slice(ptr, size), nil
        }
        new_data := emscripten_allocator_proc(allocator_data, .Alloc, size, alignment, nil, 0, location) or_return
        mem.copy(raw_data(new_data), old_memory, min(old_size, size))
        free(old_memory)
        return new_data, nil

    case .Query_Features:
        set := (^mem.Allocator_Mode_Set)(old_memory)
        if set != nil {
            set^ = {.Alloc, .Alloc_Non_Zeroed, .Free, .Resize, .Resize_Non_Zeroed, .Query_Features}
        }
        return nil, nil

    case .Query_Info:
        return nil, .Mode_Not_Implemented
    }
    return nil, nil
}

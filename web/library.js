// JS functions imported by the Odin side (see game/main_web.odin)
addToLibrary({
  bravofoxtrot_sync_storage__deps: ['$FS'],
  bravofoxtrot_sync_storage: function () {
    FS.syncfs(false, function (err) { if (err) console.warn('save sync failed', err); });
  },

  // Pointer lock for the canyon. The page requests the lock on the next mouse press
  // (browsers only allow it inside a user gesture) and accumulates movement.
  bravofoxtrot_set_pointer_lock: function (locked) {
    Module.wantPointerLock = !!locked;
    Module.lookX = 0;
    Module.lookY = 0;
    if (!locked && document.pointerLockElement) {
      document.exitPointerLock();
    }
  },
  bravofoxtrot_is_pointer_locked: function () {
    return document.pointerLockElement === Module.canvas ? 1 : 0;
  },
  bravofoxtrot_take_look_x: function () {
    const value = Module.lookX || 0;
    Module.lookX = 0;
    return value;
  },
  bravofoxtrot_take_look_y: function () {
    const value = Module.lookY || 0;
    Module.lookY = 0;
    return value;
  },
});

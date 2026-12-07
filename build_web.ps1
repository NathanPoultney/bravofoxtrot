# Builds the browser (WebAssembly) version of a #bravofoxtrot game.
#   .\build_web.ps1                  Don't Quote Me On That -> build/web
#   .\build_web.ps1 -Game survivors Bloom Survivors       -> build/web-survivors
# Serve it with:  python -m http.server 8080 --directory build/web
param([switch]$Debug, [string[]]$Define = @(), [ValidateSet('game', 'survivors')][string]$Game = 'game')
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$odin = Join-Path $root 'tools\odin\odin.exe'
$emcc = Join-Path $root 'tools\emsdk\upstream\emscripten\emcc.exe'
$emar = Join-Path $root 'tools\emsdk\upstream\emscripten\emar.exe'
$libObj = Join-Path $root 'build\web_obj'
$shell = Join-Path $root 'web\index.html'
if ($Game -eq 'game') {
    $out = Join-Path $root 'build\web'
    $obj = $libObj
} else {
    $out = Join-Path $root "build\web-$Game"
    $obj = Join-Path $libObj $Game
}
New-Item -ItemType Directory -Force $out, $obj | Out-Null

# 1. Lua (Slate's scripting runtime), compiled once.
#    LUA_32BITS matches Odin's wasm32 Lua bindings (i32 integers, f32 numbers).
$liblua = Join-Path $libObj 'liblua.a'
if (-not (Test-Path $liblua)) {
    $luaSrc = Join-Path $root 'tools\lua_dl\lua-5.5.1\src'
    $sources = Get-ChildItem $luaSrc -Filter *.c | Where-Object { $_.Name -notin @('lua.c', 'luac.c') }
    $objects = @()
    foreach ($s in $sources) {
        $o = Join-Path $libObj ($s.BaseName + '.o')
        & $emcc -c -O2 -DLUA_32BITS=1 $s.FullName -o $o
        if ($LASTEXITCODE -ne 0) { throw "Lua compile failed: $($s.Name)" }
        $objects += $o
    }
    & $emar rcs $liblua @objects
    Write-Host "Built $liblua"
}

# 2. Content archive
& python (Join-Path $root 'web\pack_content.py') (Join-Path $root "$Game\content") (Join-Path $obj 'content.zip')

# 3. Odin -> wasm object
$opt = if ($Debug) { '-debug' } else { '-o:speed' }
& $odin build (Join-Path $root $Game) -target:js_wasm32 -build-mode:obj -define:RAYLIB_WASM_LIB=env.o -define:RAYGUI_WASM_LIB=env.o $opt @($Define | ForEach-Object { "-define:$_" }) "-out:$obj\game.wasm.o"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# The page shell is shared; other games swap in their own title and loading text
if ($Game -eq 'survivors') {
    $html = Get-Content $shell -Raw
    $html = $html.Replace("#bravofoxtrot - Don't Quote Me On That", '#bravofoxtrot - Bloom Survivors')
    $html = $html.Replace('loading the channel... (don''t quote me on that)', 'turning the bloom up...')
    $shell = Join-Path $obj 'shell.html'
    Set-Content $shell $html -NoNewline
}

# Extra JS for games that have it (Bloom Survivors: WebRTC online play, touch)
$extraLibs = @()
$gameWeb = Join-Path $root "$Game\web"
if (Test-Path $gameWeb) {
    foreach ($lib in Get-ChildItem $gameWeb -Filter '*_library.js') {
        $extraLibs += @('--js-library', $lib.FullName)
    }
}

# 4. Link with Emscripten + raylib (web) + Lua
$raylib = Join-Path $root 'tools\odin\vendor\raylib\wasm\libraylib.web.a'
Push-Location $obj
try {
    & $emcc -o (Join-Path $out 'index.html') game.wasm.o $raylib $liblua `
        -sUSE_GLFW=3 -sWARN_ON_UNDEFINED_SYMBOLS=0 -sALLOW_MEMORY_GROWTH -sINITIAL_MEMORY=128MB -sSTACK_SIZE=4MB `
        '-sEXPORTED_FUNCTIONS=_web_init,_web_frame,_web_resize,_malloc,_free' `
        '-sEXPORTED_RUNTIME_METHODS=FS,IDBFS' '-lidbfs.js' --js-library (Join-Path $root 'web\library.js') @extraLibs `
        --shell-file $shell --preload-file 'content.zip@content.zip' -O2
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} finally { Pop-Location }

Copy-Item (Join-Path $root 'tools\odin\core\sys\wasm\js\odin.js') $out -Force
# Server-side files that ship next to the game (Bloom Survivors' signal.php)
if (Test-Path (Join-Path $gameWeb 'signal.php')) {
    Copy-Item (Join-Path $gameWeb 'signal.php') $out -Force
}
Write-Host "Built $out\index.html"

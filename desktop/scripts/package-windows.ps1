$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

$desktop = Split-Path -Parent $PSScriptRoot
$workspace = Join-Path $env:RUNNER_TEMP 'velune-windows-package'
$package = Join-Path $workspace 'Velune-Desktop'
$native = Join-Path $package 'native/lib'
$tools = Join-Path $package 'tools'
$notices = Join-Path $package 'notices'
New-Item -ItemType Directory $native, $tools, $notices | Out-Null

$build = Join-Path $desktop 'build-windows'
$installed = Join-Path $workspace 'installed'
cmake --install $build --config Release --prefix $installed
Copy-Item "$installed/bin/velune.exe", "$installed/bin/velune-login.exe" $package
Copy-Item "$installed/native/velune-audio.exe" "$package/native/"
$qt = $env:QT_ROOT_DIR
$keychainDll = "$env:RUNNER_TEMP/qtkeychain/install/bin/qt6keychain.dll"
Copy-Item $keychainDll $package
# windeployqt resolves Qt6-prefixed DLL imports against the SDK bin directory.
Copy-Item $keychainDll "$qt/bin/"
$openssl = "$env:VCPKG_INSTALLATION_ROOT/installed/x64-windows"
Copy-Item "$openssl/bin/libcrypto-3-x64.dll", "$openssl/bin/libssl-3-x64.dll" $package

& "$qt/bin/windeployqt.exe" --release --no-compiler-runtime --include-plugins qsvg,qsvgicon --qmldir "$desktop/qml" "$package/velune.exe" "$package/velune-login.exe"

$assets = @(
    @{
        name = 'mpv'
        url = 'https://github.com/shinchiro/mpv-winbuild-cmake/releases/download/20261111/mpv-dev-x86_64-20261111-git-bcde6b93cc.7z'
        sha256 = '273c079b11ea5575822f972756f4c9a71149a5c10130353abeb8586738938452'
    },
    @{
        name = 'ffmpeg'
        url = 'https://github.com/BtbN/FFmpeg-Builds/releases/download/autobuild-2026-11-30-12-45/ffmpeg-n8.1.3-1018-g945159fc5b-win64-gpl-8.1.zip'
        sha256 = '69f58130894c67902d03a475cc3faec8ed621118f803b32a954d430035762264'
    },
    @{
        name = 'yt-dlp'
        url = 'https://github.com/yt-dlp/yt-dlp/releases/download/2026.10.26/yt-dlp.exe'
        sha256 = 'f5389d3698ecde4ef06f4e6b1ce0294fe9ac1396228c8990b8d3416d6d177a7d'
    },
    @{
        name = 'deno'
        url = 'https://github.com/denoland/deno/releases/download/v2.9.8/deno-x86_64-pc-windows-msvc.zip'
        sha256 = 'cba84b26e0df5ae7f74fc66b86a95b866872a86292ebd84fa1e959927edd93bf'
    }
)

foreach ($asset in $assets) {
    $download = Join-Path $workspace (Split-Path -Leaf $asset.url)
    curl.exe --fail --location --retry 3 --output $download $asset.url
    if ((Get-FileHash -Algorithm SHA256 $download).Hash -ne $asset.sha256) {
        throw "Checksum mismatch for $($asset.name)"
    }
    switch ($asset.name) {
        'mpv' {
            $expanded = "$workspace/mpv"
            7z x $download "-o$expanded" -y
            $dlls = @(Get-ChildItem $expanded -Recurse -Filter '*.dll')
            $mpv = @($dlls | Where-Object Name -In 'libmpv-2.dll', 'mpv-2.dll')
            if ($mpv.Count -ne 1) { throw 'Expected one libmpv DLL' }
            Copy-Item $mpv[0].FullName "$native/mpv-2.dll"
            $dlls | Where-Object FullName -ne $mpv[0].FullName | Copy-Item -Destination $native
        }
        'ffmpeg' {
            $expanded = "$workspace/ffmpeg"
            Expand-Archive $download $expanded
            Get-ChildItem $expanded -Recurse -Filter 'ffmpeg.exe' | Copy-Item -Destination $tools
        }
        'yt-dlp' { Copy-Item $download "$tools/yt-dlp.exe" }
        'deno' {
            Expand-Archive $download "$workspace/deno"
            Copy-Item "$workspace/deno/deno.exe" $tools
        }
    }
}

$assets | ConvertTo-Json | Set-Content -Encoding utf8 "$notices/runtime-sources.json"
Copy-Item "$desktop/../LICENSE", "$desktop/THIRD_PARTY.md", "$desktop/WINDOWS_DEPLOYMENT.md" $notices
Copy-Item "$openssl/share/openssl/copyright" "$notices/OpenSSL.txt"
Copy-Item "$env:RUNNER_TEMP/qtkeychain/source/COPYING" "$notices/QtKeychain.txt"

foreach ($path in @(
    'velune.exe', 'velune-login.exe', 'native/velune-audio.exe', 'native/lib/mpv-2.dll',
    'Qt6Core.dll', 'platforms/qwindows.dll', 'QtWebEngineProcess.exe',
    'tools/ffmpeg.exe', 'tools/yt-dlp.exe', 'tools/deno.exe'
)) {
    if (!(Test-Path -LiteralPath "$package/$path" -PathType Leaf)) {
        throw "Missing packaged file: $path"
    }
}

# Verify the staged executables without resolving DLLs from the Qt SDK.
$env:Path = "$package;$native;$env:SystemRoot/System32;$env:SystemRoot"
$env:VELUNE_MPV_LIBRARY = "$native/mpv-2.dll"
$env:VELUNE_AUDIO_OUTPUT = 'null'
Remove-Item Env:QT_PLUGIN_PATH, Env:QML2_IMPORT_PATH, Env:QML_IMPORT_PATH -ErrorAction SilentlyContinue
$version = & "$package/velune.exe" --version
if ($version -notmatch '^Velune \d+\.\d+\.\d+$') { throw "Unexpected Velune version: $version" }
$PSNativeCommandUseErrorActionPreference = $false
$events = 'quit' | & "$package/native/velune-audio.exe" 2>&1
$audioExitCode = $LASTEXITCODE
$PSNativeCommandUseErrorActionPreference = $true
if ($audioExitCode -ne 0) { throw "The packaged audio helper exited with code ${audioExitCode}: $($events -join '; ')" }
if ($events -notcontains '{"event":"initialized"}') { throw "The packaged libmpv did not initialize: $($events -join '; ')" }

Compress-Archive -LiteralPath $package -DestinationPath "$env:RUNNER_TEMP/Velune-Desktop-windows-x64.zip"

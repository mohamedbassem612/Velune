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
Write-Host "cmake --install staged under $installed :"
Get-ChildItem -Recurse -Name $installed | ForEach-Object { Write-Host "  $_" }
Copy-Item "$installed/bin/velune.exe", "$installed/bin/velune-login.exe", "$installed/bin/velune-updater-helper.exe" $package
Copy-Item "$installed/native/velune-audio.exe" "$package/native/"

# The Velune QML module's qmldir is generated at build time and is not embedded in
# the resource system, so the packaged app cannot import its own module types
# unless that metadata sits next to the executable (Linux packages ship it the same way).
$moduleCandidates = @("$build/Velune", "$build/Release/Velune", "$installed/Velune")
$moduleSource = $moduleCandidates | Where-Object { Test-Path -LiteralPath (Join-Path $_ 'qmldir') } | Select-Object -First 1
if (-not $moduleSource) {
    $moduleSource = Get-ChildItem -Path $build -Directory -Recurse -Filter 'Velune' -ErrorAction SilentlyContinue |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'qmldir') } |
        Sort-Object { $_.FullName.Length } |
        Select-Object -First 1 |
        ForEach-Object { $_.FullName }
}
if (-not $moduleSource) { throw 'The generated Velune QML module (qmldir) was not found in the build tree' }
$stagedModule = Join-Path $package 'Velune'
New-Item -ItemType Directory -Force $stagedModule | Out-Null
Copy-Item -Path (Join-Path $moduleSource '*') -Destination $stagedModule -Recurse -Force
Write-Host "Staged Velune QML module metadata from $moduleSource"
$qt = $env:QT_ROOT_DIR
$keychainDll = "$env:RUNNER_TEMP/qtkeychain/install/bin/qt6keychain.dll"
Write-Host "QT_ROOT_DIR = $qt"
Write-Host "qt6keychain.dll = $keychainDll (exists: $(Test-Path -LiteralPath $keychainDll))"
Copy-Item $keychainDll $package
# windeployqt resolves Qt6-prefixed DLL imports against the SDK bin directory.
Copy-Item $keychainDll "$qt/bin/"
$openssl = "$env:VCPKG_INSTALLATION_ROOT/installed/x64-windows"
Copy-Item "$openssl/bin/libcrypto-3-x64.dll", "$openssl/bin/libssl-3-x64.dll" $package

& "$qt/bin/windeployqt.exe" --release --no-compiler-runtime --include-plugins 'qsvg,qsvgicon' --qmldir "$desktop/qml" "$package/velune.exe" "$package/velune-login.exe"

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

# libmpv-2.dll hard-imports vulkan-1.dll; Windows ships no Vulkan loader unless a GPU
# driver installed one, so LoadLibrary fails on CI runners and driverless machines.
# Build the Khronos loader (UPDATE_DEPS fetches its pinned Vulkan-Headers) and ship it.
$vulkan = "$env:RUNNER_TEMP/vulkan-loader"
git clone --depth 1 --branch vulkan-sdk-1.4.363.0 https://github.com/KhronosGroup/Vulkan-Loader.git "$vulkan/source"
cmake -S "$vulkan/source" -B "$vulkan/build" -G "Visual Studio 17 2022" -A x64 -DUPDATE_DEPS=ON -DBUILD_TESTS=OFF -DENABLE_WERROR=OFF
cmake --build "$vulkan/build" --config Release --parallel 2
$vulkanDll = Get-ChildItem "$vulkan/build" -Recurse -Filter vulkan-1.dll | Select-Object -First 1
if (!$vulkanDll) { throw "vulkan-1.dll was not produced by the Vulkan-Loader build" }
Copy-Item $vulkanDll.FullName $native
Copy-Item "$vulkan/source/LICENSE.txt" "$notices/Vulkan-Loader.txt"

$assets | ConvertTo-Json | Set-Content -Encoding utf8 "$notices/runtime-sources.json"
Copy-Item "$desktop/../LICENSE", "$desktop/THIRD_PARTY.md", "$desktop/WINDOWS_DEPLOYMENT.md" $notices
Copy-Item "$openssl/share/openssl/copyright" "$notices/OpenSSL.txt"
Copy-Item "$env:RUNNER_TEMP/qtkeychain/source/COPYING" "$notices/QtKeychain.txt"

foreach ($path in @(
    'velune.exe', 'velune-login.exe', 'velune-updater-helper.exe', 'native/velune-audio.exe', 'native/lib/mpv-2.dll',
    'native/lib/vulkan-1.dll',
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
# velune.exe is a GUI-subsystem app and cannot print to the console, and a GUI
# process does not exit on --version when started from a headless CI session.
# Smoke-test it as a GUI app instead: it must launch and stay alive.
# Qt on Windows sends qCritical/qWarning to OutputDebugString when no console is
# attached, so a GUI-subsystem exe hides its own diagnostics. Force stderr.
$env:QT_ASSUME_STDERR_HAS_CONSOLE = '1'
$env:QT_FORCE_STDERR_LOGGING = '1'
$env:QML_IMPORT_TRACE = '1'

Write-Host '--- package deployment ---'
foreach ($p in @('qt.conf', 'Qt6Qml.dll', 'Qt6Quick.dll', 'Qt6QuickControls2.dll', 'Qt6QuickTemplates2.dll', 'qml/QtQuick/Controls/Basic/qmldir')) {
    Write-Host ("{0,-40} {1}" -f $p, (Test-Path -LiteralPath (Join-Path $package $p)))
}
if (Test-Path -LiteralPath (Join-Path $package 'qml')) {
    Get-ChildItem (Join-Path $package 'qml') -Recurse -File | ForEach-Object { $_.FullName.Substring($package.Length + 1) } | Sort-Object | Write-Host
} else {
    Write-Host 'package has no qml directory'
}

$guiOut = Join-Path $env:RUNNER_TEMP 'velune-gui.out'
$guiErr = Join-Path $env:RUNNER_TEMP 'velune-gui.err'
$gui = Start-Process -FilePath "$package/velune.exe" -PassThru -RedirectStandardOutput $guiOut -RedirectStandardError $guiErr
Start-Sleep -Seconds 10
if ($gui.HasExited) {
    $guiStdout = if (Test-Path -LiteralPath $guiOut) { Get-Content -Raw -LiteralPath $guiOut } else { '' }
    $guiStderr = if (Test-Path -LiteralPath $guiErr) { Get-Content -Raw -LiteralPath $guiErr } else { '' }
    Write-Host '--- velune.exe stdout ---'
    $guiStdout
    Write-Host '--- velune.exe stderr ---'
    $guiStderr
    throw "velune.exe exited during startup with code $($gui.ExitCode)"
}
Stop-Process -Id $gui.Id -Force
# The updater helper is a Qt Core program with a native Win32 window: it must start from the
# package with Qt6Core.dll alone. Started without arguments it rejects the command line and
# exits with code 2 before showing any window. A missing DLL instead gives a loader failure
# code such as 0xC0000135 (-1073741515).
$PSNativeCommandUseErrorActionPreference = $false
$helper = Start-Process -FilePath "$package/velune-updater-helper.exe" -PassThru -Wait
$PSNativeCommandUseErrorActionPreference = $true
if ($helper.ExitCode -ne 2) { throw "velune-updater-helper.exe failed its startup check (exit code $($helper.ExitCode)); a DLL it depends on (Qt6Core.dll) is probably missing" }
$PSNativeCommandUseErrorActionPreference = $false
$events = 'quit' | & "$package/native/velune-audio.exe" 2>&1
$audioExitCode = $LASTEXITCODE
$PSNativeCommandUseErrorActionPreference = $true
$events | ForEach-Object { Write-Host "velune-audio: $_" }
if ($audioExitCode -ne 0) { throw "The packaged audio helper exited with code ${audioExitCode}: $($events -join '; ')" }
if ($events -notcontains '{"event":"initialized"}') { throw "The packaged libmpv did not initialize: $($events -join '; ')" }

Compress-Archive -LiteralPath $package -DestinationPath "$env:RUNNER_TEMP/Velune-Desktop-windows-x64.zip"

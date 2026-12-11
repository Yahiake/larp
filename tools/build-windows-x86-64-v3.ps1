# Builds larp.exe and larp-diag.exe for every x64 CPU with AVX2 (x86-64-v3).
# Use this when the build machine has AVX-512 (Ryzen 7000 and newer, Intel 11th
# gen desktop) but the game must also start on an AVX2-only CPU (Intel 4th to
# 10th gen, AMD Zen 3 and older). A build made with host-native codegen stops on
# those CPUs with 0xC000001D (invalid instruction) before it writes a log.
#
# Usage:
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools\build-windows-x86-64-v3.ps1
#
# Needs Rust stable, the Visual Studio 2022 C++ Build Tools and dxc.exe from
# the Windows 10/11 SDK, the same as a normal build.

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$out = Join-Path $root 'target\x86-64-v3'

# Find the artifacts where Cargo writes them instead of assuming
# target\release: CARGO_TARGET_DIR moves the target directory, and
# CARGO_BUILD_TARGET inserts the target triple.
$targetRoot = Join-Path $root 'target'
if ($env:CARGO_TARGET_DIR) {
    $targetRoot = $env:CARGO_TARGET_DIR
    if (-not [System.IO.Path]::IsPathRooted($targetRoot)) {
        $targetRoot = Join-Path $root $targetRoot
    }
}
$releaseDir = Join-Path $targetRoot 'release'
if ($env:CARGO_BUILD_TARGET) {
    $releaseDir = Join-Path (Join-Path $targetRoot $env:CARGO_BUILD_TARGET) 'release'
}
$target = Join-Path $releaseDir 'larp.exe'

$previousRustflags = $env:RUSTFLAGS
Push-Location $root
try {
    # Keep any flags the caller already set, and pin the baseline last so an
    # inherited target-cpu cannot override it.
    $env:RUSTFLAGS = (@($previousRustflags, '-C target-cpu=x86-64-v3') |
        Where-Object { $_ }) -join ' '

    New-Item -ItemType Directory -Force -Path $out | Out-Null

    Write-Host 'Building larp.exe for x86-64-v3 (AVX2)...'
    cargo build --release -p larp
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    Copy-Item -LiteralPath $target -Destination (Join-Path $out 'larp.exe') -Force

    Write-Host 'Building larp-diag.exe for x86-64-v3 (AVX2, diagnostics)...'
    cargo build --release -p larp --features diagnostics
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    Copy-Item -LiteralPath $target -Destination (Join-Path $out 'larp-diag.exe') -Force

    Write-Host ''
    Write-Host "Done. Copy both files into the Larp\bin folder: $out"
    Get-ChildItem -LiteralPath $out -Filter '*.exe' |
        ForEach-Object { '{0}  {1:N0} bytes  {2}' -f $_.Name, $_.Length, (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash }
}
finally {
    if ($null -eq $previousRustflags) {
        Remove-Item Env:RUSTFLAGS -ErrorAction SilentlyContinue
    } else {
        $env:RUSTFLAGS = $previousRustflags
    }
    Pop-Location
}

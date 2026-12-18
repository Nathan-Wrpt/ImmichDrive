<#
.SYNOPSIS
    Fork only (Nathan-Wrpt/ImmichDrive): build the signed sideload release for both CPUs and gather
    every file a GitHub release attaches into one folder.
.DESCRIPTION
    Runs the kit's build-msix.ps1 for x64 and ARM64, signed with ImmichDriveMSIX\ImmichDrive.pfx (the
    same certificate every fork release uses, so installs update in place), then copies into
    .artifacts\fork-release\<version>\:
      ImmichDrive-<ver>-windows-x64.msix, ImmichDrive-<ver>-windows-ARM64.msix
      Microsoft.WindowsAppRuntime.2-x64.msix, Microsoft.WindowsAppRuntime.2-ARM64.msix
          (Microsoft's framework package from the restored Windows App SDK; Install.ps1 installs it
           only on PCs that lack it)
      ImmichDrive.cer, Install.ps1, LICENSE
    Never copies the .pfx. Requires PowerShell 7. ASCII only.
.EXAMPLE
    pwsh -File ImmichDriveMSIX/fork-release.ps1
#>
param(
    [string]$PfxPassword = "ImmichDrive",
    [string[]]$Platforms = @("x64", "ARM64")
)

$ErrorActionPreference = "Stop"
$repo = Split-Path $PSScriptRoot -Parent
$pfx = Join-Path $PSScriptRoot "ImmichDrive.pfx"
$cer = Join-Path $PSScriptRoot "ImmichDrive.cer"
if (-not (Test-Path $pfx) -or -not (Test-Path $cer)) { throw "ImmichDrive.pfx and ImmichDrive.cer must be in $PSScriptRoot." }

$version = ([xml](Get-Content (Join-Path $repo "Directory.Build.props") -Raw)).Project.PropertyGroup.Version | Where-Object { $_ } | Select-Object -First 1
$sdkVersion = ([xml](Get-Content (Join-Path $repo "external/winui-app-kit/build/WinUIAppKit.Packages.props") -Raw)).Project.ItemGroup.PackageVersion |
    Where-Object { $_.Include -eq "Microsoft.WindowsAppSDK" } | ForEach-Object { $_.Version }
$nuget = if ($env:NUGET_PACKAGES) { $env:NUGET_PACKAGES } else { Join-Path $env:USERPROFILE ".nuget\packages" }
$runtimeDir = Join-Path $nuget "microsoft.windowsappsdk.runtime\$sdkVersion\tools\MSIX"

$out = Join-Path $repo ".artifacts\fork-release\$version"
New-Item -ItemType Directory -Force $out | Out-Null

Push-Location $repo
try {
    foreach ($platform in $Platforms) {
        Write-Host "=== $platform ===" -ForegroundColor Cyan
        & pwsh -NoProfile -File (Join-Path $repo "external/winui-app-kit/build/build-msix.ps1") -Platform $platform -TrustedPfxPath $pfx -TrustedPfxPassword $PfxPassword
        if ($LASTEXITCODE -ne 0) { throw "build-msix.ps1 failed for $platform" }

        Copy-Item (Join-Path $repo ".artifacts\packages\$version\ImmichDrive-$version-windows-$platform.msix") $out -Force

        $runtime = Get-ChildItem (Join-Path $runtimeDir "win10-$($platform.ToLowerInvariant())") -Filter "Microsoft.WindowsAppRuntime.?.msix" | Select-Object -First 1
        if (-not $runtime) { throw "No Windows App Runtime framework MSIX under $runtimeDir for $platform." }
        Copy-Item $runtime.FullName (Join-Path $out "$($runtime.BaseName)-$platform.msix") -Force
    }
}
finally {
    Pop-Location
}

Copy-Item $cer, (Join-Path $PSScriptRoot "Install.ps1"), (Join-Path $repo "LICENSE") $out -Force
Write-Host ""
Write-Host "Release files for v$version in $out :" -ForegroundColor Green
Get-ChildItem $out | ForEach-Object { Write-Host "  $($_.Name)" }

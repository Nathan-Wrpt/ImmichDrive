<#
    ImmichDrive sideload installer (Nathan-Wrpt/ImmichDrive releases).
    1. Trusts the ImmichDrive signing certificate (asks for admin once).
    2. Installs Microsoft's Windows App Runtime framework the package needs, when this PC lacks it
       (from the Microsoft.WindowsAppRuntime.2-<arch>.msix shipped next to this script).
    3. Installs the ImmichDrive MSIX matching this PC's CPU (x64 or ARM64).
    Put this script in the same folder as ImmichDrive.cer and the .msix files.
    ASCII only (Windows PowerShell 5.1).
#>
$ErrorActionPreference = "Stop"
$here = $PSScriptRoot
$cer  = Join-Path $here "ImmichDrive.cer"
$arch = if ($env:PROCESSOR_ARCHITECTURE -eq "ARM64" -or $env:PROCESSOR_ARCHITEW6432 -eq "ARM64") { "ARM64" } else { "x64" }

# Newest ImmichDrive package for this CPU. Current builds are ImmichDrive-<ver>-windows-<arch>.msix;
# 0.1.x releases were ImmichDrive-<ver>-<arch>.msix.
$msix = Get-ChildItem $here -Filter "ImmichDrive-*.msix" |
    Where-Object { $_.Name -match "^ImmichDrive-(\d+(\.\d+){2,3})-(windows-)?$arch\.msix$" } |
    Sort-Object { [version]($_.Name -replace "^ImmichDrive-(\d+(\.\d+){2,3})-.*$", '$1') } -Descending |
    Select-Object -First 1

if (-not (Test-Path $cer)) { throw "ImmichDrive.cer not found next to this script." }
if (-not $msix) { throw "No ImmichDrive-<version>-windows-$arch.msix found next to this script." }

# The Windows App Runtime framework the package declares (name and minimum version), read from its manifest.
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::OpenRead($msix.FullName)
try {
    $entry = $zip.GetEntry("AppxManifest.xml")
    $reader = New-Object System.IO.StreamReader($entry.Open())
    try { [xml]$manifest = $reader.ReadToEnd() } finally { $reader.Dispose() }
} finally {
    $zip.Dispose()
}
$dependency = $manifest.SelectNodes("//*[local-name()='PackageDependency']") |
    Where-Object { $_.GetAttribute("Name") -like "Microsoft.WindowsAppRuntime.*" } |
    Select-Object -First 1

$thumb = (New-Object System.Security.Cryptography.X509Certificates.X509Certificate2 $cer).Thumbprint
if (-not (Test-Path "Cert:\LocalMachine\TrustedPeople\$thumb")) {
    Write-Host "Trusting the ImmichDrive certificate (admin prompt)..."
    $cmd = "Import-Certificate -FilePath '$cer' -CertStoreLocation Cert:\LocalMachine\TrustedPeople | Out-Null"
    $p = Start-Process powershell -Verb RunAs -Wait -PassThru -ArgumentList "-NoProfile -ExecutionPolicy Bypass -Command $cmd"
    if ($p.ExitCode -ne 0) { throw "Certificate import failed or was cancelled." }
}

if ($dependency) {
    $runtimeName = $dependency.GetAttribute("Name")
    $runtimeMin = [version]$dependency.GetAttribute("MinVersion")
    $installed = Get-AppxPackage -Name $runtimeName |
        Where-Object { $_.Architecture.ToString() -eq $arch -and [version]$_.Version -ge $runtimeMin }
    if (-not $installed) {
        $runtimeMsix = Join-Path $here "$runtimeName-$arch.msix"
        if (-not (Test-Path $runtimeMsix)) {
            throw "This PC needs $runtimeName $runtimeMin or later. Download $runtimeName-$arch.msix from the same release into this folder and run the script again."
        }
        Write-Host "Installing $runtimeName (needed by ImmichDrive)..."
        Add-AppxPackage -Path $runtimeMsix
    }
}

# An update while ImmichDrive runs in the tray fails with 0x80073D02 unless Windows may close it first;
# reopen it afterwards so the drive comes back online.
$wasInstalled = [bool](Get-AppxPackage -Name "ImmichDrive")
Write-Host "Installing $($msix.Name)..."
Add-AppxPackage -Path $msix.FullName -ForceUpdateFromAnyVersion -ForceApplicationShutdown

$installedApp = Get-AppxPackage -Name "ImmichDrive" | Select-Object -First 1
if ($wasInstalled -and $installedApp) {
    Start-Process "shell:AppsFolder\$($installedApp.PackageFamilyName)!App"
    Write-Host "Done. ImmichDrive $($installedApp.Version) is installed and running; your settings were kept."
} else {
    Write-Host "Done. Open ImmichDrive from the Start menu, then enter your Immich server URL and API key."
}

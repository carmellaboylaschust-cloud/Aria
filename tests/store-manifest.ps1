param([string]$ScriptsRoot = (Join-Path $PSScriptRoot '..\engine\scripts'))
$ErrorActionPreference = 'Stop'
. (Join-Path $ScriptsRoot 'common-windows.ps1')

$root = Join-Path $PSScriptRoot ('.store-fixture-' + [guid]::NewGuid().ToString('N'))
$folder = Join-Path $root 'app'
$file = Join-Path $folder 'ChatGPT.exe'
$package = [pscustomobject]@{
  Name = 'OpenAI.Codex'
  InstallLocation = $root
  PackageFamilyName = 'OpenAI.Codex_2p2nqsd0c76g0'
  PackageFullName = 'OpenAI.Codex_1.0.0.0_x64__2p2nqsd0c76g0'
  Version = '1.0.0.0'
  SignatureKind = 'Store'
  IsDevelopmentMode = $false
}
function Assert-AriaManifest {
  param([string]$Case, [object[]]$Entries, [string]$ExpectedId = '')
  $manifest = @{Package = @{Applications = @{Application = $Entries}}}
  $install = ConvertTo-DreamSkinCodexInstall -Package $package -Manifest $manifest
  if (-not $ExpectedId) {
    if ($null -ne $install) { throw "Unexpected application selected for $Case" }
    return
  }
  if ($install.ApplicationId -cne $ExpectedId -or $install.Executable -ine $file -or
      $install.AppUserModelId -cne ($package.PackageFamilyName + '!' + $ExpectedId)) {
    throw "Incorrect Store identity for $Case"
  }
  Assert-DreamSkinCodexDirectLaunchTarget -Codex $install
}

$main = @{Id = 'App'; Executable = 'app/ChatGPT.exe'}
$secondary = @{Id = 'Skydive'; Executable = 'app\ChatGPT.exe'}
$other = @{Id = 'Other'; Executable = 'app/ChatGPT.exe'}
$helper = @{Id = 'CommandRunner'; Executable = 'app/resources/helper.exe'}
try {
  [void][IO.Directory]::CreateDirectory($folder)
  Assert-AriaManifest 'missing binary' @($main, $secondary)
  [IO.File]::WriteAllBytes($file, [byte[]]@())
  Assert-AriaManifest 'legacy' @($other) 'Other'
  Assert-AriaManifest 'single main' @($main, $helper) 'App'
  Assert-AriaManifest 'new package' @($main, $secondary, $helper) 'App'
  Assert-AriaManifest 'reordered' @($helper, $secondary, $main) 'App'
  Assert-AriaManifest 'ambiguous' @($secondary, $other)
  Assert-AriaManifest 'duplicate primary' @($main, $main)
  Assert-AriaManifest 'secondary only' @($secondary)
  Assert-AriaManifest 'wrong executable' @(@{Id='App'; Executable='elsewhere/ChatGPT.exe'}, $secondary)
  $package.SignatureKind = 'Developer'
  Assert-AriaManifest 'non-Store' @($main, $secondary)
  $package.SignatureKind = 'Store'
  $package.IsDevelopmentMode = $true
  Assert-AriaManifest 'development mode' @($main, $secondary)
  'Store manifest selection and validation passed.'
} finally {
  if ([IO.File]::Exists($file)) { [IO.File]::Delete($file) }
  if ([IO.Directory]::Exists($folder)) { [IO.Directory]::Delete($folder) }
  if ([IO.Directory]::Exists($root)) { [IO.Directory]::Delete($root) }
}

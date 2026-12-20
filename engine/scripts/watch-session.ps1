param(
  [int]$WatcherId,
  [int]$WatchPort,
  [string]$WatchBrowserId
)

# Bind wake recovery to the original Windows process, including its birth time.
function Get-AriaDesktopProcessStamp {
  param([int]$Port, $Codex)
  $listeners = @(Get-DreamSkinPortListeners -Port $Port)
  if (-not $listeners.Count -or ($listeners.Count -eq 1 -and -not $listeners[0])) { return $null }
  $owners = @($listeners.OwningProcess | Sort-Object -Unique)
  if ($owners.Count -ne 1 -or @($listeners | Where-Object { $_.LocalAddress -notin @('127.0.0.1','::1') }).Count) { return 'mismatch' }
  $ownerId = [int]$owners[0]
  $started = Get-DreamSkinProcessStartedAt $ownerId
  if (-not $started) { return $null }
  $path = Get-DreamSkinListenerProcessPath -ProcessId $ownerId
  if (-not $path -or -not (Test-DreamSkinPathEqual -Left $path -Right $Codex.Executable)) { return 'mismatch' }
  if ($started -cne (Get-DreamSkinProcessStartedAt $ownerId)) { return 'mismatch' }
  return "$ownerId|$started"
}

function Get-AriaWakeVerdict {
  param([string]$StatePath, [int]$WatcherId, [int]$Port, [string]$BrowserId)
  $state = Read-DreamSkinState $StatePath
  if (-not $state -or $state.injectorPid -ne $WatcherId -or $state.port -ne $Port -or
      $state.browserId -cne $BrowserId -or $state.desktopProcessStamp -cnotmatch '^[1-9][0-9]*\|.+$' -or
      $state.injectorStartedAt -cne (Get-DreamSkinProcessStartedAt $WatcherId)) { return 'changed' }
  $ownerId, $created = $state.desktopProcessStamp -split '\|', 2
  if ((Get-DreamSkinProcessStartedAt ([int]$ownerId)) -cne $created) { return 'ended' }
  $install = Get-DreamSkinCodexInstallFromState $state
  if (-not $install) { return 'changed' }
  $before = Get-AriaDesktopProcessStamp $Port $install
  if (-not $before) { return 'waiting' }
  if ($before -cne $state.desktopProcessStamp) { return 'changed' }
  $identity = Get-DreamSkinCdpBrowserIdentity -Port $Port
  if (-not $identity) { return 'waiting' }
  if ($identity.BrowserId -cne $BrowserId -or (Get-AriaDesktopProcessStamp $Port $install) -cne $before) { return 'changed' }
  return 'verified'
}

if ($MyInvocation.InvocationName -ne '.') {
  $ErrorActionPreference = 'Stop'
  $ProgressPreference = 'SilentlyContinue'
  . (Join-Path $PSScriptRoot 'common-windows.ps1')
  $statePath = Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) 'state.json'
  Get-AriaWakeVerdict -StatePath $statePath -WatcherId $WatcherId -Port $WatchPort -BrowserId $WatchBrowserId
}

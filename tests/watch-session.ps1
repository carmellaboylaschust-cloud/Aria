param([string]$ScriptsRoot=(Join-Path $PSScriptRoot '..\engine\scripts'))
$ErrorActionPreference='Stop'
. (Join-Path $ScriptsRoot 'common-windows.ps1')
. (Join-Path $ScriptsRoot 'watch-session.ps1')
. (Join-Path $ScriptsRoot 'hub-connection.ps1')
$script:DreamHubState=$PSScriptRoot
$script:app='C:\Program Files\WindowsApps\OpenAI.Codex_test\app\ChatGPT.exe'
$script:times=@{71='start-a';89='start-b';93='start-c'}
$script:listener=[pscustomobject]@{LocalAddress='127.0.0.1';OwningProcess=71}
$script:version='original'
$script:registered=$true
$script:running=$true
$script:checks=0
function Get-Process {param($Name,$ErrorAction) if($script:running){[pscustomobject]@{Path=$script:app}}}
function Get-DreamSkinProcessStartedAt([int]$ProcessId){$script:times[$ProcessId]}
function Get-DreamSkinListenerProcessPath([int]$ProcessId){$script:app}
function Get-DreamSkinPortListeners([int]$Port){$script:listener}
function Get-DreamSkinCodexInstallFromState($State){if($script:registered){[pscustomobject]@{Executable=$script:app}}}
function Get-DreamSkinCdpBrowserIdentity([int]$Port){
 if($script:race){$script:listener.OwningProcess=93}
 if($script:version){[pscustomobject]@{BrowserId=$script:version}}
}
$script:fixture=[pscustomobject]@{injectorPid=89;injectorStartedAt='start-b';port=0;browserId='original';desktopProcessStamp='71|start-a'}
function Read-DreamSkinState($Path){$script:fixture}
function Assert-Verdict($want){
 $actual=Get-AriaWakeVerdict 'fixture' 89 0 'original'
 if($actual -cne $want){throw "Expected $want, got $actual"}
 $script:checks++
}
function Assert-Status($want){
 $script:AriaConnectionDue=[DateTime]::MinValue
 $actual=(Get-AriaDesktopConnection).status
 if($actual -cne $want){throw "Expected status $want, got $actual"}
 $script:checks++
}
Assert-Verdict verified
$script:version=$null
Assert-Verdict waiting
$script:version='different'
Assert-Verdict changed
$script:version='original'
$script:listener.LocalAddress='0.0.0.0'
Assert-Verdict changed
$script:listener.LocalAddress='127.0.0.1'
$script:times[71]='later'
Assert-Verdict ended
$script:times[71]='start-a'
$script:registered=$false
Assert-Verdict changed
$script:registered=$true
$script:times[89]='later'
Assert-Verdict changed
$script:times[89]='start-b'
$script:race=$true
Assert-Verdict changed
$script:race=$false
$script:listener=$null
Assert-Verdict waiting
$script:fixture.desktopProcessStamp=$null
Assert-Verdict changed
Assert-Status recovering
$script:AriaReconnectSince=[DateTime]::UtcNow.AddMinutes(-1)
Assert-Status unconnected
$script:running=$false
Assert-Status closed
Write-Output "watch-session: $script:checks checks passed"

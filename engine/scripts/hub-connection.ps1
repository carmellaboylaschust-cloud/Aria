$script:AriaConnectPending=$null;$script:AriaConnectionCache=$null;$script:AriaConnectionDue=[DateTime]::MinValue
function Get-AriaDesktopConnection {
 if($script:AriaConnectionCache -and [DateTime]::UtcNow -lt $script:AriaConnectionDue){return $script:AriaConnectionCache}
 $script:AriaConnectionDue=[DateTime]::UtcNow.AddSeconds(5)
 $running=@(Get-Process -Name ChatGPT -ErrorAction SilentlyContinue|Where-Object {try{$_.Path -like '*\WindowsApps\OpenAI.Codex_*\app\ChatGPT.exe'}catch{$false}})
 $status=if($running.Count){'unconnected'}else{'closed'}
 try{
  $state=Read-DreamSkinState (Join-Path $script:DreamHubState 'state.json')
  if($running.Count -and $state.injectorStartedAt -and (Get-DreamSkinProcessStartedAt $state.injectorPid) -ceq $state.injectorStartedAt){
   $status='recovering'
  }
  if($running.Count -and $state.port -gt 1024 -and @([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()|Where-Object Port -eq $state.port).Count){
   $request=[Net.HttpWebRequest]::Create('http://127.0.0.1:'+([int]$state.port)+'/json/version');$request.Proxy=$null;$request.AllowAutoRedirect=$false;$request.Timeout=350;$request.ReadWriteTimeout=350
   $response=$request.GetResponse();try{$reader=[IO.StreamReader]::new($response.GetResponseStream());try{$version=$reader.ReadToEnd()|ConvertFrom-Json}finally{$reader.Dispose()}}finally{$response.Dispose()}
   $url=[string]$version.webSocketDebuggerUrl
   if((Test-DreamSkinWebSocketUrl $url $state.port) -and ([uri]$url).AbsolutePath -ceq ('/devtools/browser/'+$state.browserId)){
    $status=if($status -eq 'recovering'){'connected'}else{'repairable'}
   }else{$status='unconnected'}
  }
 }catch{}
 if($status -eq 'recovering'){
  if(-not $script:AriaReconnectSince){$script:AriaReconnectSince=[DateTime]::UtcNow}
  if(([DateTime]::UtcNow-$script:AriaReconnectSince).TotalSeconds -gt 45){$status='unconnected'}
 }else{$script:AriaReconnectSince=$null}
 $script:AriaConnectionCache=[pscustomobject]@{status=$status;waitingForExit=([bool]$script:AriaConnectPending)}
 return $script:AriaConnectionCache
}
function Update-AriaPendingConnection {
 if(-not $script:AriaConnectPending){return}
 if([DateTime]::UtcNow -gt $script:AriaConnectPending){$script:AriaConnectPending=$null;$script:AriaConnectionDue=[DateTime]::MinValue;Send-HubMessage @{type='notice';message='连接等待已结束，需要时可再次点击等待退出。'};return}
 $connection=Get-AriaDesktopConnection
 if($connection.status -ne 'closed' -or $script:LaunchInFlight){return}
 if(-not $script:HubLatestData){$script:NextData=[DateTime]::MinValue;return}
 $script:AriaConnectPending=$null;$script:AriaConnectionDue=[DateTime]::MinValue
 $data=$script:HubLatestData;$theme=@($data.themes|Where-Object id -ceq $data.activeId|Select-Object -First 1);if(-not $theme.Count){$theme=@($data.themes|Select-Object -First 1)}
 if(-not $theme.Count){Send-HubMessage @{type='notice';message='请先选择一张普通皮肤，再启动桌面端。'};return}
 Start-HubAction ([pscustomobject]@{id=0;action='launch';themeId=$theme[0].id;prompt=''})
 Send-HubMessage @{type='launchProgress';message='已检测到桌面端退出，正在接续带背景启动。'}
}

function Start-AriaDesktopFromHub {
 if($script:LaunchInFlight){throw '桌面端正在启动，请稍等。'}
 $script:AriaConnectionDue=[DateTime]::MinValue
 $connection=Get-AriaDesktopConnection
 if($connection.status -eq 'recovering'){
  throw '正在重新检查原来的换肤连接，请稍候。'
 }
 if($connection.status -eq 'unconnected'){
  $script:AriaConnectPending=[DateTime]::UtcNow.AddMinutes(10);$script:AriaConnectionDue=[DateTime]::MinValue;$script:NextData=[DateTime]::MinValue
  return [pscustomobject]@{waitingForExit=$true;message='已等待连接。请保存工作并自行退出桌面端，Aria 会自动带背景启动，无需快捷方式。'}
 }
 $data=$script:HubLatestData;if(-not $data){$script:NextData=[DateTime]::MinValue;throw '正在准备皮肤库，请稍后再试。'};$theme=@($data.themes|Where-Object id -ceq $data.activeId|Select-Object -First 1)
 if(-not $theme.Count){$theme=@($data.themes|Select-Object -First 1)}
 if(-not $theme.Count){throw '请先在“我的皮肤”添加一张普通背景。'}
 Start-HubAction ([pscustomobject]@{id=0;action='launch';themeId=$theme[0].id;prompt=''})
 Send-HubMessage @{type='launchProgress';message='正在打开桌面端并连接换肤服务，可以继续浏览。'}
 return [pscustomobject]@{waitingForExit=$false;message='正在打开桌面端并连接换肤服务'}
}

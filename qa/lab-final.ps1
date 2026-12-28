param([Parameter(Mandatory)][string]$Control)
$ErrorActionPreference='Stop'
$labRoot=Join-Path (Get-Location) ('tmp\host-'+[guid]::NewGuid().ToString('N'))
$env:SMILEY_HOME=Join-Path $labRoot 'data'
$pkg=Join-Path $labRoot 'package'
New-Item -ItemType Directory -Path $pkg | Out-Null
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class WallpaperLab {
[DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern IntPtr FindWindowW(string cls,string title);
[DllImport("user32.dll")] public static extern IntPtr GetParent(IntPtr h);
[DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
[DllImport("user32.dll")] public static extern IntPtr SendMessageTimeoutW(IntPtr h,uint m,IntPtr wp,IntPtr lp,uint flags,uint to,out IntPtr result);
[DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h,out uint pid);
}
'@
function Get-LabWindow {
 $line=& $Control status
 if($line -match '^host=0x([0-9a-f]+)'){return [IntPtr]::new([Convert]::ToInt64($Matches[1],16))}
 throw 'Unexpected lab status'
}
if ((Get-LabWindow) -ne [IntPtr]::Zero -or (& $Control status) -notmatch '^host=0x0 '){throw "Lab is already in use"}
$source=Get-Item 'target\release\EventHorizon.exe'
Copy-Item -LiteralPath $source.FullName -Destination $pkg
$trace=Join-Path $labRoot 'trace.csv'
@{Title='Event Horizon QA';FileName='EventHorizon.exe';Type=0;Arguments=('--seconds 35 --trace "'+$trace+'"')} | ConvertTo-Json | Set-Content "$pkg\LivelyInfo.json" -Encoding utf8
$result=& $Control import $pkg
if ($result -notmatch '([0-9a-f]{64})'){throw "Import failure $result"}
$digest=$Matches[1]
$child=$null
$hostPid=0u
try{
 & $Control select $digest --trust-this-digest --always
 $deadline=[DateTime]::UtcNow.AddSeconds(20)
 do {
   Start-Sleep -Milliseconds 400
   $lh=Get-LabWindow
   if($lh -ne [IntPtr]::Zero){[void][WallpaperLab]::GetWindowThreadProcessId($lh,[ref]$hostPid)}
   $status=(& $Control status|Out-String).Trim()
 } until ($status -match 'Playing.*?pid\s+(\d+).*?HWND\s+0x([0-9a-f]+)' -or [DateTime]::UtcNow -ge $deadline)
 Write-Output $status
 if($status -notmatch 'Playing.*?pid\s+(\d+).*?HWND\s+0x([0-9a-f]+)'){throw 'No native player after bounded startup wait'}
 $child=Get-Process -Id ([int]$Matches[1])
 $wnd=[IntPtr]::new([Convert]::ToInt64($Matches[2],16))
 $owner=0u
 [void][WallpaperLab]::GetWindowThreadProcessId($wnd,[ref]$owner)
 if ($owner -ne $child.Id -or !$child.Path.StartsWith($env:SMILEY_HOME) -or (Get-FileHash $child.Path).Hash -ne (Get-FileHash $source.FullName).Hash){throw 'Wrong player'}
 if ([WallpaperLab]::GetParent($wnd) -eq [IntPtr]::Zero){throw 'Missing desktop parent'}
 $modules=$child.Modules.ModuleName
 if ($modules -match 'WebView|Chrom(e|ium)' -or !($modules -match 'd3d12')){throw 'Renderer mismatch'}
 $res=[IntPtr]::Zero
 [void][WallpaperLab]::SendMessageTimeoutW($wnd,132,0,123,2,500,[ref]$res)
 if($res.ToInt64() -ne -1){throw 'Not transparent to hit testing'}
 Write-Output 'Reparented, DX12 loaded, native hit testing transparent'
 $pos=([IntPtr](1200*65536+600))
 foreach($msg in 512,513,514){
   [void][WallpaperLab]::SendMessageTimeoutW($wnd,$msg,0,$pos,2,500,[ref]$res)
 }
 Start-Sleep -Milliseconds 1250
 & $Control pause
 Start-Sleep -Seconds 1
 $status=(& $Control status|Out-String).Trim()
 Write-Output $status
 if ($status -notmatch 'Paused' -or [WallpaperLab]::IsWindowVisible($wnd)){throw 'Pause failed'}
 & $Control resume
 Start-Sleep -Seconds 2
 $status=(& $Control status|Out-String).Trim()
 Write-Output $status
 if ($status -notmatch 'Playing' -or ![WallpaperLab]::IsWindowVisible($wnd)){throw 'Resume failed'}
} finally {
 if ((Get-LabWindow) -ne [IntPtr]::Zero){& $Control quit}
 Start-Sleep -Seconds 2
 if ($hostPid -and (Get-LabWindow) -ne [IntPtr]::Zero){
    $live=0u
    [void][WallpaperLab]::GetWindowThreadProcessId((Get-LabWindow),[ref]$live)
    if($live -eq $hostPid -and (Get-Process -Id $live).Path -eq (Join-Path (Split-Path $Control) 'smiley-host.exe')){Stop-Process -Id $live}
 }
 if($child -and !$child.HasExited -and $child.Path.StartsWith($env:SMILEY_HOME)){$child.Kill()}
 Write-Output "Lab closed $((Get-LabWindow) -eq [IntPtr]::Zero)"
}
if (Test-Path $trace) {
 Copy-Item $trace 'tmp\kuda-smiley.csv' -Force
 Get-Content $trace | Select-Object -Last 2
}

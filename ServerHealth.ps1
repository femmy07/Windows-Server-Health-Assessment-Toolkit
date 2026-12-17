#requires -Version 7.2
<#
.SYNOPSIS
Offline server health demonstration or explicitly selected local Windows Server review.
.EXAMPLE
./ServerHealth.ps1 -OpenReport
.EXAMPLE
./ServerHealth.ps1 -Mode Local -OutputRoot C:\PrivateReports
#>
[CmdletBinding()]
param(
 [ValidateSet('Demo','HealthyDemo','Local')][string]$Mode='Demo',
 [ValidateNotNullOrEmpty()][string]$OutputRoot=(Join-Path $PSScriptRoot 'reports'),
 [switch]$OpenReport
)
$ErrorActionPreference='Stop'
$now=[datetime]::UtcNow
$rows=[Collections.Generic.List[object]]::new()
function Add-Result($Area,$Check,$State,$Value,$Advice) {
 $rows.Add([pscustomobject][ordered]@{
  Area=[string]$Area;Check=[string]$Check;Status=$State;Observation=[string]$Value;Recommendation=[string]$Advice
 })
}
function Read-Check($Area,$Check,[scriptblock]$Query) {
 try { & $Query } catch {
  Add-Result $Area $Check 'Unknown' $_.Exception.GetType().Name 'Check local privileges, provider availability and installed management tools.'
 }
}
function Measure-Load($Area,$Check,$Percent,$Warn,$Critical,$Advice) {
 if ($null -eq $Percent -or [double]::IsNaN($Percent) -or $Percent -lt 0 -or $Percent -gt 100) {
  Add-Result $Area $Check Unknown 'Invalid reading' 'Verify the metric source.'; return
 }
 $state=if ($Percent -ge $Critical) {'Critical'} elseif ($Percent -ge $Warn) {'Warning'} else {'OK'}
 if ($state -eq 'OK') {$Advice='No threshold exceeded.'}
 Add-Result $Area $Check $state ("{0:N1}% used" -f $Percent) $Advice
}
function Measure-Uptime($days) {
 if ($days -lt 0) {throw 'Invalid boot time'}
 if ($days -ge 60) {Add-Result System Uptime Warning "$days days" 'Check patch history and the maintenance window. Uptime alone does not require a restart.'}
 else {Add-Result System Uptime OK "$days days" 'No threshold exceeded.'}
}
function Measure-Service($name,$state) {
 if ($state -eq 'Running') {Add-Result Services $name OK $state 'Running at collection time.'}
 elseif (!$state) {Add-Result Services $name Unknown 'No data' 'Check service visibility.'}
 else {Add-Result Services $name Critical $state 'Confirm expected state and dependencies. Review recent service events before intervening.'}
}
function Measure-Events($log,$critical,$errors,$top) {
 $state=if ($critical -gt 0) {'Critical'} elseif ($errors -gt 0) {'Warning'} else {'OK'}
 $action=if ($state -eq 'OK') {'No matching events in the last 24 hours.'} else {'Check provider, event ID and recurrence in Event Viewer. Historical events may already be resolved.'}
 Add-Result Events $log $state "$critical critical, $errors errors in 24h. $top" $action
}
function Measure-Cert($name,$days) {
 $state=if ($days -lt 7) {'Critical'} elseif ($days -lt 30) {'Warning'} else {'OK'}
 $action=if ($state -eq 'OK') {'No expiry threshold exceeded.'} else {'Check active bindings and renewal ownership before replacing a certificate.'}
 $text=if ($days -lt 0) {'Expired'} else {"$days full days remaining"}
 Add-Result Certificates $name $state $text $action
}
function Measure-Updates($count,$reboot) {
 if ($null -eq $count) {Add-Result Patching 'Cached updates' Unknown 'No complete result' 'Check the update agent and last successful scan.'}
 elseif ($count -gt 0) {Add-Result Patching 'Cached updates' Warning "$count pending software updates" 'Validate applicability against the current patch platform and schedule approved changes.'}
 else {Add-Result Patching 'Cached updates' Info 'Zero visible in cache' 'Confirm scan freshness. Cached data cannot establish compliance.'}
 if ($reboot -isnot [bool]) {Add-Result Patching 'Update reboot' Unknown 'Unavailable' 'Check Windows Update Agent.'}
 elseif ($reboot) {Add-Result Patching 'Update reboot' Warning 'Requested' 'Coordinate a maintenance window and verify workload failover first.'}
 else {Add-Result Patching 'Update reboot' OK 'No WUA restart request' 'Other applications may still require a restart.'}
}
function Measure-Replication($total,$failed) {
 if (!$total) {Add-Result Identity 'AD replication' Unknown 'No inbound records' 'Confirm topology. A single domain controller can have no peers.'}
 elseif ($failed) {Add-Result Identity 'AD replication' Critical "$failed of $total records show errors" 'Review inbound partner results, DNS and connectivity with the directory owner.'}
 else {Add-Result Identity 'AD replication' OK "$total inbound records without reported errors" 'Check replication freshness separately.'}
}
function Measure-Zones($total,$bad) {
 if (!$total) {Add-Result DNS Zones Unknown 'No zones' 'Confirm the intended DNS server role.'}
 elseif ($bad) {Add-Result DNS Zones Warning "$bad of $total paused or shut down" 'Confirm zone status and test representative lookups.'}
 else {Add-Result DNS Zones OK "$total zones available" 'Zone state alone does not verify name resolution.'}
}
function Measure-Scope($name,$percent) {
 Measure-Load DHCP $name $percent 80 95 'Review lease demand, active reservations and scope capacity.'
}
function Read-Lab($healthy) {
 if ($healthy) {
  $cpu=29; $memory=61; $disk=66; $scope=57; $days=110; $pending=0; $errors=0
 } else {
  $cpu=37; $memory=84; $disk=94; $scope=89; $days=5; $pending=4; $errors=7
 }
 Measure-Load System CPU $cpu 80 95 'Review sustained processor demand.'
 Measure-Load System Memory $memory 80 95 'Review memory trends and committed bytes before resizing.'
 Measure-Load Storage 'C:' $disk 80 90 'Review growth and backup retention. Plan capacity before removing data.'
 Measure-Uptime 23
 foreach ($name in 'EventLog','RpcSs','Winmgmt','NTDS','DNS','DHCPServer') {Measure-Service $name Running}
 $top=if ($errors) {'Most frequent: ExampleService / 7031'} else {''}
 Measure-Events System 0 $errors $top
 Measure-Events Application 0 0 ''
 Measure-Cert 'CN=web.woodland.example' $days
 Measure-Updates $pending (!$healthy)
 Measure-Replication 4 0
 Measure-Zones 3 0
 Measure-Scope '192.0.2.0' $scope
}
function Read-Server($os) {
 Read-Check System CPU {
  $loads=@(Get-CimInstance Win32_Processor | ForEach-Object {if ($null -eq $_.LoadPercentage) {throw 'No CPU data'};[double]$_.LoadPercentage})
  if (!$loads.Count) {throw 'Missing CPU'}
  Measure-Load System CPU (($loads | Measure-Object -Average).Average) 80 95 'Repeat sampling and review sustained CPU usage.'
 }
 Read-Check System Memory {
  if (!$os.TotalVisibleMemorySize -or $null -eq $os.FreePhysicalMemory) {throw 'No memory data'}
  Measure-Load System Memory (100*(1-$os.FreePhysicalMemory/$os.TotalVisibleMemorySize)) 80 95 'Check available memory trends, paging and working sets.'
 }
 Read-Check System Uptime {
  Measure-Uptime ([math]::Floor(($now-$os.LastBootUpTime.ToUniversalTime()).TotalDays))
 }
 Read-Check Storage 'Fixed disks' {
  $volumes=@(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3')
  if (!$volumes.Count) {throw 'No disks'}
  foreach ($v in $volumes) {
   $pct=if ($v.Size -and $null -ne $v.FreeSpace) {100*(1-$v.FreeSpace/$v.Size)}
   Measure-Load Storage $v.DeviceID $pct 80 90 'Review growth and backup retention before cleanup or expansion.'
  }
 }
 foreach ($service in 'EventLog','RpcSs','Winmgmt') {
  Read-Check Services $service {Measure-Service $service (Get-Service -Name $service).Status.ToString()}
 }
 foreach ($log in 'System','Application') {
  Read-Check Events $log {
   $events=@()
   try {$events=@(Get-WinEvent -FilterHashtable @{LogName=$log;Level=1,2;StartTime=$now.AddDays(-1).ToLocalTime();EndTime=$now.ToLocalTime()} -ErrorAction Stop)}
   catch {if ($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*') {throw}}
   $crit=@($events | Where-Object Level -eq 1).Count
   $top=if ($events.Count) {
    $group=$events | Group-Object ProviderName,Id | Sort-Object Count -Descending | Select-Object -First 1
    "Most frequent: $($group.Name) ($($group.Count))"
   } else {''}
   Measure-Events $log $crit ($events.Count-$crit) $top
  }
 }
 Read-Check Certificates 'Local computer Personal store' {
  $certs=@(Get-ChildItem Cert:\LocalMachine\My)
  if (!$certs.Count) {Add-Result Certificates 'Personal store' Info 'Empty' 'Confirm whether this server needs a certificate.'}
  foreach ($cert in $certs) {
   Measure-Cert "$($cert.Subject) [$($cert.Thumbprint.Substring(0,8))]" ([math]::Floor(($cert.NotAfter.ToUniversalTime()-$now).TotalDays))
  }
 }
 $pending=$null; $reboot=$null
 try {
  $session=New-Object -ComObject Microsoft.Update.Session
  $search=$session.CreateUpdateSearcher()
  $search.Online=$false
  $search.CanAutomaticallyUpgradeService=$false
  $result=$search.Search("IsInstalled=0 and IsHidden=0 and Type='Software'")
  if ($result.ResultCode -eq 2) {$pending=$result.Updates.Count}
 } catch { $pending=$null }
 try {$reboot=(New-Object -ComObject Microsoft.Update.SystemInfo).RebootRequired} catch {$reboot=$null}
 Measure-Updates $pending $reboot
 $roles=[ordered]@{'AD-Domain-Services'='NTDS';'DNS'='DNS';'DHCP'='DHCPServer'}
 foreach ($role in $roles.Keys) {
  Read-Check Roles $role {
   $feature=Get-WindowsFeature -Name $role
   if ($null -eq $feature.Installed) {throw 'Role unavailable'}
   if (!$feature.Installed) {Add-Result Roles $role 'N/A' 'Not installed' 'Role-specific checks skipped.';return}
   $svc=$roles[$role]
   Measure-Service $svc (Get-Service $svc).Status.ToString()
   switch ($role) {
    'AD-Domain-Services' {
     $partners=@(Get-ADReplicationPartnerMetadata -Target $env:COMPUTERNAME -Scope Server -PartnerType Inbound -Partition '*')
     if (@($partners | Where-Object {$null -eq $_.LastReplicationResult}).Count) {throw 'Missing result'}
     Measure-Replication $partners.Count @($partners | Where-Object {$_.LastReplicationResult -ne 0}).Count
    }
    'DNS' {
     $zones=@(Get-DnsServerZone)
     if (@($zones | Where-Object {$null -eq $_.IsPaused -or $null -eq $_.IsShutdown}).Count) {throw 'Missing zone status'}
     Measure-Zones $zones.Count @($zones | Where-Object {$_.IsPaused -or $_.IsShutdown}).Count
    }
    'DHCP' {
     $scopes=@(Get-DhcpServerv4ScopeStatistics)
     if (!$scopes.Count) {Add-Result DHCP 'IPv4 scopes' Info 'No scopes' 'Confirm intended scope configuration.'}
     foreach ($scope in $scopes) {Measure-Scope ([string]$scope.ScopeId) $scope.PercentageInUse}
    }
   }
  }
 }
}
function Encode-Text($value) {[Net.WebUtility]::HtmlEncode([string]$value)}
if ($Mode -eq 'Local') {
 if (!$IsWindows) {throw 'Local mode requires Windows Server. Use Demo on other systems.'}
 $os=Get-CimInstance Win32_OperatingSystem
 if ($os.ProductType -notin 2,3) {throw 'Local mode supports Windows Server only. Use Demo on client Windows.'}
 $machine=$env:COMPUTERNAME
 $caption=$os.Caption
 $label='LOCAL SERVER'
 Read-Server $os
} else {
 $machine='LAB-SRV01'
 $caption='Fictional Windows Server lab'
 $label=if ($Mode -eq 'Demo') {'OFFLINE DEMO'} else {'OFFLINE DEMO / RECOVERY'}
 Read-Lab ($Mode -eq 'HealthyDemo')
}
$states='Critical','Warning','Unknown','OK','Info','N/A'
$stats=@{}
foreach ($key in $states) {$stats[$key]=@($rows | Where-Object Status -eq $key).Count}
$decision=if ($stats.Critical) {'CRITICAL'} elseif ($stats.Warning) {'REVIEW'} elseif ($stats.Unknown -or !$stats.OK) {'INCOMPLETE'} else {'NO ALERTS'}
$orderedRows=@($rows | Sort-Object @{Expression={[array]::IndexOf($states,$_.Status)}},Area,Check)
$dir=Join-Path $OutputRoot ($Mode+'-'+$now.ToString('yyyyMMdd-HHmmss')+'-'+[guid]::NewGuid().ToString('N').Substring(0,8))
New-Item -Path $dir -ItemType Directory -Force | Out-Null
$dir=(Resolve-Path -LiteralPath $dir).Path
$csv=Join-Path $dir 'Checks.csv'
$html=Join-Path $dir 'Dashboard.html'
$fields='Area','Check','Status','Observation','Recommendation'
$orderedRows | ForEach-Object {
 $line=[ordered]@{}
 foreach ($field in $fields) {
  $v=[string]$_.$field
  if ($v -match '^[\s\p{C}]*[=+@-]') {$v="'$v"}
  $line[$field]=$v
 }
 [pscustomobject]$line
} | Export-Csv -LiteralPath $csv -Encoding utf8BOM
& {
@"
<!doctype html><html lang="en-GB"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Server health | $(Encode-Text $machine)</title>
<style>
*{box-sizing:border-box}body{font:15px/1.45 system-ui,sans-serif;background:#edf3f7;color:#193249;margin:0}main{max-width:1320px;margin:auto;padding:3%}
header{padding:28px;background:#112f47;color:#fff;border-top:5px solid #31ccbd;border-radius:12px}header b{letter-spacing:2px;font-size:12px;color:#89ece1}h1{font-size:clamp(23px,3vw,36px);margin:10px 0}header p{margin:0;color:#d1e1ec}
section{display:grid;grid-template-columns:repeat(auto-fit,minmax(120px,1fr));gap:12px;margin:22px 0}article{background:white;border-radius:9px;padding:16px;border-bottom:3px solid currentColor}strong{display:block;font-size:28px}
.Critical{color:#ac2438}.Warning{color:#914600}.Unknown{color:#5c3c99}.OK{color:#006753}.Info{color:#125681}
h2{font-size:19px}div{overflow:auto;border-radius:10px}table{width:100%;border-collapse:collapse;background:white;font-size:14px}td,th{text-align:left;padding:12px;vertical-align:top;border-bottom:1px solid #dae4ec}th{background:#165467;color:white}tr:nth-child(even){background:#f8fbfd}td:nth-child(3){font-weight:700}td{overflow-wrap:anywhere}td:first-child,td:nth-child(3),th{white-space:nowrap;overflow-wrap:normal}@media screen{table{min-width:900px}td:nth-child(2){min-width:16em;width:20%}td:nth-child(4){width:25%}}footer{color:#435968;padding:20px 0}
@media print{main{padding:0}body{background:white}header,header p,header b,th{color:black;background:white}section{display:flex}article{padding:6px}td,th{font-size:10px;padding:5px}tr{break-inside:avoid}div{overflow:visible}}
</style></head><body><main><header><b>$(Encode-Text $label) &nbsp; / &nbsp; $decision</b><h1>Windows Server health assessment</h1><p>$(Encode-Text $machine) &middot; $(Encode-Text $caption) &middot; $($now.ToString('u'))</p></header><section>
"@
 foreach ($key in $states) {"<article class='$key'>$key<strong>$($stats[$key])</strong></article>"}
 '</section>'
 if ($Mode -ne 'Local') {'<p>Simulated data only. No live server checks were performed.</p>'}
 if ($stats.Unknown) {'<p><b>Coverage incomplete.</b> Resolve unknown checks before relying on this report.</p>'}
 "<h2>$($rows.Count) checks by priority</h2><div><table><thead><tr>"
 foreach ($field in $fields) {"<th>$field</th>"}
 '</tr></thead><tbody>'
 foreach ($row in $orderedRows) {
  '<tr>'
  foreach ($field in $fields) {
   $class=if ($field -eq 'Status') {$row.Status} else {''}
   "<td class='$class'>$(Encode-Text $row.$field)</td>"
  }
  '</tr>'
 }
 '</tbody></table></div><footer>Point-in-time observations. Confirm trends and business impact before acting. Update counts use cached information. No remediation has been performed.</footer></main></body></html>'
} | Set-Content -LiteralPath $html -Encoding utf8
[pscustomobject]@{Mode=$Mode;Status=$decision;Critical=$stats.Critical;Warnings=$stats.Warning;Unknown=$stats.Unknown;Report=$html;CSV=$csv}
if ($OpenReport) {Invoke-Item -LiteralPath $html}

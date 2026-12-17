#requires -Version 7.2
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$tool=Join-Path $root 'ServerHealth.ps1'
$tmp=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
function Assert-Case($success,$description) {
 if (!$success) {throw "FAILED $description"}
 "PASS $description"
}
try {
 $bad=& $tool -OutputRoot $tmp
 $good=& $tool -Mode HealthyDemo -OutputRoot $tmp
 $table=@(Import-Csv -LiteralPath $bad.CSV)
 Assert-Case ($bad.Mode -eq 'Demo' -and $bad.Status -eq 'CRITICAL') 'offline by default'
 Assert-Case ($table.Count -eq 18 -and $bad.Critical -eq 2 -and $bad.Warnings -eq 5) 'baseline totals'
 Assert-Case ($good.Status -eq 'NO ALERTS' -and $good.Critical -eq 0 -and $good.Warnings -eq 0) 'recovery fixture'
 Assert-Case ($good.Report -ne $bad.Report -and (Test-Path $bad.Report)) 'separate runs'
 Assert-Case ((Get-Content -Raw -LiteralPath $bad.Report).Contains('Simulated data only')) 'offline banner'
 # Import assessment functions into this isolated test scope using Demo only.
 . $tool -OutputRoot $tmp | Out-Null
 $rows.Clear()
 foreach ($n in @(79,80,89,90,100,101,$null)) {Measure-Load Storage Test $n 80 90 'Review'}
 Assert-Case (($rows.Status -join ',') -eq 'OK,Warning,Warning,Critical,Critical,Unknown,Unknown') 'load boundaries and missing data'
 $rows.Clear()
 foreach ($days in -1,0,6,7,29,30) {Measure-Cert Test $days}
 Assert-Case (($rows.Status -join ',') -eq 'Critical,Critical,Critical,Warning,Warning,OK') 'certificate boundaries'
 $rows.Clear()
 Measure-Updates $null $null
 Assert-Case (($rows.Status -join ',') -eq 'Unknown,Unknown') 'missing update evidence'
 $rows.Clear()
 Measure-Updates 0 $false
 Assert-Case ($rows[0].Status -eq 'Info') 'empty cache is not compliance'
 $rows.Clear()
 Measure-Replication 0 0
 Measure-Replication 2 1
 Assert-Case (($rows.Status -join ',') -eq 'Unknown,Critical') 'replication topology and errors'
 $rows.Clear()
 Measure-Scope Test 95
 Measure-Zones 4 1
 Measure-Service Test Stopped
 Measure-Events System 1 0 ''
 Assert-Case (($rows.Status -join ',') -eq 'Critical,Warning,Critical,Critical') 'role checks, service and events'
 $rows.Clear()
 Read-Check System Test {throw 'Simulated denied query'}
 Assert-Case ($rows[0].Status -eq 'Unknown') 'collector failure'
 Assert-Case ((Encode-Text '<script>') -eq '&lt;script&gt;') 'HTML encoding'
 # Local guard is tested without executing the collector, even on a server.
 function Get-CimInstance { [pscustomobject]@{ProductType=1} }
 $blocked=$false
 try { & $tool -Mode Local -OutputRoot $tmp | Out-Null }
 catch { $blocked=$_.Exception.Message -like 'Local mode*' }
 Assert-Case $blocked 'non-server guard'
 # Feed fabricated cmdlet responses to the collector. Block every real query.
 function Get-CimInstance {
  param($ClassName,$Filter)
  if ($ClassName -eq 'Win32_Processor') {return [pscustomobject]@{LoadPercentage=33}}
  [pscustomobject]@{DeviceID='C:';Size=100;FreeSpace=7}
 }
 function Get-Service { [pscustomobject]@{Status='Running'} }
 function Get-WinEvent { [pscustomobject]@{ProviderName='Example';Id=1;Level=2} }
 function Get-ChildItem { [pscustomobject]@{Subject='CN=mock';Thumbprint='12345678123';NotAfter=$now.AddDays(3)} }
 function New-Object { throw 'WUA unavailable in simulation' }
 function Get-WindowsFeature { [pscustomobject]@{Installed=$true} }
 function Get-ADReplicationPartnerMetadata { [pscustomobject]@{LastReplicationResult=0} }
 function Get-DnsServerZone { [pscustomobject]@{IsPaused=$false;IsShutdown=$false} }
 function Get-DhcpServerv4ScopeStatistics { [pscustomobject]@{ScopeId='192.0.2.0';PercentageInUse=87} }
 $rows.Clear()
 Read-Server ([pscustomobject]@{TotalVisibleMemorySize=100;FreePhysicalMemory=30;LastBootUpTime=$now.AddDays(-12)})
 Assert-Case ($rows.Count -eq 18 -and @($rows | Where-Object Status -eq 'Unknown').Count -eq 2) 'simulated server with unavailable WUA'
 Assert-Case (@($rows | Where-Object Status -eq Critical).Count -eq 2 -and @($rows | Where-Object Status -eq Warning).Count -eq 3) 'simulated server alert totals'
} finally {
 if (Test-Path -LiteralPath $tmp) {Remove-Item -LiteralPath $tmp -Recurse -Force}
}

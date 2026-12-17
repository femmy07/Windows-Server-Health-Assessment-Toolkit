# Windows Server assessment runbook

## Before collection

1. Confirm permission, target name, maintenance constraints and a protected destination. Start with a non-production host and the least privileges appropriate for the checks.
2. Use PowerShell 7.2+ on Windows Server. CIM, event logs, certificate storage, the Windows Update Agent and applicable role modules must be accessible. ServerManager, ActiveDirectory, DnsServer and DhcpServer may require Windows compatibility support. The tool does not install roles or grant rights.
3. Use Demo on client Windows. Local mode accepts only domain controllers and member or standalone servers. If the OS cannot be verified, the run stops.
4. Review the data before sharing. Reports may include machine names, certificate subjects, partial thumbprints, error identifiers and internal IP ranges. Never publish real reports. Git ignore rules do not protect manual web uploads.

## Interpret observations

| Check | Rule | Follow-up |
| --- | --- | --- |
| CPU and memory | 80% warning, 95% critical | CPU is the mean of available processor load readings. Memory is visible physical memory less free memory. Repeat under normal load and correlate with paging or process trends. |
| Fixed logical disks | 80% warning, 90% critical | Check capacity and growth per drive. Mount-point-only volumes may be absent. Confirm backup and retention rules before any cleanup. |
| Uptime | 60 full days triggers review | Compare boot time with maintenance records. Avoid scheduling a restart on uptime alone. |
| Core services | EventLog, RpcSs and Winmgmt expected running | Check dependencies, change records and recent events. A role service is expected only when installed. |
| Events | Any critical event is critical. Any error otherwise triggers review. | System and Application logs only, over 24 hours. The most common provider/ID is a triage clue. High-volume logs can increase memory use. |
| Certificates | Under 7 full days critical, under 30 warning | LocalMachine Personal store only. Confirm actual service bindings, trust, private key availability and renewal owner separately. |
| Updates | Non-hidden pending software updates trigger review | Uses the Windows Update Agent's offline cache. Scan age is unknown. Compare with the authoritative update platform. Reboot status covers WUA only. |
| AD DS | Non-zero last inbound replication result is critical | Review partner and partition history. Zero partners is unknown. Check replication age, SYSVOL and domain controller diagnostics separately. |
| DNS | Paused or shut-down zone triggers review | Verify records, forwarders and resolution from affected networks. The tool performs no DNS query tests. |
| DHCP | IPv4 scope 80% warning, 95% critical | Confirm demand, leases and exclusions. IPv6 and failover state are outside scope. |

## Recovery exercise

For the simulated disk alert, record the application owner, inspect retention policy, confirm recoverable backups and calculate growth before proposing a capacity change. For the certificate alert, inventory bindings and validate a replacement and rollback plan in a lab. Record the approval and post-change check. Run HealthyDemo to illustrate a candidate result. It does not verify real remediation.

## Live pilot acceptance

Compare a first report with Server Manager, Event Viewer, certificate management and the organisation's patch system. Check each installed role with its management console. Resolve missing coverage before relying on results. Record OS build, PowerShell version, privileges, timestamps and differences privately. Repeat after approved changes. No rollback of system configuration is required by this read-only collector. Retain or dispose of reports under local policy.

## Microsoft references

- [Windows Update searcher properties](https://learn.microsoft.com/windows/win32/wua_sdk/iupdatesearcher-properties)
- [Inbound replication metadata](https://learn.microsoft.com/powershell/module/activedirectory/get-adreplicationpartnermetadata)
- [Windows event filtering](https://learn.microsoft.com/powershell/module/microsoft.powershell.diagnostics/get-winevent)
- [DHCP IPv4 scope statistics](https://learn.microsoft.com/powershell/module/dhcpserver/get-dhcpserverv4scopestatistics)

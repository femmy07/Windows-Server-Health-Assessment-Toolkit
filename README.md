# Windows Server Health Assessment Toolkit

**Barry Akintade · Infrastructure portfolio · v1.0.0-rc.1**

A single PowerShell script reviews a Windows server and prioritises follow-up work. Try it on a personal PC with synthetic data. Explicit local mode reads the current Windows Server host and writes reports. There is no remote scanning, automated repair, update installation or reboot.

## Start with the demonstration

Use PowerShell 7.2 or newer. From the extracted project directory, run the following commands. The standalone ServerHealth.ps1 file also works without the rest of the project.

```powershell
./ServerHealth.ps1 -OpenReport
./ServerHealth.ps1 -Mode HealthyDemo -OpenReport
```

| Scenario | Critical | Warning | Unknown | Result |
| --- | ---: | ---: | ---: | --- |
| [Demo](sample/Demo.html) | 2 | 5 | 0 | CRITICAL |
| [HealthyDemo](sample/HealthyDemo.html) | 0 | 0 | 0 | NO ALERTS |

Both scenarios contain 18 checks. The first simulates a certificate expiring in five days and a disk at 94% usage. The second illustrates a separate recovery snapshot. Running it never changes the server. Download the HTML files to view locally. The corresponding [demo CSV](sample/Demo.csv) and [recovery CSV](sample/HealthyDemo.csv) support spreadsheet review.

## Test the project

```powershell
./tests/Test.ps1
```

The 16 offline checks exercise status boundaries, missing readings, report output, the client OS guard and a simulated collector. GitHub Actions runs the suite on Windows and Ubuntu without credentials. The tests use synthetic responses even on Windows. Validate the live mode in an authorised lab before operational use.

## Local server collection

Review [the operations guide](docs/OPERATIONS.md) first. Use a 64-bit PowerShell 7 session on the intended Windows Server. Choose a protected local path outside the repository. In a headless session omit -OpenReport.

```powershell
$folder = Read-Host 'Private report folder on this server'
$result = ./ServerHealth.ps1 -Mode Local -OutputRoot $folder
$result | Format-List
Import-Csv -LiteralPath $result.CSV | Where-Object Status -in 'Critical','Warning','Unknown'
```

Each run creates a unique folder under the output root. The default root is reports beside the script. Dashboard.html is self-contained. Checks.csv uses UTF-8 with BOM. Use the Status, Unknown and Critical properties for any automation. Alerts do not change the process exit code. The local OS guard and output failures can terminate execution.

## How the assessment works

```mermaid
flowchart TD
  A["PowerShell entry point"] --> B{"Selected mode"}
  B -->|Demo or HealthyDemo| C["Built-in lab data"]
  B -->|Local| D{"Windows Server?"}
  D -->|No| E["Stop before collection"]
  D -->|Yes| F["CIM, services, events and certificates"]
  F --> G["Update cache and installed role checks"]
  C --> H["Evaluate readings and evidence gaps"]
  G --> H
  H --> I["HTML dashboard and CSV"]
```

CRITICAL takes priority over REVIEW, then INCOMPLETE, then NO ALERTS. Always inspect Unknown, even if a higher priority masks INCOMPLETE. Info is contextual. N/A means an optional role was not installed. No alerts means the measured thresholds were clear at collection time. It cannot certify availability, security or patch compliance.
